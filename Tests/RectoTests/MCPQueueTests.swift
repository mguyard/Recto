import Contacts
import Foundation
import Testing
import RectoExchange
@testable import Recto

// Serveur MCP : ce que fait recto-mcp pour l'agent (dépôt, liste, détail, demandes), et la file
// côté Recto (textes reçus, fiches retirées une à une, traces). Données fictives.
@Suite("Serveur MCP : file et client de l'agent")
struct MCPQueueTests {
    /// Dossier de file temporaire, propre à chaque test.
    final class TemporaryQueue {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent("recto-mcp-tests-\(UUID().uuidString)")
        var paths: QueuePaths { QueuePaths(bundleIdentifier: "com.exemple.recto", applicationSupport: support) }
        var client: MCPQueueClient { MCPQueueClient(paths: paths) }
        deinit { try? FileManager.default.removeItem(at: support) }

        func enable() throws {
            try QueueFiles.write(["enabled": true], to: paths.mcpEnabledMarker)
        }
    }

    static let signature = "Élise Fontaine\nResponsable des achats\nFontaine & Associés\nelise.fontaine@fontaine-associes.example"

    static func capture(status: PendingCapture.Status = .ready, analysis: String = "done", text: String = signature,
                        origin: String = "mcp", duplicate: Bool = false) -> PendingCapture {
        let draft = DraftSnapshot(
            text: ["givenName": "Élise", "familyName": "Fontaine", "organizationName": "Fontaine & Associés"],
            phones: [.init(id: UUID(), label: "_$!<Mobile>!$_", value: "+33 6 00 00 00 01", original: nil, region: "FR", labelIsGuess: false)],
            emails: [.init(id: UUID(), label: "_$!<Work>!$_", value: "elise.fontaine@fontaine-associes.example", original: nil, region: nil, labelIsGuess: false)]
        )
        let card = PendingCapture.Card(
            id: UUID(), draft: draft, edited: [], included: true, saveMode: "create", suggestedSaveMode: "create",
            excludedFields: [], excludedEntries: [], mergeChoices: [],
            duplicateIdentifier: duplicate ? "C1" : nil, duplicateName: duplicate ? "Élise Fontaine" : nil,
            duplicateReason: duplicate ? "email" : nil, duplicateDecision: nil,
            accountID: "", groupID: nil, useLogo: true, replacePhoto: false
        )
        return PendingCapture(
            id: UUID(), submissionID: origin == "mcp" ? UUID() : nil, origin: .init(kind: origin, detail: "Mail — Lancement"),
            sourceText: text, startedAt: .now, queuedAt: .now, status: status,
            analysis: .init(state: analysis), selectedCardID: card.id, cards: status == .queued ? [] : [card]
        )
    }

    // MARK: Envoi

    @Test("Serveur désactivé : refus explicite, rien n'est déposé")
    func disabled() throws {
        let queue = TemporaryQueue()
        #expect(throws: MCPQueueClient.ClientError.disabled) { try queue.client.submit(texts: [Self.signature], source: nil) }
        #expect(throws: MCPQueueClient.ClientError.disabled) { try queue.client.request(.approve, cardIDs: [UUID()]) }
        // Désactivé, rien n'est lisible non plus : ni la liste ni le détail des fiches en attente.
        let capture = Self.capture()
        try queue.paths.store.save(capture)
        #expect(throws: MCPQueueClient.ClientError.disabled) { try queue.client.listCards() }
        #expect(throws: MCPQueueClient.ClientError.disabled) { try queue.client.card(id: capture.cards[0].id) }
        #expect(QueueFiles.readAll(InboxBatch.self, in: queue.paths.inbox).isEmpty)
    }

