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

    /// Texte de la capture, analyse locale et garde-fous de l'IA.
    private var merge = AIMerge(source: "", rules: RuleResult())
    private var rules: RuleResult { merge.rules }
    private var aiTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    /// Fin de l'analyse Apple Intelligence, réussie ou non (fiche en attente : écriture, notification).
    var onAIFinished: (() -> Void)?
    /// Apple Intelligence refuse pour l'instant (trop de demandes d'une app en arrière-plan) :
    /// l'analyse est à reprendre plus tard. Sans ce rappel, c'est un échec ordinaire.
    var onRateLimited: (() -> Void)?
    /// Analyse sans fenêtre (fiche en attente) : pas de recherche de logo, qui ne serait pas
    /// conservée ; elle est faite à l'ouverture de la fiche.
    var isHeadless = false

    init(session: CaptureSession) {
        self.session = session
    }

    // MARK: Démarrage

    func start() {
        prepareMerge()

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

    /// Texte nettoyé et analyse locale : base des garde-fous de l'IA.
    private func prepareMerge() {
        let cleaned = TextTools.cleanInvisible(session.sourceText)
        merge = AIMerge(source: cleaned, rules: RuleExtractor().extract(from: cleaned))
    }

    /// Capture relue depuis la file d'attente : les fiches sont déjà remplies, pas de nouvelle
    /// analyse. Le doublon est recherché à nouveau (Contacts a pu changer), et une analyse
    /// interrompue par l'arrêt de Recto reprend, sans toucher aux champs corrigés à la main.
    /// - Parameter previousDuplicates: doublon de chaque fiche lors de la mise en attente.
    func restore(previousDuplicates: [UUID: String]) {
        prepareMerge()
        for card in session.cards {
            refreshDuplicate(card, previous: previousDuplicates[card.id])
        }
        fetchLogos()
        if session.aiState == .running { resumeAI() }
    }

    /// Analyse Apple Intelligence interrompue : relancée sur les fiches telles qu'elles sont.
    private func resumeAI() {
        guard !session.cards.isEmpty else {
            session.aiState = .idle
            return
        }
        guard settings.useAI else {
            session.aiState = .disabled
            return
        }
        if case .unavailable(let reason) = AIExtractor.availability {
            session.aiState = .unavailable(reason)
            return
        }
        runAI()
    }

    /// Logo de chaque fiche (fiche affichée à l'écran seulement).
    func fetchLogos() {
        session.cards.forEach(fetchLogoIfNeeded)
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
        let text = merge.source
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
                // Limite d'Apple Intelligence : rien n'est figé, l'analyse reprendra (état « en cours » gardé).
                if Self.isRateLimited(error), let onRateLimited = self.onRateLimited {
                    onRateLimited()
                    return
                }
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

    /// Apple Intelligence a limité les demandes de Recto (app en arrière-plan).
    private static func isRateLimited(_ error: Error) -> Bool {
        if let generationError = error as? LanguageModelSession.GenerationError, case .rateLimited = generationError {
            return true
        }
        if #available(macOS 27, *), let modelError = error as? LanguageModelError, case .rateLimited = modelError {
            return true
        }
        return false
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
        d.emails = rules.emails.map { LabeledEntry(label: AIMerge.emailLabel($0), value: $0) }
        d.phones = rules.phones.map { phone in
            LabeledEntry(label: phone.hint?.label ?? CNLabelWork, value: phone.raw, original: phone.raw, labelIsGuess: phone.hint == nil)
        }
        d.urls = rules.urls.map { LabeledEntry(label: CNLabelWork, value: $0) }
        d.socialProfiles = rules.socials
        d.addresses = rules.address.map { [$0] } ?? []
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

    /// Valeur en cours d'écriture par l'IA. La fiche peut être enregistrée avant la fin du
    /// flux : chaque valeur affichée passe donc déjà le garde-fou. Un début de mot pas encore
    /// reconnu dans le texte attend la suite.
    private func stream(_ kind: FieldKind, _ value: String?, into card: CardModel) {
        guard let value, !card.edited.contains(kind) else { return }
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !TextTools.isPlaceholder(trimmed),
              merge.isGrounded(trimmed) else { return }
        if card.draft.value(kind) != trimmed {
            card.draft.text[kind] = trimmed
        }
        card.pending.remove(kind)
    }

    // MARK: Fusion finale

    private func applyFinal(_ extraction: AIExtraction.PartiallyGenerated?) {
        let people = merge.people(from: (extraction?.people ?? []).map(\.values))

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
    private func settle(_ card: CardModel, with person: AIMerge.Person?) {
        for field in merge.singleCardFields(person) {
            setFinal(field.kind, field.value, on: card)
        }
        // Si l'IA a trouvé le prénom et le nom, l'éventuel deuxième prénom deviné par les règles n'a plus lieu d'être.
        if let person, !person.givenName.isEmpty, !person.familyName.isEmpty, !card.edited.contains(.middleName) {
            card.draft.text[.middleName] = ""
        }
        guard let person else { return }

        if !card.edited.contains(.phones) {
            card.draft.phones = merge.singleCardPhones(card.draft.phones, adding: person)
        }
        if person.hasAddress, !card.edited.contains(.addresses) {
            card.draft.addresses = [AIMerge.address(from: person)]
            card.flashField(.addresses)
        }
    }

    /// Plusieurs personnes : chaque fiche ne reçoit que ses propres coordonnées.
    private func settleMulti(_ card: CardModel, with person: AIMerge.Person) {
        setFinal(.givenName, person.givenName, on: card)
        setFinal(.familyName, person.familyName, on: card)
        setFinal(.jobTitle, person.jobTitle, on: card)
        setFinal(.departmentName, person.department, on: card)
        setFinal(.organizationName, person.organization, on: card)
        if !card.edited.contains(.namePrefix) { card.draft.text[.namePrefix] = "" }
        if !card.edited.contains(.middleName) { card.draft.text[.middleName] = "" }

        let contacts = merge.multiCardContacts(person)
        if !card.edited.contains(.emails) { card.draft.emails = contacts.emails }
        if !card.edited.contains(.phones) { card.draft.phones = contacts.phones }
        if !card.edited.contains(.addresses) { card.draft.addresses = contacts.address.map { [$0] } ?? [] }
        if !card.edited.contains(.urls) { card.draft.urls = contacts.urls }
        if !card.edited.contains(.socialProfiles) { card.draft.socialProfiles = contacts.socials }
    }

    private func setFinal(_ kind: FieldKind, _ value: String, on card: CardModel) {
        guard !card.edited.contains(kind) else { return }
        let old = card.draft.value(kind)
        if old != value {
            card.draft.text[kind] = value
            if !value.isEmpty { card.flashField(kind) }
        }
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
        refreshDuplicate(card, previous: card.duplicate?.identifier)
    }

    /// - Parameter previous: doublon connu jusqu'ici (celui d'avant la mise en attente pour
    ///   une fiche relue).
    private func refreshDuplicate(_ card: CardModel, previous: String?) {
        // Sans accès à Contacts, rien n'est vérifiable : la fiche garde ses choix.
        guard contacts.isAuthorized else { return }
        // Doublon connu : celui de la dernière recherche, sinon celui que l'utilisateur a tranché.
        let previous = previous ?? card.duplicateDecision?.contactID
        card.duplicate = contacts.findDuplicate(for: card.draft)
        // Le choix fait pour un autre contact ne vaut pas pour celui-ci.
        if card.duplicateDecision?.contactID != card.duplicate?.identifier {
            card.duplicateDecision = nil
        }
        let suggested: SaveMode = card.duplicate?.suggestsUpdate(of: card.draft) == true ? .update : .create
        // La proposition suit l'analyse (le nom définitif arrive avec l'IA), sauf si
        // l'utilisateur a déjà fait son choix pour ce doublon.
        if card.duplicate?.identifier != previous || card.saveMode == card.suggestedSaveMode {
            card.saveMode = suggested
        }
        // Le compte choisi parmi les fiches liées valait pour l'ancien doublon.
        if card.duplicate?.identifier != previous {
            card.updateAccountID = nil
            card.movesPerson = false
            card.unifiedChoices = UnifiedCard.Choices()
        }
        card.suggestedSaveMode = suggested
        // Plus la même personne (nom changé…) : pas de déplacement, donc rien à supprimer.
        if suggested == .create { card.movesPerson = false }
    }

    private func fetchLogoIfNeeded(_ card: CardModel) {
        guard !isHeadless, settings.fetchLogos, card.logoState == .idle,
              let domain = LogoFetcher.domain(emails: card.draft.emails.map(\.value))
        else { return }
        card.logoState = .loading
        card.logoDomain = LogoFetcher.rootDomain(of: domain)
        Task { [weak card] in
            let data = await LogoFetcher.shared.logo(for: domain)
            await MainActor.run {
                card?.logoData = data
                card?.logoState = data == nil ? .none : .found
            }
        }
    }
}
