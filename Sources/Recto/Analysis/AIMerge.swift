import Contacts
import Foundation

/// Valeurs d'une personne proposées par Apple Intelligence, détachées du type du modèle :
/// la fusion se teste ainsi sans le modèle (voir AIMergeTests).
struct AIPersonValues {
    var givenName: String?
    var familyName: String?
    var jobTitle: String?
    var department: String?
    var organization: String?
    var emails: [String]?
    var phones: [AIPhoneValues]?
    var street: String?
    var postalCode: String?
    var city: String?
    var country: String?

    /// Clé d'identité (prénom et nom normalisés) ; vide si aucun nom.
    var identityKey: String {
        let given = TextTools.normalizeForMatch(givenName ?? "")
        let family = TextTools.normalizeForMatch(familyName ?? "")
        return given.isEmpty && family.isEmpty ? "" : given + "|" + family
    }
}

struct AIPhoneValues {
    var number: String?
    var kind: String?
}

/// Fusion de l'analyse locale et de ce que propose Apple Intelligence, avec les garde-fous :
/// une valeur de l'IA n'est retenue que si elle figure dans le texte. Logique pure, sans
/// fiche ni interface ; `AnalysisEngine` applique le résultat aux fiches.
struct AIMerge {
    /// Valeurs d'une personne après garde-fou : seules restent celles présentes dans le texte.
    struct Person: Equatable {
        var givenName = "", familyName = "", jobTitle = "", department = "", organization = ""
        var emails: [String] = []
        var phones: [Phone] = []
        var street = "", postalCode = "", city = "", country = ""

        var hasIdentity: Bool { !givenName.isEmpty || !familyName.isEmpty || !organization.isEmpty || !emails.isEmpty }
        var hasAddress: Bool { !street.isEmpty || !city.isEmpty }
    }

    /// Numéro tel qu'écrit dans le texte, et type de ligne indiqué par l'IA.
    struct Phone: Equatable {
        var number: String
        var kind: String
    }

    /// Coordonnées d'une fiche quand le texte contient plusieurs personnes.
    struct CardContacts: Equatable {
        var emails: [LabeledEntry]
        var phones: [LabeledEntry]
        var urls: [LabeledEntry]
        var socials: [SocialEntry]
        var address: PostalEntry?
    }

    /// Texte analysé, débarrassé des caractères invisibles.
    let source: String
    let rules: RuleResult
    private let normalizedSource: String

    init(source: String, rules: RuleResult) {
        self.source = source
        self.rules = rules
        normalizedSource = TextTools.normalizeForMatch(source)
    }

    /// La valeur figure-t-elle dans le texte analysé ?
    func isGrounded(_ value: String) -> Bool {
        TextTools.isGrounded(value, in: normalizedSource)
    }

    // MARK: Personnes

    /// Personnes retenues à la fin de l'analyse IA : sans répétition, après garde-fou.
    func people(from extracted: [AIPersonValues]) -> [Person] {
        // Une personne répétée par le modèle ne compte qu'une fois.
        var seen = Set<String>()
        var people = extracted
            .filter { person in
                let key = person.identityKey
                return key.isEmpty || seen.insert(key).inserted
            }
            .map(grounded)
            .filter(\.hasIdentity)
        // En-tête d'e-mail, invitation : l'IA ne retient souvent qu'une personne de la liste,
        // les règles les voient toutes.
        if rules.mailboxes.count >= 2, people.count < rules.mailboxes.count {
            people = mailboxPeople(enrichedWith: people)
        }
        return people
    }