    @Test("Textes vides, trop longs, en double ou déjà en attente : ignorés et signalés")
    func submitFilters() throws {
        let queue = TemporaryQueue()
        try queue.enable()
        try queue.paths.store.save(Self.capture(text: "Bastien Morel\nMorel Industrie"))
        let response = try queue.client.submit(texts: [
            Self.signature, "   ", String(repeating: "a", count: MCPQueueClient.maxCharacters + 1),
            Self.signature.uppercased(), "  bastien morel\nmorel industrie  "
        ], source: "  Mail — Lancement  ")
        #expect(response.accepted.count == 1)
        #expect(response.accepted.first?.preview == "Élise Fontaine")
        #expect(response.skipped.map(\.index) == [1, 2, 3, 4])

        let batches = QueueFiles.readAll(InboxBatch.self, in: queue.paths.inbox)
        #expect(batches.count == 1)
        #expect(batches.first?.value.source == "Mail — Lancement")
        #expect(batches.first?.value.items.map(\.text) == [Self.signature])

        // Le même texte renvoyé plus tard est reconnu dans l'inbox.
        #expect(try queue.client.submit(texts: [Self.signature], source: nil).accepted.isEmpty)
    }

    @Test("Au-delà de 200 textes ou sans texte : erreur")
    func submitLimits() throws {
        let queue = TemporaryQueue()
        try queue.enable()
        #expect(throws: MCPQueueClient.ClientError.tooManyTexts(201)) {
            try queue.client.submit(texts: Array(repeating: "x", count: 201), source: nil)
        }
        #expect(throws: MCPQueueClient.ClientError.noTexts) { try queue.client.submit(texts: [], source: nil) }
    }

    // MARK: Liste et détail

    @Test("Liste : textes en file, fiches par état, traces ; filtres par état et origine")
    func listing() throws {
        let queue = TemporaryQueue()
        try queue.enable()
        _ = try queue.client.submit(texts: ["Inès Garnier\nGarnier Conseil"], source: nil)
        try queue.paths.store.save(Self.capture())
        try queue.paths.store.save(Self.capture(analysis: "failed", text: "Hugo Lemaire"))
        try queue.paths.store.save(Self.capture(status: .queued, text: "Théo Marchand"))
        try queue.paths.store.save(Self.capture(text: "Léa Dupuis", origin: "clipboard"))
        let trace = CardTrace(cardID: UUID(), captureID: UUID(), submissionID: UUID(), status: .saved, title: "Camille Rousseau", contactID: "X")
        try QueueFiles.write(trace, to: queue.paths.done.appendingPathComponent("\(trace.cardID.uuidString).json"))

        let all = try queue.client.listCards()
        #expect(all.count == 6)
        #expect(Set(all.map(\.status)) == ["queued", "ready", "failed", "saved"])
        #expect(all.filter { $0.status == "queued" }.count == 2)
        #expect(all.filter { $0.status == "queued" }.allSatisfy { $0.card_id == nil })
        #expect(try queue.client.listCards(status: "ready").count == 2)
        #expect(try queue.client.listCards(origin: "manual").count == 1)
        #expect(try queue.client.listCards(status: "ready", origin: "mcp").count == 1)
        #expect(try queue.client.listCards(status: "saved").first?.title == "Camille Rousseau")
    }

    @Test("Détail : champs, étiquettes lisibles, doublon, texte source à part")
    func detail() throws {
        let queue = TemporaryQueue()
        try queue.enable()
        let capture = Self.capture(duplicate: true)
        try queue.paths.store.save(capture)
        let card = try #require(try queue.client.card(id: capture.cards[0].id))
        #expect(card.title == "Élise Fontaine")
        #expect(card.fields["organizationName"] == "Fontaine & Associés")
        #expect(card.phones.first?.label == "Mobile")
        #expect(card.phones.first?.country == "FR")
        #expect(card.emails.first?.label == "Work")
        #expect(card.duplicate?.existing_contact == "Élise Fontaine")
        #expect(card.duplicate?.matched_by == "email")
        #expect(card.duplicate?.settled_by_user == false)
        #expect(card.source_text_untrusted == Self.signature)
        #expect(try queue.client.card(id: UUID()) == nil)
    }

    // MARK: Demandes

    @Test("Demande déposée, puis réponse de Recto lue une seule fois")
    func requestAndResult() throws {
        let queue = TemporaryQueue()
        try queue.enable()
        let cardID = UUID()
        let requestID = try queue.client.request(.reject, cardIDs: [cardID])
        let requests = QueueFiles.readAll(QueueRequest.self, in: queue.paths.requests)
        #expect(requests.map(\.value.action) == [.reject])
        #expect(requests.first?.value.cardIDs == [cardID])
        #expect(throws: MCPQueueClient.ClientError.noCards) { try queue.client.request(.approve, cardIDs: []) }

        #expect(queue.client.takeResult(for: requestID) == nil)
        // Date exacte en binaire : le JSON garde les millisecondes.
        let result = QueueResult(requestID: requestID, completedAt: Date(timeIntervalSince1970: 1_765_000_000.5),
                                 outcomes: [.init(status: "rejected", cardID: cardID)])
        try QueueFiles.write(result, to: queue.paths.results.appendingPathComponent("\(requestID.uuidString).json"))
        #expect(queue.client.takeResult(for: requestID) == result)
        #expect(queue.client.takeResult(for: requestID) == nil)
    }

    @Test("Traces gardées 7 jours, puis supprimées")
    func tracePurge() throws {
        let queue = TemporaryQueue()
        let old = CardTrace(cardID: UUID(), captureID: UUID(), submissionID: nil, status: .rejected, title: "Ancienne",
                            contactID: nil, date: Date().addingTimeInterval(-8 * 24 * 3600))
        let recent = CardTrace(cardID: UUID(), captureID: UUID(), submissionID: nil, status: .saved, title: "Récente", contactID: "X")
        for trace in [old, recent] {
            try QueueFiles.write(trace, to: queue.paths.done.appendingPathComponent("\(trace.cardID.uuidString).json"))
        }
        QueueFiles.purgeTraces(in: queue.paths.done)
        #expect(QueueFiles.readAll(CardTrace.self, in: queue.paths.done).map(\.value.title) == ["Récente"])
    }

    @Test("Réponses jamais lues par l'agent : supprimées après un jour")
    func resultPurge() throws {
        let queue = TemporaryQueue()
        let old = QueueResult(requestID: UUID(), completedAt: Date().addingTimeInterval(-2 * 24 * 3600), outcomes: [])
        let recent = QueueResult(requestID: UUID(), outcomes: [])
        for result in [old, recent] {
            try QueueFiles.write(result, to: queue.paths.results.appendingPathComponent("\(result.requestID.uuidString).json"))
        }
        QueueFiles.purgeResults(in: queue.paths.results)
        #expect(QueueFiles.readAll(QueueResult.self, in: queue.paths.results).map(\.value.requestID) == [recent.requestID])
    }

    @Test("Texte en file sans fiche : accepté ; fiche prête sans personne : refusée")
    func queuedWithoutCards() throws {
        let queue = TemporaryQueue()
        let queued = Self.capture(status: .queued)
        try queue.paths.store.save(queued)
        #expect(try queue.paths.store.load(id: queued.id).cards.isEmpty)
        var broken = Self.capture()
        broken.cards = []
        try queue.paths.store.save(broken)
        #expect(throws: PendingStore.StoreError.noCards) { try queue.paths.store.load(id: broken.id) }
    }

    @Test("Titre d'une fiche : nom, sinon entreprise, sinon e-mail")
    func snapshotTitle() {
        #expect(DraftSnapshot(text: ["givenName": "Élise", "familyName": "Fontaine"]).title == "Élise Fontaine")
        #expect(DraftSnapshot(text: ["organizationName": "Fontaine & Associés"]).title == "Fontaine & Associés")
        #expect(DraftSnapshot(emails: [.init(id: UUID(), label: "", value: "contact@exemple.example", original: nil, region: nil, labelIsGuess: false)]).title == "contact@exemple.example")
        #expect(DraftSnapshot().title == nil)
        // Pour les traces : jamais une coordonnée.
        #expect(DraftSnapshot(emails: [.init(id: UUID(), label: "", value: "contact@exemple.example", original: nil, region: nil, labelIsGuess: false)]).nameOrCompany == nil)
    }
}

