import Contacts
import Foundation
import Testing
@testable import Recto

// Vue réunie du nettoyage des doublons : valeurs de toutes les fiches d'une personne et du texte
// analysé, avec leur provenance, et fiche gardée écrite exactement comme cochée (données fictives).
@MainActor
@Suite("Vue réunie des fiches d'une personne")
struct UnifiedCardTests {
    /// Fiche Exchange gardée, fiche iCloud à supprimer, texte analysé.
    static func sources() -> [UnifiedCard.Source] {
        let exchange = CNMutableContact()
        exchange.givenName = "Paul"
        exchange.familyName = "Testeur"
        exchange.jobTitle = "Chef de projet"
        exchange.organizationName = "Exemple SA"
        exchange.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "paul.testeur@exemple.example")]
        exchange.phoneNumbers = [CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: "+33 1 44 44 44 44"))]

        let icloud = CNMutableContact()
        icloud.givenName = "Paul"
        icloud.familyName = "Testeur"
        icloud.emailAddresses = [CNLabeledValue(label: CNLabelHome, value: "Paul.Testeur@exemple.example")]
        icloud.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "06 33 33 33 33"))]
        icloud.birthday = DateComponents(year: 1985, month: 3, day: 12)
        let address = CNMutablePostalAddress()
        address.street = "3 rue de l'Exemple"
        address.city = "Lyon"
        icloud.postalAddresses = [CNLabeledValue(label: CNLabelHome, value: address)]

        let analyzed = CNMutableContact()
        analyzed.givenName = "Paul"
        analyzed.familyName = "Testeur"
        analyzed.jobTitle = "Chef de projet senior"
        analyzed.organizationName = "Exemple SA"
        analyzed.phoneNumbers = [CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: "+33 1 55 55 55 55"))]

        return [
            UnifiedCard.Source(name: "Exchange", contact: exchange),
            UnifiedCard.Source(name: "iCloud", contact: icloud),
            UnifiedCard.Source(name: "Signature", contact: analyzed)
        ]
    }

    static func field(_ kind: FieldKind, in fields: [UnifiedCard.Field]) -> UnifiedCard.Field? {
        fields.first { $0.kind == kind }
    }

    @Test("Une valeur présente dans plusieurs fiches n'apparaît qu'une fois, avec toutes ses provenances")
    func mergesSameValue() throws {
        let fields = UnifiedCard.fields(Self.sources())
        let emails = try #require(Self.field(.emails, in: fields))
        #expect(emails.values.count == 1)
        #expect(emails.values[0].sources == ["Exchange", "iCloud"])
        let company = try #require(Self.field(.organizationName, in: fields))
        #expect(company.values.count == 1)
        #expect(company.values[0].sources == ["Exchange", "Signature"])
    }

    @Test("Les numéros se comparent sur les chiffres : trois numéros distincts, dans l'ordre des fiches")
    func phonesInSourceOrder() throws {
        let phones = try #require(Self.field(.phones, in: UnifiedCard.fields(Self.sources())))
        #expect(phones.values.map(\.sources) == [["Exchange"], ["iCloud"], ["Signature"]])
    }

    @Test("Champ simple aux valeurs différentes : celle du texte analysé par défaut, sinon le choix")
    func singleFieldChoice() throws {
        let job = try #require(Self.field(.jobTitle, in: UnifiedCard.fields(Self.sources())))
        #expect(job.values.count == 2)
        #expect(UnifiedCard.chosen(job, choices: .init(), preferredSource: "Signature")?.text == "Chef de projet senior")
        let picked = UnifiedCard.Choices(picked: [job.id: job.values[0].id])
        #expect(UnifiedCard.chosen(job, choices: picked, preferredSource: "Signature")?.text == "Chef de projet")
    }

    @Test("Rien de décoché : la fiche gardée reçoit toutes les valeurs, les siennes en tête")
    func applyKeepsEverything() {
        let sources = Self.sources()
        let kept = sources[0].contact.mutableCopy() as! CNMutableContact
        let keptPhoneID = kept.phoneNumbers[0].identifier
        UnifiedCard.apply(sources, choices: .init(), preferredSource: "Signature", to: kept)
        #expect(kept.jobTitle == "Chef de projet senior")
        #expect(kept.phoneNumbers.map(\.value.stringValue) == ["+33 1 44 44 44 44", "06 33 33 33 33", "+33 1 55 55 55 55"])
        #expect(kept.phoneNumbers[0].identifier == keptPhoneID)
        #expect(kept.emailAddresses.count == 1)
        #expect(kept.birthday?.year == 1985)
        #expect(kept.postalAddresses.count == 1)
    }

    @Test("Décoché : retiré, y compris une valeur de la fiche gardée ; champ simple décoché vidé")
    func applyRemovesUnchecked() throws {
        let sources = Self.sources()
        let fields = UnifiedCard.fields(sources)
        let phones = try #require(Self.field(.phones, in: fields))
        let address = try #require(Self.field(.addresses, in: fields))
        let choices = UnifiedCard.Choices(excluded: [phones.values[0].id, address.values[0].id, FieldKind.birthday.rawValue])
        let kept = sources[0].contact.mutableCopy() as! CNMutableContact
        UnifiedCard.apply(sources, choices: choices, preferredSource: "Signature", to: kept)
        #expect(kept.phoneNumbers.map(\.value.stringValue) == ["06 33 33 33 33", "+33 1 55 55 55 55"])
        #expect(kept.postalAddresses.isEmpty)
        #expect(kept.birthday == nil)
    }

    @Test("Nouvelle fiche (personne réunie dans un autre compte) : les valeurs cochées de toutes les fiches")
    func applyToNewCard() {
        let sources = Array(Self.sources().dropFirst())
        let contact = CNMutableContact()
        UnifiedCard.apply(sources, choices: .init(), preferredSource: "Signature", to: contact)
        #expect(contact.givenName == "Paul")
        #expect(contact.jobTitle == "Chef de projet senior")
        #expect(contact.phoneNumbers.count == 2)
        #expect(contact.emailAddresses.map { $0.value as String } == ["Paul.Testeur@exemple.example"])
    }
}

