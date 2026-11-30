import Contacts
import Testing
@testable import Recto

// Données d'exemple fictives uniquement.

@Suite("Codes QR de contact (ContactCode)")
struct ContactCodeTests {
    @Test("vCard gardée telle quelle")
    func vCardKept() {
        let payload = "BEGIN:VCARD\nVERSION:3.0\nFN:Claire Martin\nEND:VCARD"
        #expect(ContactCode.vCard(from: payload) == payload)
    }

    @Test("MeCard convertie en vCard lisible par Contacts")
    func meCardConverted() throws {
        let payload = "MECARD:N:Martin,Claire;ORG:Groupe Hexagone;TITLE:Responsable infrastructure;TEL:+33612345678;"
            + "EMAIL:claire.martin@groupe-hexagone.example;URL:https://groupe-hexagone.example;"
            + "ADR:,,12 rue des Lilas,Paris,,75011,France;;"
        let card = try #require(ContactCode.vCard(from: payload))
        let contact = try #require(try CNContactVCardSerialization.contacts(with: Data(card.utf8)).first)
        #expect(contact.givenName == "Claire")
        #expect(contact.familyName == "Martin")
        #expect(contact.organizationName == "Groupe Hexagone")
        #expect(contact.jobTitle == "Responsable infrastructure")
        #expect(contact.phoneNumbers.first?.value.stringValue == "+33612345678")
        #expect(contact.emailAddresses.first?.value as String? == "claire.martin@groupe-hexagone.example")
        let address = try #require(contact.postalAddresses.first?.value)
        #expect(address.street == "12 rue des Lilas")
        #expect(address.postalCode == "75011")
        #expect(address.city == "Paris")
    }

    @Test("MeCard : caractères échappés (\\; \\, \\:)")
    func meCardEscapes() throws {
        let payload = #"MECARD:N:Leroy\, Jr,Paul;ORG:Acme\; Industries;;"#
        let card = try #require(ContactCode.vCard(from: payload))
        let contact = try #require(try CNContactVCardSerialization.contacts(with: Data(card.utf8)).first)
        #expect(contact.familyName == "Leroy, Jr")
        #expect(contact.givenName == "Paul")
        #expect(contact.organizationName == "Acme; Industries")
    }

    @Test("Lien web d'un code ajouté au texte ; autre contenu ignoré")
    func links() {
        #expect(ContactCode.link(from: "https://www.linkedin.com/in/claire-martin-exemple") == "https://www.linkedin.com/in/claire-martin-exemple")
        #expect(ContactCode.link(from: "www.groupe-hexagone.example") == "www.groupe-hexagone.example")
        #expect(ContactCode.link(from: "WIFI:S:Reseau;T:WPA;P:secret;;") == nil)
        #expect(ContactCode.vCard(from: "https://groupe-hexagone.example") == nil)
    }
}
