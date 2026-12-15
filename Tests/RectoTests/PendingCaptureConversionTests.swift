import Contacts
import Foundation
import Testing
import RectoExchange
@testable import Recto

// Capture en mémoire → fichier JSON → capture relue : rien de ce que l'utilisateur a vu ou
// choisi ne doit se perdre (données fictives).
@MainActor
@Suite("Fiches en attente : conversion")
struct PendingCaptureConversionTests {
    static let date = Date(timeIntervalSince1970: 1_765_000_000.5)

    /// Deux personnes, toutes les sortes de valeurs, et des choix faits à la main.
    static func makeSession() -> CaptureSession {
        let session = CaptureSession(sourceText: "Claire Exemple\nÉlise Fontaine", origin: .selection(app: "Mail"), startedAt: date)
        let claire = CardModel()
        let d = claire.draft
        d.text = [.givenName: "Claire", .familyName: "Exemple", .jobTitle: "Directrice", .organizationName: "Exemple SA"]
        d.birthday = date
        d.phones = [LabeledEntry(label: CNLabelPhoneNumberMobile, value: "+33 6 00 00 00 00", original: "06 00 00 00 00",
                                 region: "FR", labelIsGuess: true)]
        d.emails = [LabeledEntry(label: CNLabelWork, value: "claire@exemple.example")]
        d.urls = [LabeledEntry(label: CNLabelWork, value: "https://exemple.example")]
        d.addresses = [PostalEntry(street: "1 rue de l'Exemple", postalCode: "75000", city: "Paris",
                                   country: "France", isoCountryCode: "FR")]
        d.socialProfiles = [SocialEntry(service: CNSocialProfileServiceLinkedIn, url: "https://www.linkedin.com/in/exemple")]
        d.instantMessages = [MessagingEntry(service: "Skype", username: "claire.exemple")]
        d.dates = [DateEntry(label: CNLabelDateAnniversary, date: date)]
        d.relations = [LabeledEntry(label: CNLabelContactRelationAssistant, value: "Élise Fontaine")]
        d.addedFields = [.nickname, .relations]
        claire.edited = [.jobTitle, .phones]
        claire.included = false
        claire.saveMode = .update
        claire.suggestedSaveMode = .create
        claire.excludedFields = [.departmentName]
        claire.excludedEntries = [d.phones[0].id]
        claire.mergeChoices = [d.emails[0].id: .replace("EXISTING-EMAIL"), d.urls[0].id: .add]
        claire.duplicateDecision = DuplicateDecision(contactID: "CONTACT-1", fingerprint: "abc")
        claire.accountID = "account-1"
        claire.groupID = "group-1"
        claire.updateAccountID = "account-2"
        claire.movesPerson = true
        claire.unifiedChoices = UnifiedCard.Choices(picked: ["jobTitle": "jobTitle|chef de projet"], excluded: ["phones|11111111"])
        claire.useLogo = false
        claire.replacePhoto = true

        let elise = CardModel()
        elise.draft.text = [.givenName: "Élise", .familyName: "Fontaine"]
        elise.accountID = "account-1"

        session.cards = [claire, elise]
        session.selectedID = elise.id
        session.aiState = .failed("Apple Intelligence failed, local analysis kept.")
        return session
    }

    /// Passage par le JSON, comme sur le disque.
    static func throughJSON(_ capture: PendingCapture) throws -> PendingCapture {
        try PendingStore.decode(PendingStore.encoder.encode(capture))
    }

    static func expectSame(_ a: CardModel, _ b: CardModel) {
        #expect(a.id == b.id)
        #expect(a.draft.text == b.draft.text)
        #expect(a.draft.birthday == b.draft.birthday)
        #expect(a.draft.phones == b.draft.phones)
        #expect(a.draft.emails == b.draft.emails)
        #expect(a.draft.urls == b.draft.urls)
        #expect(a.draft.addresses == b.draft.addresses)
        #expect(a.draft.socialProfiles == b.draft.socialProfiles)
        #expect(a.draft.instantMessages == b.draft.instantMessages)
        #expect(a.draft.dates == b.draft.dates)
        #expect(a.draft.relations == b.draft.relations)
        #expect(a.draft.addedFields == b.draft.addedFields)
        #expect(a.edited == b.edited)
        #expect(a.included == b.included)
        #expect(a.saveMode == b.saveMode)
        #expect(a.suggestedSaveMode == b.suggestedSaveMode)
        #expect(a.excludedFields == b.excludedFields)
        #expect(a.excludedEntries == b.excludedEntries)
        #expect(a.mergeChoices == b.mergeChoices)
        #expect(a.duplicateDecision == b.duplicateDecision)
        #expect(a.accountID == b.accountID)
        #expect(a.groupID == b.groupID)
        #expect(a.updateAccountID == b.updateAccountID)
        #expect(a.movesPerson == b.movesPerson)
        #expect(a.unifiedChoices == b.unifiedChoices)
        #expect(a.useLogo == b.useLogo)
        #expect(a.replacePhoto == b.replacePhoto)
    }

