import Foundation
import Testing
import RectoExchange

// Dossier des fiches en attente : écriture atomique, droits, versions du format (données fictives).
@Suite("Fichiers des fiches en attente")
struct PendingStoreTests {
    /// Dossier temporaire propre à chaque test, supprimé à la fin.
    final class TemporaryStore {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("recto-tests-\(UUID().uuidString)")
        var store: PendingStore { PendingStore(directory: root.appendingPathComponent("cards")) }
        deinit { try? FileManager.default.removeItem(at: root) }
    }

    /// Date exacte en binaire (demi-seconde) : elle traverse le JSON sans arrondi.
    static let date = Date(timeIntervalSince1970: 1_765_000_000.5)

    static func sample(id: UUID = UUID()) -> PendingCapture {
        let phone = DraftSnapshot.Labeled(
            id: UUID(), label: "_$!<Mobile>!$_", value: "+33 6 00 00 00 00",
            original: "06 00 00 00 00", region: "FR", labelIsGuess: false
        )
        let draft = DraftSnapshot(
            text: ["givenName": "Claire", "familyName": "Exemple", "organizationName": "Exemple SA"],
            birthday: date,
            phones: [phone],
            emails: [.init(id: UUID(), label: "_$!<Work>!$_", value: "claire@exemple.example", original: nil, region: nil, labelIsGuess: false)],
            addresses: [.init(id: UUID(), label: "_$!<Work>!$_", street: "1 rue de l'Exemple", postalCode: "75000",
                              city: "Paris", state: "", country: "France", isoCountryCode: "FR")],
            socialProfiles: [.init(id: UUID(), service: "LinkedIn", username: "", url: "https://www.linkedin.com/in/exemple")],
            instantMessages: [.init(id: UUID(), service: "Skype", username: "claire.exemple")],
            dates: [.init(id: UUID(), label: "_$!<Anniversary>!$_", date: date)],
            addedFields: ["nickname"]
        )
        let card = PendingCapture.Card(
            id: UUID(), draft: draft, edited: ["jobTitle"], included: true,
            saveMode: "update", suggestedSaveMode: "create", excludedFields: ["departmentName"],
            excludedEntries: [phone.id], mergeChoices: [.init(entryID: phone.id, replacing: "ABC:123")],
            duplicateIdentifier: "ABC", duplicateDecision: .init(contactID: "ABC", fingerprint: "f00"),
            accountID: "account", groupID: nil, useLogo: true, replacePhoto: false
        )
        return PendingCapture(
            id: id, origin: .init(kind: "selection", detail: "Mail"), sourceText: "Claire Exemple\nExemple SA",
            startedAt: date, queuedAt: date, status: .ready,
            analysis: .init(state: "done", duration: 1.5), selectedCardID: card.id, cards: [card]
        )
    }

    @Test("Écrite puis relue sans perte")
    func roundTrip() throws {
        let temp = TemporaryStore()
        let capture = Self.sample()
        try temp.store.save(capture)
        #expect(try temp.store.load(id: capture.id) == capture)
    }

    @Test("Fichier en 0600, dossier en 0700, pas de fichier temporaire laissé")
    func permissions() throws {
        let temp = TemporaryStore()
        let capture = Self.sample()
        try temp.store.save(capture)
        let fm = FileManager.default
        let file = try fm.attributesOfItem(atPath: temp.store.url(for: capture.id).path)
        let directory = try fm.attributesOfItem(atPath: temp.store.directory.path)
        #expect((file[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect((directory[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        let names = try fm.contentsOfDirectory(atPath: temp.store.directory.path)
        #expect(names == ["\(capture.id.uuidString).json"])
    }

    @Test("Réécrite : la nouvelle version remplace l'ancienne")
    func overwrite() throws {
        let temp = TemporaryStore()
        var capture = Self.sample()
        try temp.store.save(capture)
        capture.status = .analyzing
        capture.cards[0].included = false
        try temp.store.save(capture)
        #expect(try temp.store.load(id: capture.id) == capture)
        #expect(temp.store.loadAll().captures.count == 1)
    }