// Fiches supprimées par le nettoyage des doublons : jamais d'après le nom seul, jamais la fiche
// gardée, jamais une fiche dont le compte est inconnu (données fictives).
@MainActor
@Suite("Fiches à supprimer (nettoyage des doublons)", .serialized)
struct CardsToRemoveTests {
    static func linked(_ id: String, account: String) -> LinkedCard {
        let contact = CNMutableContact()
        contact.givenName = id
        return LinkedCard(contact: contact, accountID: account, isExchange: account == "exchange", containsMatch: true)
    }

    /// Fiche de Paul, doublon lié Exchange + iCloud, réglage donné ; le réglage est rétabli après.
    static func withCard(_ mode: DuplicateCleanup, reason: DuplicateMatch.Reason = .email,
                         cards: [LinkedCard] = [linked("exchange-card", account: "exchange"), linked("icloud-card", account: "icloud")],
                         _ body: (CardModel) -> Void) {
        let settings = AppSettings.shared
        let previous = settings.duplicateCleanup
        settings.duplicateCleanup = mode
        defer { settings.duplicateCleanup = previous }
        let card = CardModel()
        card.draft.text = [.givenName: "Paul", .familyName: "Testeur"]
        card.duplicate = DuplicateMatch(contact: CNContact(), reason: reason, cards: cards)
        card.accountID = "exchange"
        card.saveMode = .update
        card.suggestedSaveMode = .update
        body(card)
    }

    @Test("Réglage « Les garder » : rien à supprimer")
    func keepSetting() {
        Self.withCard(.keep) { #expect($0.cardsToRemove.isEmpty) }
    }

    @Test("Mise à jour : les autres fiches, jamais la fiche gardée")
    func updateKeepsTarget() {
        Self.withCard(.ask) { card in
            #expect(card.cardsToRemove.map(\.contact.givenName) == ["icloud-card"])
            card.updateAccountID = "icloud"
            #expect(card.cardsToRemove.map(\.contact.givenName) == ["exchange-card"])
        }
    }

    @Test("Doublon trouvé par le nom seul : rien à supprimer (un homonyme)")
    func nameOnly() {
        Self.withCard(.automatic, reason: .name) { #expect($0.cardsToRemove.isEmpty) }
    }

    @Test("Fiche dont le compte est inconnu : gardée")
    func unknownAccount() {
        let cards = [Self.linked("exchange-card", account: "exchange"), Self.linked("unknown-card", account: "")]
        Self.withCard(.automatic, cards: cards) { #expect($0.cardsToRemove.isEmpty) }
    }

    @Test("Création : seulement pour un déplacement de la même personne")
    func createOnlyWhenMoving() {
        Self.withCard(.automatic) { card in
            card.saveMode = .create
            #expect(card.cardsToRemove.isEmpty)
            card.movesPerson = true
            #expect(card.cardsToRemove.count == 2)
            card.suggestedSaveMode = .create
            #expect(card.cardsToRemove.isEmpty)
        }
    }

    @Test("Choix de la fiche réunie : la fiche doit être relue dans Recto")
    func combinedChoicesNeedReview() {
        let card = CardModel()
        #expect(!card.usesCombinedChoices)
        card.unifiedChoices.excluded.insert("phones|11111111")
        #expect(card.usesCombinedChoices)
        card.unifiedChoices = UnifiedCard.Choices()
        card.movesPerson = true
        #expect(card.usesCombinedChoices)
    }
}
