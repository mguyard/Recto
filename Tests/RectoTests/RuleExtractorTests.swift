import Contacts
import Testing
@testable import Recto

// Données d'exemple fictives uniquement.

@Suite("Analyse locale (RuleExtractor)")
struct RuleExtractorTests {
    static let signature = """
        Cordialement,

        Claire Martin
        Responsable infrastructure & sécurité
        Groupe Hexagone
        4 place des Saisons
        92400 Courbevoie
        Mobile : 06 12 34 56 78
        Tél. : +33 1 23 45 67 89
        claire.martin@groupe-hexagone.example | www.groupe-hexagone.example
        linkedin.com/in/claire-martin-exemple
        """

    let result = RuleExtractor().extract(from: Self.signature)

    @Test("E-mail trouvé")
    func email() {
        #expect(result.emails == ["claire.martin@groupe-hexagone.example"])
    }

    @Test("Numéros trouvés, avec leur étiquette")
    func phones() {
        let mobile = result.phones.first { $0.digits.hasSuffix("612345678") }
        let work = result.phones.first { $0.digits.hasSuffix("123456789") }
        #expect(mobile?.hint == .mobile)
        #expect(work?.hint == .work)
    }

    @Test("Profil LinkedIn reconnu comme réseau social")
    func linkedIn() {
        #expect(result.socials.contains { $0.service == CNSocialProfileServiceLinkedIn })
    }

    @Test("Nom et prénom")
    func name() {
        #expect(result.givenName == "Claire")
        #expect(result.familyName == "Martin")
    }

    @Test("Adresse postale")
    func address() throws {
        let address = try #require(result.address)
        #expect(address.postalCode == "92400")
        #expect(address.city == "Courbevoie")
    }

    @Test("E-mails dédoublonnés, préfixe mailto: retiré")
    func findEmails() {
        let text = "mailto:paul.leroy@example.com, PAUL.LEROY@example.com"
        #expect(RuleExtractor.findEmails(in: text) == ["paul.leroy@example.com"])
    }

    @Test("Étiquette d'un numéro d'après le texte qui le précède", arguments: [
        ("Mobile :", PhoneHint.mobile), ("Portable", .mobile), ("📱", .mobile), ("M:", .mobile),
        ("Fax", .fax), ("Standard", .main), ("Tél.", .work), ("Ligne directe", .work), ("Domicile", .home),
    ])
    func hint(prefix: String, expected: PhoneHint) {
        #expect(RuleExtractor.hint(forPrefix: prefix) == expected)
    }

    @Test("Pas d'étiquette sans indice")
    func noHint() {
        #expect(RuleExtractor.hint(forPrefix: "") == nil)
        #expect(RuleExtractor.hint(forPrefix: "Bureau de Lyon :") == .work)
    }

    @Test("Nom de société déduit du domaine", arguments: [
        ("groupe-hexagone.example", "Groupe Hexagone"),
        ("mail.exemple.com", "Exemple"),
        ("exemple.co.uk", "Exemple"),
    ])
    func organizationLabel(domain: String, expected: String) {
        #expect(RuleExtractor.organizationLabel(fromDomain: domain) == expected)
    }

    @Test("Réseaux sociaux reconnus par leur domaine")
    func socialService() {
        #expect(RuleExtractor.socialService(forHost: "fr.linkedin.com") == CNSocialProfileServiceLinkedIn)
        #expect(RuleExtractor.socialService(forHost: "x.com") == CNSocialProfileServiceTwitter)
        #expect(RuleExtractor.socialService(forHost: "example.com") == nil)
    }

