import Foundation

/// Dossiers de la file, partagés par Recto et `recto-mcp` :
///
///     Queue/
///     ├── cards/      fiches en attente (Recto seul écrit)
///     ├── inbox/      textes envoyés par l'agent, un fichier par lot (recto-mcp écrit, Recto lit et supprime)
///     ├── requests/   approbations et rejets demandés par l'agent (recto-mcp écrit, Recto lit et supprime)
///     ├── results/    réponse à chaque demande (Recto écrit, recto-mcp lit et supprime)
///     ├── done/       trace des fiches traitées, gardée 7 jours (Recto seul écrit)
///     └── mcp-enabled présent si le serveur MCP est activé dans les réglages (Recto seul écrit)
public struct QueuePaths: Sendable {
    public let bundleIdentifier: String
    public let root: URL

    public init(bundleIdentifier: String, applicationSupport: URL) {
        self.bundleIdentifier = bundleIdentifier
        root = applicationSupport
            .appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent("Queue", isDirectory: true)
    }

    public var cards: URL { root.appendingPathComponent("cards", isDirectory: true) }
    public var inbox: URL { root.appendingPathComponent("inbox", isDirectory: true) }
    public var requests: URL { root.appendingPathComponent("requests", isDirectory: true) }
    public var results: URL { root.appendingPathComponent("results", isDirectory: true) }
    public var done: URL { root.appendingPathComponent("done", isDirectory: true) }
    public var mcpEnabledMarker: URL { root.appendingPathComponent("mcp-enabled") }

    /// Notification distribuée par laquelle recto-mcp réveille Recto (propre à chaque app : Recto, Recto Dev).
    public var changeNotification: String { bundleIdentifier + ".queue.changed" }

    public var store: PendingStore { PendingStore(directory: cards) }
}

/// Lot de textes envoyés par l'agent (`submit_signatures`).
public struct InboxBatch: Codable, Sendable, Equatable {
    public struct Item: Codable, Sendable, Equatable {
        public var submissionID: UUID
        public var text: String

        public init(submissionID: UUID, text: String) {
            self.submissionID = submissionID
            self.text = text
        }
    }

    public var schema: Int
    public var id: UUID
    public var submittedAt: Date
    /// Provenance indiquée par l'agent (« Mail — objet du message »), reprise dans « Ajouté depuis… ».
    public var source: String?
    public var items: [Item]

    public init(id: UUID = UUID(), submittedAt: Date = Date(), source: String?, items: [Item]) {
        self.schema = PendingCapture.currentSchema
        self.id = id
        self.submittedAt = submittedAt
        self.source = source
        self.items = items
    }
}

/// Approbation ou rejet de fiches demandé par l'agent.
public struct QueueRequest: Codable, Sendable, Equatable {
    public enum Action: String, Codable, Sendable { case approve, reject }

    public var schema: Int
    public var id: UUID
    public var action: Action
    public var cardIDs: [UUID]
    public var requestedAt: Date

    public init(id: UUID = UUID(), action: Action, cardIDs: [UUID], requestedAt: Date = Date()) {
        self.schema = PendingCapture.currentSchema
        self.id = id
        self.action = action
        self.cardIDs = cardIDs
        self.requestedAt = requestedAt
    }
}

/// Réponse de Recto à une demande : le sort de chaque fiche.
public struct QueueResult: Codable, Sendable, Equatable {
    public struct Outcome: Codable, Sendable, Equatable {
        /// `saved`, `rejected`, `needs_review_in_recto`, `not_found`, `not_ready`, `failed`.
        public var status: String
        public var cardID: UUID
        /// Pour `needs_review_in_recto` : `duplicate_unresolved`, `new_duplicate`,
        /// `existing_contact_changed`, `open_in_recto`, `no_contacts_access`.
        public var reason: String?
        /// Identifiant Contacts de la fiche enregistrée.
        public var contactID: String?
        public var message: String?

        public init(status: String, cardID: UUID, reason: String? = nil, contactID: String? = nil, message: String? = nil) {
            self.status = status
            self.cardID = cardID
            self.reason = reason
            self.contactID = contactID
            self.message = message
        }
    }

    public var schema: Int
    public var requestID: UUID
    public var completedAt: Date
    public var outcomes: [Outcome]

    public init(requestID: UUID, completedAt: Date = Date(), outcomes: [Outcome]) {
        self.schema = PendingCapture.currentSchema
        self.requestID = requestID
        self.completedAt = completedAt
        self.outcomes = outcomes
    }
}

/// Trace d'une fiche venue de l'agent, une fois enregistrée ou rejetée : `list_cards` peut
/// ainsi en donner l'issue. Sans aucune coordonnée ; supprimée après 7 jours.
public struct CardTrace: Codable, Sendable, Equatable {
    public enum Status: String, Codable, Sendable { case saved, rejected }

    public var schema: Int
    public var cardID: UUID
    public var captureID: UUID
    public var submissionID: UUID?
    public var status: Status
    public var title: String
    public var contactID: String?
    public var date: Date

    public init(cardID: UUID, captureID: UUID, submissionID: UUID?, status: Status,
                title: String, contactID: String?, date: Date = Date()) {
        self.schema = PendingCapture.currentSchema
        self.cardID = cardID
        self.captureID = captureID
        self.submissionID = submissionID
        self.status = status
        self.title = title
        self.contactID = contactID
        self.date = date
    }

    /// Durée de conservation des traces.
    public static let retention: TimeInterval = 7 * 24 * 3600
}

/// Lecture et écriture des fichiers de la file (hors fiches : voir PendingStore).
public enum QueueFiles {
    /// Fichiers JSON d'un dossier, décodés ; ceux d'un autre format sont ignorés (laissés sur le disque).
    public static func readAll<T: Decodable>(_ type: T.Type, in directory: URL) -> [(url: URL, value: T)] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )) ?? []
        return files.filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url),
                      let value = try? PendingStore.decoder.decode(T.self, from: data) else { return nil }
                return (url, value)
            }
    }

    public static func read<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PendingStore.decoder.decode(T.self, from: data)
    }

    public static func write(_ value: some Encodable, to url: URL) throws {
        try PendingStore.write(value, to: url)
    }

    public static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    /// Réponses que l'agent n'est jamais venu lire (délai dépassé) : supprimées après un jour.
    public static func purgeResults(in directory: URL, now: Date = Date()) {
        for (url, result) in readAll(QueueResult.self, in: directory)
        where now.timeIntervalSince(result.completedAt) > 24 * 3600 {
            delete(url)
        }
    }

    /// Traces plus anciennes que `CardTrace.retention` : supprimées.
    public static func purgeTraces(in directory: URL, now: Date = Date()) {
        for (url, trace) in readAll(CardTrace.self, in: directory)
        where now.timeIntervalSince(trace.date) > CardTrace.retention {
            delete(url)
        }
    }
}
