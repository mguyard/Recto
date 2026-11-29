import Contacts
import Foundation
import FoundationModels

/// Orchestration d'une capture : analyse locale immédiate, puis IA Apple en flux,
/// puis fusion des deux avec garde-fous, mise en forme et recherche de doublons.
@MainActor
final class AnalysisEngine {
    let session: CaptureSession
    private let settings = AppSettings.shared
    private let contacts = ContactsService.shared

    private var rules = RuleResult()
    private var cleanedText = ""
    private var normalizedSource = ""
    private var sourceDigits = ""
    private var aiTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    /// Fin de l'analyse Apple Intelligence, réussie ou non (notification d'une fiche en arrière-plan).
    var onAIFinished: (() -> Void)?

    init(session: CaptureSession) {
        self.session = session
    }

    // MARK: Démarrage

    func start() {
        let cleaned = TextTools.cleanInvisible(session.sourceText)
        cleanedText = cleaned
        normalizedSource = TextTools.normalizeForMatch(cleaned)
        sourceDigits = TextTools.digits(cleaned)
        rules = RuleExtractor().extract(from: cleaned)

        let first = makeCard()
        fillFromRules(first)
        session.cards = [first]
        session.selectedID = first.id
        finish(first)

        guard settings.useAI else {
            session.aiState = .disabled
            applyMailboxesWithoutAI()
            return
        }
        if case .unavailable(let reason) = AIExtractor.availability {
            session.aiState = .unavailable(reason)
            applyMailboxesWithoutAI()
            return
        }
        runAI()
    }

    /// Sans Apple Intelligence, une liste « Nom <adresse> » donne quand même une fiche par personne.
    private func applyMailboxesWithoutAI() {
        if rules.mailboxes.count >= 2 { applyFinal(nil) }
    }

    /// Relance Apple Intelligence après un échec. Les champs modifiés à la main sont gardés ;
    /// ceux de l'analyse locale peuvent être remplacés par ce que trouve l'IA.
    func retryAI() {
        guard case .failed = session.aiState else { return }
        if case .unavailable(let reason) = AIExtractor.availability {
            session.aiState = .unavailable(reason)
            return
        }
        runAI()
    }

