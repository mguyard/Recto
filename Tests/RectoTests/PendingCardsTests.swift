import Contacts
import Foundation
import Testing
import RectoExchange
@testable import Recto

// File des fiches en attente : résumés gardés en mémoire, écriture, reprise au lancement,
// et règle d'approbation en lot (données fictives).
@MainActor
@Suite("File des fiches en attente")
struct PendingCardsTests {
    static func session(_ given: String, _ family: String = "", org: String = "", email: String? = nil,
                        text: String? = nil) -> CaptureSession {
        let session = CaptureSession(sourceText: text ?? "\(given) \(family)\n\(org)", origin: .clipboard)
        let card = CardModel()
        card.draft.text = [.givenName: given, .familyName: family, .organizationName: org]
        if let email { card.draft.emails = [LabeledEntry(label: CNLabelWork, value: email)] }
        session.cards = [card]
        session.aiState = .done(1)
        return session
    }

    @Test("Écrite, listée, puis relue par une nouvelle file (relance de Recto)")
    func storeAndReload() throws {
        let temp = PendingStoreTests.TemporaryStore()
        let queue = PendingCards(store: temp.store)
        let first = Self.session("Claire", "Exemple", org: "Exemple SA")
        let second = Self.session("Élise", "Fontaine")
        second.aiState = .running
        #expect(queue.store(first))
        #expect(queue.store(second))
        #expect(queue.summaries.map(\.id) == [second.id, first.id])

        let relaunched = PendingCards(store: temp.store)
        let interrupted = relaunched.load()
        #expect(Set(relaunched.summaries.map(\.id)) == [first.id, second.id])
        #expect(interrupted.map(\.id) == [second.id])
        #expect(relaunched.capture(for: first.id)?.cards.first?.draft.text["organizationName"] == "Exemple SA")
    }

    @Test("Réécrite : garde sa place dans la file (date de première mise en attente)")
    func keepsQueuedAt() throws {
        let temp = PendingStoreTests.TemporaryStore()
        let queue = PendingCards(store: temp.store)
        let session = Self.session("Claire", "Exemple")
        queue.store(session)
        let queuedAt = try #require(queue.summaries.first?.queuedAt)
        session.cards[0].draft.text[.jobTitle] = "Directrice"
        queue.store(session)
        #expect(queue.summaries.count == 1)
        #expect(queue.summaries.first?.queuedAt == queuedAt)
        #expect(queue.capture(for: session.id)?.cards.first?.draft.text["jobTitle"] == "Directrice")
    }

    @Test("Retirée : plus dans la file ni sur le disque")
    func remove() {
        let temp = PendingStoreTests.TemporaryStore()
        let queue = PendingCards(store: temp.store)
        let session = Self.session("Claire", "Exemple")
        queue.store(session)
        queue.markOpen(session.id)
        queue.remove(session.id)
        #expect(!queue.contains(session.id))
        #expect(queue.capture(for: session.id) == nil)
        #expect(queue.openIDs.isEmpty)
    }

    @Test("Fiche ouverte à l'écran : toujours dans la file, mais plus listée")
    func openCardsHidden() {
        let temp = PendingStoreTests.TemporaryStore()
        let queue = PendingCards(store: temp.store)
        let session = Self.session("Claire", "Exemple")
        queue.store(session)
        queue.markOpen(session.id)
        #expect(queue.contains(session.id))
        #expect(queue.waiting.isEmpty)
        queue.markClosed(session.id)
        #expect(queue.waiting.map(\.id) == [session.id])
    }

    @Test("Même texte capturé à nouveau : la fiche en attente est retrouvée")
    func matchingText() {
        let temp = PendingStoreTests.TemporaryStore()
        let queue = PendingCards(store: temp.store)
        let session = Self.session("Claire", "Exemple", text: "Claire Exemple\nExemple SA")
        queue.store(session)
        #expect(queue.matching(text: "  Claire Exemple\nExemple SA\n") == session.id)
        #expect(queue.matching(text: "Autre texte") == nil)
        #expect(queue.matching(text: "   ") == nil)
    }

    @Test("Titre : nom, sinon entreprise, sinon e-mail ; plusieurs personnes séparées par des virgules")
    func summaryTitles() {
        func title(_ session: CaptureSession) -> String {
            PendingCards.Summary(capture: PendingCapture(session: session, queuedAt: .now)).title
        }
        #expect(title(Self.session("Claire", "Exemple", org: "Exemple SA")) == "Claire Exemple")
        #expect(title(Self.session("", org: "Exemple SA")) == "Exemple SA")
        #expect(title(Self.session("", email: "contact@exemple.example")) == "contact@exemple.example")

        let group = Self.session("Claire", "Exemple")
        let elise = CardModel()
        elise.draft.text = [.givenName: "Élise", .familyName: "Fontaine"]
        group.cards.append(elise)
        #expect(title(group) == "Claire Exemple, Élise Fontaine")
    }