// Côté Recto : fiches retirées une à une d'une capture, et traces pour l'agent.
@MainActor
@Suite("Serveur MCP : file côté Recto")
struct MCPPendingTests {
    @Test("Une fiche retirée : trace écrite ; la capture disparaît avec sa dernière fiche")
    func removeCard() throws {
        let queue = MCPQueueTests.TemporaryQueue()
        let pending = PendingCards(store: queue.paths.store)
        var capture = MCPQueueTests.capture()
        var second = capture.cards[0]
        second.id = UUID()
        capture.cards.append(second)
        #expect(pending.storeCapture(capture))
        #expect(pending.summaries.first?.cardIDs == capture.cards.map(\.id))
        #expect(pending.summaries.first?.isFromMCP == true)

        pending.removeCard(capture.cards[0].id, from: capture.id, status: .saved, contactID: "CONTACT")
        #expect(pending.capture(for: capture.id)?.cards.map(\.id) == [second.id])
        pending.removeCard(second.id, from: capture.id, status: .rejected)
        #expect(!pending.contains(capture.id))
        #expect(pending.capture(for: capture.id) == nil)

        let traces = QueueFiles.readAll(CardTrace.self, in: queue.paths.done).map(\.value)
        #expect(Set(traces.map(\.status)) == [.saved, .rejected])
        #expect(traces.first { $0.status == .saved }?.contactID == "CONTACT")
        #expect(traces.allSatisfy { $0.submissionID == capture.submissionID && $0.title == "Élise Fontaine" })
    }