    private func runAI() {
        for card in session.cards {
            card.pending = Set(FieldKind.aiFields).subtracting(card.edited)
        }
        session.aiState = .running
        let lmSession = AIExtractor.makeSession()
        let text = cleanedText
        let startDate = Date()
        let timeout = AppSettings.shared.aiTimeout

        aiTask = Task { [weak self] in
            do {
                let extraction = try await AIExtractor.extract(text: text, session: lmSession) { partial in
                    self?.applyPartial(partial)
                }
                guard let self else { return }
                self.timeoutTask?.cancel()
                self.applyFinal(extraction)
                self.session.aiState = .done(Date().timeIntervalSince(startDate))
            } catch {
                guard let self else { return }
                self.timeoutTask?.cancel()
                self.session.aiState = .failed(Self.describe(error))
                self.applyFinal(nil)
            }
            self?.onAIFinished?()
        }
        // Au-delà du temps fixé dans les réglages, on garde l'analyse locale.
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            self?.aiTask?.cancel()
        }
    }

    /// Fiches importées d'un fichier vCard : pas d'analyse, juste la mise en forme.
    func startImport(_ imported: [CNContact]) {
        session.cards = imported.map { contact in
            let card = makeCard()
            card.draft.load(from: contact)
            return card
        }
        session.selectedID = session.cards.first?.id
        session.aiState = .imported
        session.cards.forEach(finish)
    }

    func cancel() {
        aiTask?.cancel()
        timeoutTask?.cancel()
    }

    private func makeCard() -> CardModel {
        let card = CardModel()
        card.accountID = contacts.resolvedDefaultAccountID(preferred: settings.defaultContainerID)
        card.groupID = settings.defaultGroups[card.accountID]
        return card
    }

    private static func describe(_ error: Error) -> String {
        if error is CancellationError { return L10n.t("Apple Intelligence took too long, local analysis kept.") }
        if let generationError = error as? LanguageModelSession.GenerationError {
            switch generationError {
            case .guardrailViolation:
                return L10n.t("Apple Intelligence declined this text, local analysis kept.")
            case .unsupportedLanguageOrLocale:
                return L10n.t("Language not supported by Apple Intelligence, local analysis kept.")
            case .exceededContextWindowSize:
                return L10n.t("Text too long for Apple Intelligence, local analysis kept.")
            default:
                break
            }
        }
        return L10n.t("Apple Intelligence failed, local analysis kept.")
    }

    // MARK: Analyse locale

    private func fillFromRules(_ card: CardModel) {
        let d = card.draft
        d.text[.namePrefix] = rules.namePrefix
        d.text[.givenName] = rules.givenName
        d.text[.middleName] = rules.middleName
        d.text[.familyName] = rules.familyName
        d.text[.jobTitle] = rules.jobTitle
        d.text[.departmentName] = rules.department
        d.text[.organizationName] = rules.organization
        d.emails = rules.emails.map { LabeledEntry(label: Self.emailLabel($0), value: $0) }
        d.phones = rules.phones.map { phone in
            LabeledEntry(label: phone.hint?.label ?? CNLabelWork, value: phone.raw, original: phone.raw, labelIsGuess: phone.hint == nil)
        }
        d.urls = rules.urls.map { LabeledEntry(label: CNLabelWork, value: $0) }
        d.socialProfiles = rules.socials
        d.addresses = rules.address.map { [$0] } ?? []
    }

    private static func emailLabel(_ email: String) -> String {
        RuleExtractor.personalDomains.contains(RuleExtractor.domain(of: email)) ? CNLabelHome : CNLabelWork
    }

    // MARK: IA en flux

    private func applyPartial(_ partial: AIExtraction.PartiallyGenerated) {
        guard let people = partial.people else { return }
        for (index, person) in people.enumerated() {
            if index > session.cards.count { break }
            let card: CardModel
            if index < session.cards.count {
                card = session.cards[index]
            } else {
                // Nouvelle personne : la fiche n'apparaît qu'une fois son nom terminé (le poste
                // a commencé), et seulement si ce n'est pas une répétition d'une personne déjà vue.
                let key = AIExtractor.identityKey(person)
                let isRepeat = people[..<index].contains { AIExtractor.identityKey($0) == key }
                guard !key.isEmpty, person.jobTitle != nil, !isRepeat else { break }
                card = makeCard()
                card.pending = Set(FieldKind.aiFields)
                session.cards.append(card)
            }
            stream(.givenName, person.givenName, into: card)
            stream(.familyName, person.familyName, into: card)
            stream(.jobTitle, person.jobTitle, into: card)
            stream(.departmentName, person.department, into: card)
            stream(.organizationName, person.organization, into: card)
        }
    }

    private func stream(_ kind: FieldKind, _ value: String?, into card: CardModel) {
        guard let value, !card.edited.contains(kind) else { return }
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !TextTools.isPlaceholder(trimmed) else { return }
        if card.draft.value(kind) != trimmed {
            card.draft.text[kind] = trimmed
        }
        card.pending.remove(kind)
    }

    // MARK: Fusion finale

    /// Valeurs d'une personne après garde-fou : seules restent celles présentes dans le texte.
    private struct Person {
        var givenName = "", familyName = "", jobTitle = "", department = "", organization = ""
        var emails: [String] = []
        var phones: [(number: String, kind: String)] = []
        var street = "", postalCode = "", city = "", country = ""

        var hasIdentity: Bool { !givenName.isEmpty || !familyName.isEmpty || !organization.isEmpty || !emails.isEmpty }
        var hasAddress: Bool { !street.isEmpty || !city.isEmpty }
    }

    private func grounded(_ p: AIPerson.PartiallyGenerated) -> Person {
        func keep(_ value: String?) -> String {
            let v = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty, !TextTools.isPlaceholder(v), TextTools.isGrounded(v, in: normalizedSource) else { return "" }
            return v
        }
        var person = Person()
        person.givenName = keep(p.givenName)
        person.familyName = keep(p.familyName)
        person.jobTitle = keep(p.jobTitle)
        person.department = keep(p.department)
        person.organization = keep(p.organization)
        person.street = keep(p.street)
        person.postalCode = keep(p.postalCode)
        person.city = keep(p.city)
        person.country = keep(p.country)
        // Valeurs présentes dans le texte, mais au mauvais endroit : l'IA recopie parfois la
        // société ou le poste dans le service, ou le domaine de l'e-mail comme société.
        if TextTools.isSameValue(person.department, person.organization)
            || TextTools.isSameValue(person.department, person.jobTitle) {
            person.department = ""
        }
        if TextTools.isCopiedDomain(person.organization, domains: textDomains) {
            person.organization = ""
        }

        let ruleEmails = Dictionary(rules.emails.map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        person.emails = (p.emails ?? []).compactMap { raw in
            let key = raw.trimmingCharacters(in: .whitespaces).lowercased()
            return ruleEmails[key]
        }
        person.phones = (p.phones ?? []).compactMap { phone -> (number: String, kind: String)? in
            guard let number = phone.number?.trimmingCharacters(in: .whitespaces) else { return nil }
            let digits = TextTools.digits(number)
            guard digits.count >= 8, sourceDigits.contains(String(digits.suffix(8))) else { return nil }
            return (number, phone.kind ?? "")
        }
        return person
    }

    /// Domaines des e-mails et des sites du texte.
    private var textDomains: Set<String> {
        let emailDomains = rules.emails.map(RuleExtractor.domain(of:))
        let hosts = rules.urls.compactMap { TextTools.normalizedURLKey($0).split(separator: "/").first.map(String.init) }
        return Set(emailDomains + hosts)
    }

    /// Une personne par adresse d'une liste « Nom <adresse> », complétée par ce que l'IA a
    /// trouvé pour cette adresse. La société vient du domaine quand rien d'autre ne la donne.
    private func mailboxPeople(enrichedWith ai: [Person]) -> [Person] {
        rules.mailboxes.map { box in
            var person = ai.first { $0.emails.contains { $0.caseInsensitiveCompare(box.email) == .orderedSame } } ?? Person()
            if person.givenName.isEmpty, person.familyName.isEmpty {
                (person.givenName, person.familyName) = RuleExtractor.splitName(box.name)
            }
            if person.emails.isEmpty { person.emails = [box.email] }
            let domain = RuleExtractor.domain(of: box.email)
            if person.organization.isEmpty, !RuleExtractor.personalDomains.contains(domain) {
                person.organization = RuleExtractor.organizationLabel(fromDomain: domain) ?? ""
            }
            return person
        }
    }

    private func applyFinal(_ extraction: AIExtraction.PartiallyGenerated?) {
        // Une personne répétée par le modèle ne compte qu'une fois.
        var seen = Set<String>()
        var people = (extraction?.people ?? [])
            .filter { person in
                let key = AIExtractor.identityKey(person)
                return key.isEmpty || seen.insert(key).inserted
            }
            .map(grounded)
            .filter(\.hasIdentity)
        // En-tête d'e-mail, invitation : l'IA ne retient souvent qu'une personne de la liste,
        // les règles les voient toutes.
        if rules.mailboxes.count >= 2, people.count < rules.mailboxes.count {
            people = mailboxPeople(enrichedWith: people)
        }

        if people.count <= 1 {
            // Une seule personne : l'IA affine l'analyse locale.
            let card = session.cards[0]
            if session.cards.count > 1 { session.cards.removeSubrange(1...) }
            settle(card, with: people.first)
        } else {
            for (index, person) in people.enumerated() {
                let card: CardModel
                if index < session.cards.count {
                    card = session.cards[index]
                } else {
                    card = makeCard()
                    session.cards.append(card)
                }
                settleMulti(card, with: person)
            }
            if session.cards.count > people.count {
                session.cards.removeSubrange(people.count...)
            }
        }
        if !session.cards.contains(where: { $0.id == session.selectedID }) {
            session.selectedID = session.cards.first?.id
        }
        for card in session.cards {
            card.pending = []
            finish(card)
        }
    }

    /// Fiche unique : les règles fournissent e-mails, numéros et liens (fiables),
    /// l'IA fournit noms, poste, société et adresse.
    private func settle(_ card: CardModel, with person: Person?) {
        let pairs: [(FieldKind, String, String)] = [
            (.givenName, person?.givenName ?? "", rules.givenName),
            (.familyName, person?.familyName ?? "", rules.familyName),
            (.jobTitle, person?.jobTitle ?? "", rules.jobTitle),
            (.departmentName, person?.department ?? "", rules.department),
            (.organizationName, person?.organization ?? "", rules.organization)
        ]
        var values = Dictionary(uniqueKeysWithValues: pairs.map { kind, ai, rule in (kind, ai.isEmpty ? rule : ai) })
        // Service identique à la société une fois l'IA et les règles combinées : on ne garde que la société.
        if TextTools.isSameValue(values[.departmentName] ?? "", values[.organizationName] ?? "") {
            values[.departmentName] = ""
        }
        for (kind, _, _) in pairs {
            setFinal(kind, values[kind] ?? "", on: card)
        }
        // Si l'IA a trouvé le prénom et le nom, l'éventuel deuxième prénom deviné par les règles n'a plus lieu d'être.
        if let person, !person.givenName.isEmpty, !person.familyName.isEmpty, !card.edited.contains(.middleName) {
            card.draft.text[.middleName] = ""
        }
        guard let person else { return }

        if !card.edited.contains(.phones) {
            // Type de ligne indiqué par l'IA pour les numéros sans étiquette dans le texte.
            for index in card.draft.phones.indices where card.draft.phones[index].labelIsGuess {
                let tail = String(TextTools.digits(card.draft.phones[index].value).suffix(8))
                if let match = person.phones.first(where: { TextTools.digits($0.number).hasSuffix(tail) }),
                   let label = Self.label(forKind: match.kind) {
                    card.draft.phones[index].label = label
                    card.draft.phones[index].labelIsGuess = false
                }
            }
            // Numéros vus par l'IA mais pas par les règles.
            let known = Set(card.draft.phones.map { String(TextTools.digits($0.original ?? $0.value).suffix(8)) })
            for phone in person.phones where !known.contains(String(TextTools.digits(phone.number).suffix(8))) {
                let label = Self.label(forKind: phone.kind)
                card.draft.phones.append(LabeledEntry(label: label ?? CNLabelWork, value: phone.number, original: phone.number, labelIsGuess: label == nil))
            }
        }
        if person.hasAddress, !card.edited.contains(.addresses) {
            card.draft.addresses = [Self.address(from: person)]
            card.flashField(.addresses)
        }
    }

    /// Plusieurs personnes : chaque fiche ne reçoit que ses propres coordonnées.
    private func settleMulti(_ card: CardModel, with person: Person) {
        setFinal(.givenName, person.givenName, on: card)
        setFinal(.familyName, person.familyName, on: card)
        setFinal(.jobTitle, person.jobTitle, on: card)
        setFinal(.departmentName, person.department, on: card)
        setFinal(.organizationName, person.organization, on: card)
        if !card.edited.contains(.namePrefix) { card.draft.text[.namePrefix] = "" }
        if !card.edited.contains(.middleName) { card.draft.text[.middleName] = "" }

        if !card.edited.contains(.emails) {
            card.draft.emails = person.emails.map { LabeledEntry(label: Self.emailLabel($0), value: $0) }
        }
        if !card.edited.contains(.phones) {
            card.draft.phones = person.phones.map { phone in
                // On reprend l'écriture d'origine du numéro quand les règles l'ont vu.
                let tail = String(TextTools.digits(phone.number).suffix(8))
                let rule = rules.phones.first { $0.digits.hasSuffix(tail) }
                let raw = rule?.raw ?? phone.number
                let label = rule?.hint?.label ?? Self.label(forKind: phone.kind)
                return LabeledEntry(label: label ?? CNLabelWork, value: raw, original: raw, labelIsGuess: label == nil)
            }
        }
        if !card.edited.contains(.addresses) {
            card.draft.addresses = person.hasAddress ? [Self.address(from: person)] : []
        }
        // Site de l'entreprise : celui qui correspond au domaine de l'e-mail.
        if !card.edited.contains(.urls) {
            let domains = Set(person.emails.map(RuleExtractor.domain(of:)))
            card.draft.urls = rules.urls.filter { url in
                let host = TextTools.normalizedURLKey(url).split(separator: "/").first.map(String.init) ?? ""
                return domains.contains { host == $0 || host.hasSuffix("." + $0) }
            }.map { LabeledEntry(label: CNLabelWork, value: $0) }
        }
        // Profil LinkedIn : celui dont l'adresse contient le nom de la personne.
        if !card.edited.contains(.socialProfiles) {
            let family = TextTools.normalizeForMatch(person.familyName).replacingOccurrences(of: " ", with: "")
            card.draft.socialProfiles = rules.socials.filter { profile in
                !family.isEmpty && TextTools.normalizeForMatch(profile.url).replacingOccurrences(of: " ", with: "").contains(family)
            }
        }
    }

    private func setFinal(_ kind: FieldKind, _ value: String, on card: CardModel) {
        guard !card.edited.contains(kind) else { return }
        let old = card.draft.value(kind)
        if old != value {
            card.draft.text[kind] = value
            if !value.isEmpty { card.flashField(kind) }
        }
    }

    private static func label(forKind kind: String) -> String? {
        switch kind.lowercased() {
        case "mobile": return CNLabelPhoneNumberMobile
        case "work": return CNLabelWork
        case "main": return CNLabelPhoneNumberMain
        case "fax": return CNLabelPhoneNumberWorkFax
        case "home": return CNLabelHome
        default: return nil
        }
    }

    private static func address(from person: Person) -> PostalEntry {
        var entry = PostalEntry()
        entry.street = person.street
        entry.postalCode = person.postalCode
        entry.city = TextTools.isAllCaps(person.city) ? TextTools.capitalizeName(person.city) : person.city
        entry.country = person.country
        entry.isoCountryCode = CountryResolver.isoCode(forCountry: person.country) ?? ""
        return entry
    }

    // MARK: Finitions

    /// Nettoyage, téléphones, doublons et logo : appelé après chaque étape d'analyse.
    func finish(_ card: CardModel) {
        let d = card.draft

        for kind in [FieldKind.givenName, .middleName, .familyName, .nickname] where !card.edited.contains(kind) {
            var value = d.value(kind).trimmingCharacters(in: .whitespaces)
            if kind == .givenName {
                let (title, rest) = TextTools.stripHonorific(value)
                value = rest
                if let title, d.value(.namePrefix).isEmpty, !card.edited.contains(.namePrefix) {
                    d.text[.namePrefix] = title
                }
            }
            if settings.fixCapitals, TextTools.isAllCaps(value) || TextTools.isAllLowercase(value) {
                value = TextTools.capitalizeName(value)
            }
            if d.value(kind) != value { d.text[kind] = value }
        }

        if !card.edited.contains(.phones) {
            PhoneNormalizer.shared.apply(to: d, international: settings.internationalPhones, fallbackRegion: settings.defaultRegion)
        }

        refreshDuplicate(card)
        fetchLogoIfNeeded(card)
    }

    func refreshDuplicate(_ card: CardModel) {
        let previous = card.duplicate?.identifier
        card.duplicate = contacts.findDuplicate(for: card.draft)
        if let duplicate = card.duplicate, duplicate.identifier != previous {
            card.saveMode = .update
        } else if card.duplicate == nil {
            card.saveMode = .create
        }
    }

    private func fetchLogoIfNeeded(_ card: CardModel) {
        guard settings.fetchLogos, card.logoState == .idle,
              let domain = LogoFetcher.domain(emails: card.draft.emails.map(\.value), urls: card.draft.urls.map(\.value))
        else { return }
        card.logoState = .loading
        Task { [weak card] in
            let data = await LogoFetcher.shared.logo(for: domain)
            await MainActor.run {
                card?.logoData = data
                card?.logoState = data == nil ? .none : .found
            }
        }
    }
}
