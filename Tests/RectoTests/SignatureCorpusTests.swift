import Foundation
import Testing
@testable import Recto

// Jeu de signatures d'exemple, toutes fictives : un fichier par signature dans
// Signatures/, le résultat attendu de l'analyse locale ci-dessous. Pour en ajouter une :
// déposer le .txt, puis décrire ce qu'on attend dans `expectations`.
// Seule l'analyse locale est testée : les réponses d'Apple Intelligence varient d'une fois
// à l'autre et ne se prêtent pas à des tests automatiques.

struct ExpectedCard {
    var givenName = ""
    var familyName = ""
    var jobTitle = ""
    /// La société trouvée doit contenir ce texte (aux accents et à la casse près).
    var organization = ""
    var emails: [String] = []
    /// 8 derniers chiffres de chaque numéro attendu (et d'aucun autre).
    var phoneTails: [String] = []
    var postalCode = ""
    var city = ""
    /// Nombre de personnes d'une liste « Nom <adresse> ».
    var mailboxes = 0
}

@Suite("Jeu de signatures (analyse locale)")
struct SignatureCorpusTests {
    static let expectations: [String: ExpectedCard] = [
        "fr-classique": ExpectedCard(
            givenName: "Claire", familyName: "Martin", jobTitle: "Responsable des achats", organization: "Groupe Hexagone",
            emails: ["claire.martin@groupe-hexagone.example"], phoneTails: ["39981234", "99001234"],
            postalCode: "75011", city: "Paris"),
        "fr-majuscules": ExpectedCard(
            givenName: "Jean-Pierre", familyName: "Dupont", jobTitle: "Directeur commercial", organization: "Nordlicht Studio",
            emails: ["jean-pierre.dupont@nordlicht-studio.example"], phoneTails: ["99004567", "39984567"]),
        "fr-mentions-legales": ExpectedCard(
            givenName: "Sophie", familyName: "Bernard", jobTitle: "Comptable", organization: "Acme Industries",
            emails: ["sophie.bernard@acme-industries.example"], phoneTails: ["99007788"]),
        "be-bruxelles": ExpectedCard(
            givenName: "Lucas", familyName: "Peeters", jobTitle: "Account Manager", organization: "Orbit Labs",
            emails: ["lucas.peeters@orbit-labs.example"], phoneTails: ["70001234"],
            postalCode: "1000", city: "Bruxelles"),
        "ch-geneve": ExpectedCard(
            givenName: "Anne", familyName: "Favre", jobTitle: "Cheffe de projet", organization: "Helvetia Conseil",
            emails: ["anne.favre@helvetia-conseil.example"], phoneTails: ["20001234", "90001234"],
            postalCode: "1204", city: "Genève"),
        "de-berlin": ExpectedCard(
            givenName: "Jonas", familyName: "Weber", jobTitle: "Leiter Vertrieb", organization: "Beispiel GmbH",
            emails: ["jonas.weber@beispiel.example"], phoneTails: ["98765432", "23456789"],
            postalCode: "10117", city: "Berlin"),
        "uk-london": ExpectedCard(
            givenName: "Oliver", familyName: "Smith", jobTitle: "Head of Partnerships", organization: "Example Ltd",
            emails: ["oliver.smith@example-ltd.example"], phoneTails: ["79460123", "00900123"],
            postalCode: "EC1A 1BB", city: "London"),
        "us-newyork": ExpectedCard(
            givenName: "Emily", familyName: "Johnson", jobTitle: "Senior Product Manager", organization: "Example Corp",
            emails: ["emily.johnson@example-corp.example"], phoneTails: ["25550147", "75550182"],
            postalCode: "10001", city: "New York"),
        "es-madrid": ExpectedCard(
            givenName: "Lucía", familyName: "García", jobTitle: "Directora de marketing", organization: "Ejemplo S.L.",
            emails: ["lucia.garcia@ejemplo.example"], phoneTails: ["10000123", "00000123"],
            postalCode: "28013", city: "Madrid"),
        "it-milano": ExpectedCard(
            givenName: "Marco", familyName: "Rossi", jobTitle: "Responsabile commerciale", organization: "Esempio S.r.l.",
            emails: ["marco.rossi@esempio.example"], phoneTails: ["00001234", "30001234"],
            postalCode: "20121", city: "Milano"),
        "liste-participants": ExpectedCard(mailboxes: 4),
    ]

    static var names: [String] { expectations.keys.sorted() }

    static func text(of name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Signatures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test("Chaque fichier du dossier a son résultat attendu")
    func everyFileHasExpectations() throws {
        let folder = try #require(Bundle.module.url(forResource: "Signatures", withExtension: nil))
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".txt") }
            .map { String($0.dropLast(4)) }
        #expect(Set(files) == Set(Self.expectations.keys))
    }

    @Test("Signature analysée comme attendu", arguments: names)
    func signature(name: String) throws {
        let expected = try #require(Self.expectations[name])
        let result = RuleExtractor().extract(from: try Self.text(of: name))

        if expected.mailboxes > 0 {
            #expect(result.mailboxes.count == expected.mailboxes, "\(name) : personnes de la liste")
            return
        }
        #expect(TextTools.isSameValue(result.givenName, expected.givenName), "\(name) : prénom « \(result.givenName) »")
        #expect(TextTools.isSameValue(result.familyName, expected.familyName), "\(name) : nom « \(result.familyName) »")
        #expect(TextTools.isSameValue(result.jobTitle, expected.jobTitle), "\(name) : poste « \(result.jobTitle) »")
        #expect(TextTools.normalizeForMatch(result.organization).contains(TextTools.normalizeForMatch(expected.organization)),
                "\(name) : société « \(result.organization) »")
        #expect(result.emails.map { $0.lowercased() } == expected.emails, "\(name) : e-mails \(result.emails)")
        let tails = result.phones.map { String($0.digits.suffix(8)) }
        #expect(tails.sorted() == expected.phoneTails.sorted(), "\(name) : numéros \(result.phones.map(\.raw))")
        if !expected.city.isEmpty {
            #expect(result.address?.postalCode == expected.postalCode, "\(name) : code postal « \(result.address?.postalCode ?? "aucun") »")
            #expect(TextTools.isSameValue(result.address?.city ?? "", expected.city), "\(name) : ville « \(result.address?.city ?? "aucune") »")
        }
    }
}