    func grounded(_ p: AIPersonValues) -> Person {
        func keep(_ value: String?) -> String {
            let v = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty, !TextTools.isPlaceholder(v), isGrounded(v) else { return "" }
            // L'orthographe du texte fait foi (accents que l'IA a pu perdre).
            return TextTools.sourceSpelling(of: v, in: source) ?? v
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
            ruleEmails[raw.trimmingCharacters(in: .whitespaces).lowercased()]
        }
        // Numéro gardé tel qu'il est écrit dans le texte : l'IA peut réécrire ou inventer
        // l'indicatif, seule l'écriture d'origine fait foi.
        person.phones = (p.phones ?? []).compactMap { phone in
            guard let number = phone.number,
                  let written = RuleExtractor.writtenPhone(matching: number, in: source) else { return nil }
            return Phone(number: written, kind: phone.kind ?? "")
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

    // MARK: Fiche unique

    /// Noms, poste, service et société : la valeur de l'IA, sinon celle de l'analyse locale.
    func singleCardFields(_ person: Person?) -> [(kind: FieldKind, value: String)] {
        let candidates: [(FieldKind, String, String)] = [
            (.givenName, person?.givenName ?? "", rules.givenName),
            (.familyName, person?.familyName ?? "", rules.familyName),
            (.jobTitle, person?.jobTitle ?? "", rules.jobTitle),
            (.departmentName, person?.department ?? "", rules.department),
            (.organizationName, person?.organization ?? "", rules.organization)
        ]
        var fields = candidates.map { kind, ai, rule in (kind: kind, value: ai.isEmpty ? rule : ai) }
        // Service identique à la société une fois l'IA et les règles combinées : on ne garde que la société.
        let organization = fields.first { $0.kind == .organizationName }?.value ?? ""
        if let department = fields.firstIndex(where: { $0.kind == .departmentName }),
           TextTools.isSameValue(fields[department].value, organization) {
            fields[department].value = ""
        }
        return fields
    }

    /// Numéros de l'analyse locale complétés par l'IA : type de ligne des numéros sans
    /// étiquette, et numéros que les règles n'ont pas vus.
    func singleCardPhones(_ phones: [LabeledEntry], adding person: Person) -> [LabeledEntry] {
        var result = phones
        for index in result.indices where result[index].labelIsGuess {
            let tail = String(TextTools.digits(result[index].value).suffix(8))
            if let match = person.phones.first(where: { TextTools.digits($0.number).hasSuffix(tail) }),
               let label = Self.label(forKind: match.kind) {
                result[index].label = label
                result[index].labelIsGuess = false
            }
        }
        let known = Set(result.map { String(TextTools.digits($0.original ?? $0.value).suffix(8)) })
        for phone in person.phones where !known.contains(String(TextTools.digits(phone.number).suffix(8))) {
            let label = Self.label(forKind: phone.kind)
            result.append(LabeledEntry(label: label ?? CNLabelWork, value: phone.number, original: phone.number, labelIsGuess: label == nil))
        }
        return result
    }

    // MARK: Plusieurs personnes

    /// Chaque fiche ne reçoit que ses propres coordonnées.
    func multiCardContacts(_ person: Person) -> CardContacts {
        let emails = person.emails.map { LabeledEntry(label: Self.emailLabel($0), value: $0) }
        let phones = person.phones.map { phone in
            // On reprend l'écriture d'origine du numéro quand les règles l'ont vu.
            let tail = String(TextTools.digits(phone.number).suffix(8))
            let rule = rules.phones.first { $0.digits.hasSuffix(tail) }
            let raw = rule?.raw ?? phone.number
            let label = rule?.hint?.label ?? Self.label(forKind: phone.kind)
            return LabeledEntry(label: label ?? CNLabelWork, value: raw, original: raw, labelIsGuess: label == nil)
        }
        // Site de l'entreprise : celui qui correspond au domaine de l'e-mail.
        let domains = Set(person.emails.map(RuleExtractor.domain(of:)))
        let urls = rules.urls.filter { url in
            let host = TextTools.normalizedURLKey(url).split(separator: "/").first.map(String.init) ?? ""
            return domains.contains { host == $0 || host.hasSuffix("." + $0) }
        }.map { LabeledEntry(label: CNLabelWork, value: $0) }
        // Profil LinkedIn : celui dont l'adresse contient le nom de la personne.
        let family = TextTools.normalizeForMatch(person.familyName).replacingOccurrences(of: " ", with: "")
        let socials = rules.socials.filter { profile in
            !family.isEmpty && TextTools.normalizeForMatch(profile.url).replacingOccurrences(of: " ", with: "").contains(family)
        }
        return CardContacts(
            emails: emails, phones: phones, urls: urls, socials: socials,
            address: person.hasAddress ? Self.address(from: person) : nil
        )
    }

    // MARK: Outils

    static func emailLabel(_ email: String) -> String {
        RuleExtractor.personalDomains.contains(RuleExtractor.domain(of: email)) ? CNLabelHome : CNLabelWork
    }

    static func label(forKind kind: String) -> String? {
        switch kind.lowercased() {
        case "mobile": return CNLabelPhoneNumberMobile
        case "work": return CNLabelWork
        case "main": return CNLabelPhoneNumberMain
        case "fax": return CNLabelPhoneNumberWorkFax
        case "home": return CNLabelHome
        default: return nil
        }
    }

    static func address(from person: Person) -> PostalEntry {
        var entry = PostalEntry()
        entry.street = person.street
        entry.postalCode = person.postalCode
        entry.city = TextTools.isAllCaps(person.city) ? TextTools.capitalizeName(person.city) : person.city
        entry.country = person.country
        entry.isoCountryCode = CountryResolver.isoCode(forCountry: person.country) ?? ""
        return entry
    }
}