    @Test("État résumé : en analyse, échec, prête ; doublon des seules fiches incluses")
    func summaryState() {
        func summary(_ session: CaptureSession) -> PendingCards.Summary {
            PendingCards.Summary(capture: PendingCapture(session: session, queuedAt: .now))
        }
        let session = Self.session("Claire", "Exemple", org: "Exemple SA")
        #expect(summary(session).state == .ready)
        #expect(summary(session).organization == "Exemple SA")
        session.aiState = .running
        #expect(summary(session).state == .analyzing)
        session.aiState = .failed("Échec")
        #expect(summary(session).state == .failed)

        session.cards[0].duplicate = DuplicateMatch(contact: CNMutableContact(), reason: .name)
        #expect(summary(session).hasDuplicate)
        session.cards[0].included = false
        #expect(!summary(session).hasDuplicate)
    }
}

// Règle de « Tout approuver » : seule une fiche sans doublon, ou dont l'utilisateur a tranché
// le doublon (même contact, inchangé), est enregistrée sans être rouverte.
@Suite("Approbation en lot")
struct ApprovalCheckTests {
    let decision = DuplicateDecision(contactID: "C1", fingerprint: "F1")

    @Test("Sans doublon : approuvable")
    func noDuplicate() {
        #expect(ApprovalCheck.verdict(currentDuplicateID: nil, currentFingerprint: nil, decision: nil, saveMode: .create) == .approvable)
        // Proposition « mettre à jour » de l'analyse pour un contact supprimé depuis : on crée.
        #expect(ApprovalCheck.verdict(currentDuplicateID: nil, currentFingerprint: nil, decision: nil, saveMode: .update) == .approvable)
    }

    @Test("Doublon non tranché : à revoir")
    func unresolved() {
        #expect(ApprovalCheck.verdict(currentDuplicateID: "C1", currentFingerprint: "F1", decision: nil, saveMode: .update) == .duplicateUnresolved)
        #expect(ApprovalCheck.verdict(currentDuplicateID: "C1", currentFingerprint: "F1", decision: nil, saveMode: .create) == .duplicateUnresolved)
    }

    @Test("Doublon tranché, même contact inchangé : approuvable")
    func resolved() {
        #expect(ApprovalCheck.verdict(currentDuplicateID: "C1", currentFingerprint: "F1", decision: decision, saveMode: .update) == .approvable)
        #expect(ApprovalCheck.verdict(currentDuplicateID: "C1", currentFingerprint: "F1", decision: decision, saveMode: .create) == .approvable)
    }

    @Test("Autre contact trouvé depuis la décision : à revoir")
    func newDuplicate() {
        #expect(ApprovalCheck.verdict(currentDuplicateID: "C2", currentFingerprint: "F2", decision: decision, saveMode: .update) == .newDuplicate)
    }

    @Test("Fiche à mettre à jour modifiée ou supprimée depuis : à revoir")
    func existingChanged() {
        #expect(ApprovalCheck.verdict(currentDuplicateID: "C1", currentFingerprint: "F9", decision: decision, saveMode: .update) == .existingContactChanged)
        #expect(ApprovalCheck.verdict(currentDuplicateID: nil, currentFingerprint: nil, decision: decision, saveMode: .update) == .existingContactChanged)
    }

    @Test("Créer une nouvelle fiche : les changements de l'existante n'importent pas")
    func createIgnoresChanges() {
        #expect(ApprovalCheck.verdict(currentDuplicateID: "C1", currentFingerprint: "F9", decision: decision, saveMode: .create) == .approvable)
        #expect(ApprovalCheck.verdict(currentDuplicateID: nil, currentFingerprint: nil, decision: decision, saveMode: .create) == .approvable)
    }
}

// Empreinte d'une fiche Contacts : change avec n'importe laquelle de ses valeurs.
@Suite("Empreinte d'une fiche Contacts")
struct ContactFingerprintTests {
    static func contact() -> CNMutableContact {
        let contact = CNMutableContact()
        contact.givenName = "Claire"
        contact.familyName = "Exemple"
        contact.jobTitle = "Directrice"
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+33 6 00 00 00 00"))]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "claire@exemple.example" as NSString)]
        return contact
    }

    @Test("Même contenu : même empreinte, stable d'un calcul à l'autre")
    func stable() {
        let contact = Self.contact()
        #expect(ContactFingerprint.of(contact) == ContactFingerprint.of(contact))
        #expect(ContactFingerprint.of(contact).count == 64)
    }

    @Test("Un champ simple, un numéro, une étiquette ou une adresse changent l'empreinte")
    func changes() {
        let reference = ContactFingerprint.of(Self.contact())

        let job = Self.contact()
        job.jobTitle = "Présidente"
        #expect(ContactFingerprint.of(job) != reference)

        let phone = Self.contact()
        phone.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+33 6 11 11 11 11"))]
        #expect(ContactFingerprint.of(phone) != reference)

        let label = Self.contact()
        label.emailAddresses = [label.emailAddresses[0].settingLabel(CNLabelHome)]
        #expect(ContactFingerprint.of(label) != reference)

        let address = Self.contact()
        let postal = CNMutablePostalAddress()
        postal.city = "Paris"
        address.postalAddresses = [CNLabeledValue(label: CNLabelWork, value: postal)]
        #expect(ContactFingerprint.of(address) != reference)
    }
}