    @Test("Supprimée, et sans erreur si elle n'existe plus")
    func delete() throws {
        let temp = TemporaryStore()
        let capture = Self.sample()
        try temp.store.save(capture)
        temp.store.delete(id: capture.id)
        temp.store.delete(id: capture.id)
        #expect(temp.store.loadAll().captures.isEmpty)
        #expect(throws: (any Error).self) { try temp.store.load(id: capture.id) }
    }

    @Test("Version plus récente ou fichier abîmé : ignorés et laissés sur le disque")
    func unknownSchemaAndCorruptFiles() throws {
        let temp = TemporaryStore()
        let good = Self.sample()
        try temp.store.save(good)
        let future = UUID()
        let futureURL = temp.store.url(for: future)
        try Data(#"{"schema": 99, "id": "\#(future.uuidString)", "somethingNew": true}"#.utf8).write(to: futureURL)
        let corruptURL = temp.store.directory.appendingPathComponent("\(UUID().uuidString).json")
        try Data("{ pas du JSON".utf8).write(to: corruptURL)

        let contents = temp.store.loadAll()
        #expect(contents.captures == [good])
        #expect(Set(contents.skipped.map(\.lastPathComponent)) == [futureURL.lastPathComponent, corruptURL.lastPathComponent])
        #expect(FileManager.default.fileExists(atPath: futureURL.path))
        #expect(FileManager.default.fileExists(atPath: corruptURL.path))
        #expect(throws: PendingStore.StoreError.unknownSchema(99)) { try temp.store.load(id: future) }
    }

    @Test("Capture sans aucune fiche : refusée, ignorée au lancement, laissée sur le disque")
    func noCards() throws {
        let temp = PendingStoreTests.TemporaryStore()
        var empty = Self.sample()
        empty.status = .analyzing
        empty.cards = []
        try temp.store.save(empty)
        #expect(throws: PendingStore.StoreError.noCards) { try temp.store.load(id: empty.id) }
        let contents = temp.store.loadAll()
        #expect(contents.captures.isEmpty)
        #expect(contents.skipped.count == 1)
        #expect(FileManager.default.fileExists(atPath: temp.store.url(for: empty.id).path))
    }

    @Test("Dossier absent : file vide, sans erreur")
    func missingDirectory() {
        let temp = TemporaryStore()
        #expect(temp.store.loadAll().captures.isEmpty)
    }

    @Test("Dossier propre à chaque app (Recto, Recto Dev)")
    func directoryPerBundle() {
        let support = URL(fileURLWithPath: "/Users/exemple/Library/Application Support")
        let release = PendingStore.directory(bundleIdentifier: "com.mguyard.recto", applicationSupport: support)
        let debug = PendingStore.directory(bundleIdentifier: "com.mguyard.recto.debug", applicationSupport: support)
        #expect(release.path == "/Users/exemple/Library/Application Support/com.mguyard.recto/Queue/cards")
        #expect(release != debug)
    }

    @Test("Fichier écrit avant le choix de la fiche liée : relu, choix par défaut")
    func fileWithoutUpdateAccount() throws {
        var capture = Self.sample()
        capture.cards[0].updateAccountID = "account-2"
        let data = try PendingStore.encoder.encode(capture)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var cards = try #require(object["cards"] as? [[String: Any]])
        #expect(cards[0]["updateAccountID"] as? String == "account-2")
        cards[0].removeValue(forKey: "updateAccountID")
        object["cards"] = cards
        let decoded = try PendingStore.decode(JSONSerialization.data(withJSONObject: object))
        #expect(decoded.cards[0].updateAccountID == nil)
        #expect(decoded.cards[0].accountID == "account")
    }

    @Test("Dates en ISO 8601, lues aussi sans millisecondes")
    func isoDates() throws {
        let data = try PendingStore.encoder.encode(Self.sample())
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains(#""queuedAt" : "2025-12-06T05:46:40.500Z""#))
        let withoutFraction = json.replacingOccurrences(of: "2025-12-06T05:46:40.500Z", with: "2025-12-06T05:46:40Z")
        let decoded = try PendingStore.decode(Data(withoutFraction.utf8))
        #expect(decoded.queuedAt == Date(timeIntervalSince1970: 1_765_000_000))
    }
}