    @Test("Capture relue à l'identique : valeurs, identifiants, choix de l'utilisateur")
    func roundTrip() throws {
        let session = Self.makeSession()
        let capture = try Self.throughJSON(PendingCapture(session: session, queuedAt: Self.date))
        let restored = CaptureSession.restoring(capture).session

        #expect(restored.id == session.id)
        #expect(restored.sourceText == session.sourceText)
        #expect(restored.startedAt == session.startedAt)
        #expect(restored.origin.record == session.origin.record)
        #expect(restored.selectedID == session.selectedID)
        #expect(restored.aiState == session.aiState)
        #expect(restored.cards.count == 2)
        for (a, b) in zip(session.cards, restored.cards) {
            Self.expectSame(a, b)
        }
    }

    @Test("Analyse en cours : fichier « analyzing », sinon « ready »")
    func status() {
        let session = Self.makeSession()
        session.aiState = .running
        #expect(PendingCapture(session: session, queuedAt: Self.date).status == .analyzing)
        session.aiState = .done(2)
        #expect(PendingCapture(session: session, queuedAt: Self.date).status == .ready)
    }

    @Test("Doublon de chaque fiche transmis à la relecture")
    func previousDuplicates() throws {
        let session = Self.makeSession()
        let existing = CNMutableContact()
        existing.givenName = "Claire"
        session.cards[0].duplicate = DuplicateMatch(contact: existing, reason: .email)
        let capture = PendingCapture(session: session, queuedAt: Self.date)
        let previous = CaptureSession.restoring(capture).previousDuplicates
        #expect(previous == [session.cards[0].id: existing.identifier])
    }

    @Test("Origine conservée", arguments: [
        CaptureOrigin.selection(app: "Mail"), .selection(app: nil), .service(app: "Notes"), .clipboard,
        .screenCapture, .camera, .file(name: "signature.pdf"), .vCard, .shortcut, .manual
    ])
    func origins(origin: CaptureOrigin) {
        let restored = CaptureOrigin(record: origin.record)
        #expect(restored.record == origin.record)
        #expect(restored.sourceName == origin.sourceName)
        #expect(restored.symbol == origin.symbol)
    }

    @Test("État de l'analyse conservé", arguments: [
        AIState.idle, .running, .done(1.25), .unavailable("Indisponible"), .failed("Échec"), .disabled, .imported
    ])
    func aiStates(state: AIState) {
        #expect(AIState(record: state.record) == state)
    }

    @Test("Valeurs inconnues (format plus récent) ignorées sans erreur")
    func unknownValues() {
        let record = PendingCapture.Card(
            id: UUID(),
            draft: DraftSnapshot(text: ["givenName": "Claire", "futureField": "?"], addedFields: ["futureField", "nickname"]),
            edited: ["futureField", "jobTitle"], included: true, saveMode: "merge-later", suggestedSaveMode: "create",
            excludedFields: ["futureField"], excludedEntries: [], mergeChoices: [], duplicateIdentifier: nil,
            duplicateDecision: nil, accountID: "", groupID: nil, useLogo: true, replacePhoto: false
        )
        let capture = PendingCapture(
            id: UUID(), origin: .init(kind: "futureOrigin"), sourceText: "Claire", startedAt: Self.date, queuedAt: Self.date,
            status: .ready, analysis: .init(state: "futureState"), selectedCardID: nil, cards: [record]
        )
        let session = CaptureSession.restoring(capture).session
        let card = session.cards[0]
        #expect(card.draft.text == [.givenName: "Claire"])
        #expect(card.draft.addedFields == [.nickname])
        #expect(card.edited == [.jobTitle])
        #expect(card.excludedFields.isEmpty)
        #expect(card.saveMode == .create)
        #expect(session.origin.record.kind == "manual")
        #expect(session.aiState == .idle)
    }

    @Test("Fiche sélectionnée absente du fichier : la première est sélectionnée")
    func missingSelection() {
        var capture = PendingCapture(session: Self.makeSession(), queuedAt: Self.date)
        capture.selectedCardID = UUID()
        let session = CaptureSession.restoring(capture).session
        #expect(session.selectedID == capture.cards[0].id)
        #expect(session.selectedCard?.id == capture.cards[0].id)
    }

    @Test("Deux choix pour la même valeur (fichier retouché) : pas de plantage, le dernier l'emporte")
    func duplicatedMergeChoices() {
        var capture = PendingCapture(session: Self.makeSession(), queuedAt: Self.date)
        let entry = UUID()
        capture.cards[0].mergeChoices = [.init(entryID: entry, replacing: "A"), .init(entryID: entry, replacing: nil)]
        let card = CaptureSession.restoring(capture).session.cards[0]
        #expect(card.mergeChoices == [entry: .add])
    }
}