    @Test("Capture d'un assistant enregistrée ou rejetée en entier : une trace par fiche ; capture manuelle : aucune")
    func removeWithTraces() throws {
        let queue = MCPQueueTests.TemporaryQueue()
        let pending = PendingCards(store: queue.paths.store)
        let saved = MCPQueueTests.capture()
        let rejected = MCPQueueTests.capture(text: "Bastien Morel")
        let manual = MCPQueueTests.capture(text: "Léa Dupuis", origin: "clipboard")
        for capture in [saved, rejected, manual] { pending.storeCapture(capture) }

        let session = CaptureSession.restoring(saved).session
        session.cards[0].savedIdentifier = "CONTACT"
        pending.remove(saved.id, saved: session)
        pending.remove(rejected.id)
        pending.remove(manual.id)

        let traces = QueueFiles.readAll(CardTrace.self, in: queue.paths.done).map(\.value)
        #expect(traces.count == 2)
        #expect(traces.allSatisfy { !$0.title.contains("@") })
        #expect(traces.first { $0.captureID == saved.id }?.status == .saved)
        #expect(traces.first { $0.captureID == saved.id }?.contactID == "CONTACT")
        #expect(traces.first { $0.captureID == rejected.id }?.status == .rejected)
        #expect(pending.summaries.isEmpty)
    }

    @Test("Résumé d'un texte en file : première ligne du texte, état « en file »")
    func queuedSummary() {
        let summary = PendingCards.Summary(capture: MCPQueueTests.capture(status: .queued, text: "Théo Marchand\nMarchand Transports"))
        #expect(summary.state == .queued)
        #expect(summary.title == "Théo Marchand")
        #expect(summary.cardIDs.isEmpty)
    }

    @Test("Origine MCP et demande conservées à la relecture")
    func mcpOriginRoundTrip() throws {
        let capture = MCPQueueTests.capture(duplicate: true)
        let session = CaptureSession.restoring(capture).session
        #expect(session.isFromMCP)
        #expect(session.submissionID == capture.submissionID)
        #expect(session.origin.sourceName == "Mail — Lancement")
        let rewritten = PendingCapture(session: session, queuedAt: capture.queuedAt)
        #expect(rewritten.submissionID == capture.submissionID)
        #expect(rewritten.origin == capture.origin)
    }
}