    @Test("En-tête d'e-mail : une personne par adresse (#2)")
    func mailboxesFromHeader() {
        let header = """
            From: Léa Fontaine <lea.fontaine@nordlicht-studio.example>
            To: Paul Exemple <paul.exemple@acme-industries.example>; Sofia Marín <sofia.marin@acme-industries.example>
            Cc: "Tomás Weber" <tomas.weber@orbit-labs.example>
            Subject: Project kick-off
            """
        let boxes = RuleExtractor().extract(from: header).mailboxes
        #expect(boxes.map(\.name) == ["Léa Fontaine", "Paul Exemple", "Sofia Marín", "Tomás Weber"])
        #expect(boxes[2].email == "sofia.marin@acme-industries.example")
    }

    @Test("En-tête français, séparateurs virgule, doublons et adresses sans nom")
    func mailboxesFrench() {
        let header = """
            De : Léa Fontaine <lea.fontaine@nordlicht-studio.example>
            À : Paul Exemple <paul.exemple@acme-industries.example>, <sans.nom@acme-industries.example>
            Cc : Paul Exemple <PAUL.EXEMPLE@acme-industries.example>
            """
        let boxes = RuleExtractor.findMailboxes(in: header)
        #expect(boxes.map(\.name) == ["Léa Fontaine", "Paul Exemple"])
    }

    @Test("Une signature n'est pas une liste d'adresses")
    func noMailboxInSignature() {
        #expect(result.mailboxes.isEmpty)
    }

    @Test("Prénom et nom d'après le nom affiché", arguments: [
        ("Sofia Marín", "Sofia", "Marín"),
        ("Jean de La Fontaine", "Jean", "de La Fontaine"),
        ("DUPONT Jean Pierre", "Jean Pierre", "DUPONT"),
        ("Léa", "Léa", ""),
    ])
    func splitName(name: String, given: String, family: String) {
        let split = RuleExtractor.splitName(name)
        #expect(split.given == given)
        #expect(split.family == family)
    }

    @Test("Les messageries personnelles ne sont pas des sociétés")
    func personalDomains() {
        #expect(RuleExtractor.personalDomains.contains("gmail.com"))
        #expect(RuleExtractor.domain(of: "Paul.Leroy@GMAIL.com") == "gmail.com")
    }

    // MARK: Numéros proposés par l'IA

    @Test("Numéro de l'IA : l'écriture du texte est gardée, pas celle du modèle")
    func writtenPhoneKeepsSourceWriting() {
        let text = "Standard : 01 40 00 12 34\nClaire Martin"
        #expect(RuleExtractor.writtenPhone(matching: "+33 1 40 00 12 34", in: text) == "01 40 00 12 34")
    }

    @Test("Numéro de l'IA : un indicatif inventé n'est pas repris")
    func writtenPhoneIgnoresInventedPrefix() {
        // Le texte n'a pas d'indicatif : le modèle a ajouté +32, les 8 derniers chiffres concordent.
        let text = "Mobile 06 12 34 56 78"
        #expect(RuleExtractor.writtenPhone(matching: "+32 6 12 34 56 78", in: text) == "06 12 34 56 78")
    }

    @Test("Numéro de l'IA absent du texte : écarté")
    func writtenPhoneRejectsInventedNumber() {
        #expect(RuleExtractor.writtenPhone(matching: "+33 6 99 88 77 66", in: "Mobile 06 12 34 56 78") == nil)
        #expect(RuleExtractor.writtenPhone(matching: "1234", in: "1234") == nil)
    }

    @Test("Numéro de l'IA : deux numéros sur la même ligne")
    func writtenPhoneOnSharedLine() {
        let text = "Tél. +33 (0)1 40 00 12 34 / 06 12 34 56 78"
        #expect(RuleExtractor.writtenPhone(matching: "+33140001234", in: text) == "+33 (0)1 40 00 12 34")
        #expect(RuleExtractor.writtenPhone(matching: "0612345678", in: text) == "06 12 34 56 78")
    }

    @Test("Numéro de l'IA : un SIRET n'est pas un numéro de téléphone")
    func writtenPhoneRejectsCompanyID() {
        #expect(RuleExtractor.writtenPhone(matching: "78900012", in: "SIRET 123 456 789 00012") == nil)
    }
}
