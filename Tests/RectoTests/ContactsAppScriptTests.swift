import Contacts
import Foundation
import Testing
@testable import Recto

// Script envoyé à l'app Contacts pour mettre à jour une fiche avec note (données fictives).
@Suite("Script de mise à jour par l'app Contacts")
struct ContactsAppScriptTests {
    private func contact(_ fill: (CNMutableContact) -> Void) -> CNContact {
        let c = CNMutableContact()
        c.givenName = "Claire"
        c.familyName = "Martin"
        fill(c)
        return c.copy() as! CNContact
    }

    @Test("Fiche identique : aucun changement")
    func noChange() {
        let a = contact { $0.jobTitle = "Comptable" }
        let script = ContactsAppScript(identifier: "ID", existing: a, desired: a)
        #expect(!script.hasChanges)
    }

    @Test("Champ texte modifié, guillemets et retours à la ligne échappés")
    func textEscaped() {
        let a = contact { _ in }
        let b = contact { $0.jobTitle = "Responsable \"achats\"\nEurope" }
        let script = ContactsAppScript(identifier: "ID", existing: a, desired: b)
        #expect(script.lines == ["set job title of p to \"Responsable \\\"achats\\\"\\nEurope\""])
    }

    @Test("Valeur remplacée sur place, nouvelle valeur ajoutée à la fin")
    func listMerge() {
        let a = contact {
            $0.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "claire@ancien.example" as NSString)]
        }
        let b = contact {
            $0.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "claire@nouveau.example" as NSString),
                                 CNLabeledValue(label: CNLabelHome, value: "claire@maison.example" as NSString)]
        }
        let script = ContactsAppScript(identifier: "ID", existing: a, desired: b)
        #expect(script.lines == [
            "set value of email 1 of p to \"claire@nouveau.example\"",
            "make new email at end of emails of p with properties {label:\"_$!<Home>!$_\", value:\"claire@maison.example\"}"
        ])
    }

    @Test("Valeurs retirées supprimées de la dernière à la première")
    func listRemoval() {
        let phones = ["+33 1 99 00 12 34", "+33 6 99 00 12 34", "+33 1 99 00 56 78"]
        let a = contact { c in c.phoneNumbers = phones.map { CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: $0)) } }
        let b = contact { c in c.phoneNumbers = [CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: phones[0]))] }
        let script = ContactsAppScript(identifier: "ID", existing: a, desired: b)
        #expect(script.lines == ["delete phone 3 of p", "delete phone 2 of p"])
    }

    @Test("Date ajoutée construite à midi, sans dépendre de la langue")
    func customDate() {
        let a = contact { _ in }
        let b = contact {
            $0.dates = [CNLabeledValue(label: "Ajouté depuis Mail", value: DateComponents(year: 2026, month: 11, day: 29) as NSDateComponents)]
        }
        let script = ContactsAppScript(identifier: "ID", existing: a, desired: b)
        #expect(script.lines == ["make new custom date at end of custom dates of p with properties {label:\"Ajouté depuis Mail\", value:my makeDate(2026, 11, 29)}"])
        #expect(script.source(quitAfter: false).contains("on makeDate(y, m, d)"))
    }

    @Test("Messagerie hors de la liste de Contacts : laissée de côté et signalée")
    func unsupportedMessaging() {
        let a = contact { _ in }
        let b = contact {
            $0.instantMessageAddresses = [
                CNLabeledValue(label: nil, value: CNInstantMessageAddress(username: "claire.martin", service: "Teams")),
                CNLabeledValue(label: nil, value: CNInstantMessageAddress(username: "claire.martin", service: CNInstantMessageServiceSkype))
            ]
        }
        let script = ContactsAppScript(identifier: "ID", existing: a, desired: b)
        #expect(script.skipped == ["Teams : claire.martin"])
        #expect(script.lines == ["make new instant message at end of instant messages of p with properties {service type:Skype, user name:\"claire.martin\", label:\"\"}"])
    }

    @Test("Script complet : fiche ciblée, enregistrée, Contacts refermé au besoin")
    func fullSource() {
        let a = contact { _ in }
        let b = contact { $0.organizationName = "Groupe Hexagone" }
        let script = ContactsAppScript(identifier: "ABC:ABPerson", existing: a, desired: b)
        let source = script.source(quitAfter: true)
        #expect(source.contains("set p to person id \"ABC:ABPerson\""))
        #expect(source.contains("\tset organization of p to \"Groupe Hexagone\"\n\tsave\n\tquit\nend tell"))
        #expect(!script.source(quitAfter: false).contains("\tquit"))
    }
}
