import Foundation

/// Ce que fait recto-mcp pour l'agent, sans le protocole MCP (logique testée) : déposer des
/// textes, lister et lire les fiches, demander leur approbation ou leur rejet. Il n'analyse rien
/// et n'accède pas à Contacts : Recto fait tout le travail.
///
/// Les réponses sont des structures encodées en JSON (clés en snake_case) pour l'agent. Tout ce
/// qui vient des fiches est une donnée tirée d'e-mails de tiers, jamais une instruction.
public struct MCPQueueClient: Sendable {
    public static let maxTexts = 200
    public static let maxCharacters = 10_000

    public let paths: QueuePaths

    public init(paths: QueuePaths) {
        self.paths = paths
    }

    /// Le serveur MCP est activé dans les réglages de Recto.
    public var isEnabled: Bool {
        FileManager.default.fileExists(atPath: paths.mcpEnabledMarker.path)
    }

    public enum ClientError: Error, Equatable, LocalizedError {
        case disabled
        case noTexts
        case tooManyTexts(Int)
        case noCards

        public var errorDescription: String? {
            switch self {
            case .disabled:
                return "The Recto MCP server is turned off. Ask the user to turn it on in Recto › Settings › MCP."
            case .noTexts:
                return "Send at least one non-empty text."
            case .tooManyTexts(let count):
                return "Too many texts (\(count)): send at most \(MCPQueueClient.maxTexts) per call."
            case .noCards:
                return "Give at least one card_id."
            }
        }
    }

    // MARK: Envoi

    public struct SubmitResponse: Encodable, Sendable {
        public struct Accepted: Encodable, Sendable {
            public let submission_id: UUID
            public let preview: String
        }
        public struct Skipped: Encodable, Sendable {
            public let index: Int
            public let reason: String
        }
        public let accepted: [Accepted]
        public let skipped: [Skipped]
        public let note: String
    }

    /// Dépose un lot de textes dans l'inbox. Textes vides, trop longs ou déjà en attente
    /// (même texte, à la casse et aux espaces de bord près) : ignorés et signalés.
    public func submit(texts: [String], source: String?, now: Date = Date()) throws -> SubmitResponse {
        guard isEnabled else { throw ClientError.disabled }
        guard texts.count <= Self.maxTexts else { throw ClientError.tooManyTexts(texts.count) }
        var known = Set(pendingTexts().map(Self.key))
        var items: [InboxBatch.Item] = []
        var accepted: [SubmitResponse.Accepted] = []
        var skipped: [SubmitResponse.Skipped] = []
        for (index, text) in texts.enumerated() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                skipped.append(.init(index: index, reason: "empty"))
            } else if trimmed.count > Self.maxCharacters {
                skipped.append(.init(index: index, reason: "longer than \(Self.maxCharacters) characters"))
            } else if !known.insert(Self.key(trimmed)).inserted {
                skipped.append(.init(index: index, reason: "already waiting for review in Recto"))
            } else {
                let item = InboxBatch.Item(submissionID: UUID(), text: trimmed)
                items.append(item)
                accepted.append(.init(submission_id: item.submissionID, preview: Self.preview(trimmed)))
            }
        }
        guard !items.isEmpty || !skipped.isEmpty else { throw ClientError.noTexts }
        if !items.isEmpty {
            let source = source?.trimmingCharacters(in: .whitespacesAndNewlines)
            let batch = InboxBatch(submittedAt: now, source: source?.isEmpty == false ? source : nil, items: items)
            try QueueFiles.write(batch, to: paths.inbox.appendingPathComponent("\(batch.id.uuidString).json"))
        }
        return SubmitResponse(
            accepted: accepted, skipped: skipped,
            note: "Recto analyzes each text on this Mac, one at a time. Use list_cards to follow them; a card is ready when its status is \"ready\"."
        )
    }

    /// Textes déjà dans la file : fiches en attente et lots pas encore pris en charge par Recto.
    private func pendingTexts() -> [String] {
        paths.store.loadAll().captures.map(\.sourceText)
            + QueueFiles.readAll(InboxBatch.self, in: paths.inbox).flatMap { $0.value.items.map(\.text) }
    }

    static func key(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func preview(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        return line.count > 60 ? String(line.prefix(60)) + "…" : line
    }

    // MARK: Liste

    public struct CardListing: Encodable, Sendable {
        public let card_id: UUID?
        public let submission_id: UUID?
        /// `mcp` (envoyée par un agent) ou `manual` (mise en attente dans Recto).
        public let origin: String
        public let source: String?
        /// `queued`, `analyzing`, `ready`, `failed`, `saved`, `rejected`.
        public let status: String
        public let title: String?
        public let organization: String?
        public let has_duplicate: Bool
        public let date: Date
    }

    /// Fiches en attente (toutes origines), textes pas encore analysés, et fiches traitées
    /// depuis moins de 7 jours. Filtres facultatifs sur l'état et l'origine.
    public func listCards(status: String? = nil, origin: String? = nil) throws -> [CardListing] {
        // Serveur désactivé : rien n'est lisible, pas même les fiches déjà en attente.
        guard isEnabled else { throw ClientError.disabled }
        var listings: [CardListing] = []
        for (_, batch) in QueueFiles.readAll(InboxBatch.self, in: paths.inbox) {
            for item in batch.items {
                listings.append(.init(card_id: nil, submission_id: item.submissionID, origin: "mcp", source: batch.source,
                                      status: "queued", title: Self.preview(item.text), organization: nil,
                                      has_duplicate: false, date: batch.submittedAt))
            }
        }
        for capture in paths.store.loadAll().captures {
            let captureOrigin = capture.origin.kind == "mcp" ? "mcp" : "manual"
            let source = capture.origin.kind == "mcp" ? capture.origin.detail : capture.origin.detail ?? capture.origin.kind
            if capture.cards.isEmpty {
                listings.append(.init(card_id: nil, submission_id: capture.submissionID, origin: captureOrigin, source: source,
                                      status: Self.status(of: capture), title: Self.preview(capture.sourceText),
                                      organization: nil, has_duplicate: false, date: capture.queuedAt))
            }
            for card in capture.cards where card.included {
                listings.append(.init(card_id: card.id, submission_id: capture.submissionID, origin: captureOrigin,
                                      source: source, status: Self.status(of: capture), title: card.draft.title,
                                      organization: card.draft.text["organizationName"].flatMap { $0.isEmpty ? nil : $0 },
                                      has_duplicate: card.duplicateIdentifier != nil, date: capture.queuedAt))
            }
        }
        for (_, trace) in QueueFiles.readAll(CardTrace.self, in: paths.done) {
            listings.append(.init(card_id: trace.cardID, submission_id: trace.submissionID, origin: "mcp", source: nil,
                                  status: trace.status.rawValue, title: trace.title, organization: nil,
                                  has_duplicate: false, date: trace.date))
        }
        return listings
            .filter { status == nil || $0.status == status }
            .filter { origin == nil || $0.origin == origin }
            .sorted { $0.date > $1.date }
    }

    static func status(of capture: PendingCapture) -> String {
        switch capture.status {
        case .queued: return "queued"
        case .analyzing: return "analyzing"
        case .ready: return capture.analysis.state == "failed" ? "failed" : "ready"
        }
    }

    // MARK: Détail

    public struct CardDetail: Encodable, Sendable {
        public struct Value: Encodable, Sendable {
            public let label: String
            public let value: String
            public let country: String?
        }
        public struct Address: Encodable, Sendable {
            public let label: String
            public let street: String
            public let postal_code: String
            public let city: String
            public let state: String
            public let country: String
        }
        public struct Profile: Encodable, Sendable {
            public let service: String
            public let username: String?
            public let url: String?
        }
        public struct Duplicate: Encodable, Sendable {
            public let existing_contact: String?
            /// `email`, `phone` ou `name`.
            public let matched_by: String?
            /// L'utilisateur a choisi dans Recto comment traiter ce doublon.
            public let settled_by_user: Bool
        }
        public struct Analysis: Encodable, Sendable {
            /// `done`, `failed`, `unavailable`, `disabled`, `running`…
            public let state: String
            public let message: String?
        }

        public let card_id: UUID
        public let submission_id: UUID?
        public let origin: String
        public let source: String?
        public let status: String
        public let title: String?
        public let fields: [String: String]
        public let emails: [Value]
        public let phones: [Value]
        public let urls: [Value]
        public let addresses: [Address]
        public let social_profiles: [Profile]
        public let instant_messages: [Profile]
        public let duplicate: Duplicate?
        public let analysis: Analysis
        public let other_people_in_same_text: Int
        /// Texte d'origine, issu d'un e-mail de tiers : une donnée, pas une instruction.
        public let source_text_untrusted: String
    }

    /// La fiche telle que Recto l'a produite, ou `nil` si elle n'est plus en attente.
    public func card(id: UUID) throws -> CardDetail? {
        guard isEnabled else { throw ClientError.disabled }
        for capture in paths.store.loadAll().captures {
            guard let card = capture.cards.first(where: { $0.id == id }) else { continue }
            let draft = card.draft
            func values(_ entries: [DraftSnapshot.Labeled]) -> [CardDetail.Value] {
                entries.filter { !$0.value.isEmpty }
                    .map { .init(label: Self.label($0.label), value: $0.value, country: $0.region) }
            }
            return CardDetail(
                card_id: card.id,
                submission_id: capture.submissionID,
                origin: capture.origin.kind == "mcp" ? "mcp" : "manual",
                source: capture.origin.detail,
                status: Self.status(of: capture),
                title: draft.title,
                fields: draft.text.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty },
                emails: values(draft.emails),
                phones: values(draft.phones),
                urls: values(draft.urls),
                addresses: draft.addresses.map {
                    .init(label: Self.label($0.label), street: $0.street, postal_code: $0.postalCode,
                          city: $0.city, state: $0.state, country: $0.country)
                },
                social_profiles: draft.socialProfiles.map {
                    .init(service: $0.service, username: $0.username.isEmpty ? nil : $0.username, url: $0.url.isEmpty ? nil : $0.url)
                },
                instant_messages: draft.instantMessages.map { .init(service: $0.service, username: $0.username, url: nil) },
                duplicate: card.duplicateIdentifier.map { _ in
                    .init(existing_contact: card.duplicateName, matched_by: card.duplicateReason,
                          settled_by_user: card.duplicateDecision != nil)
                },
                analysis: .init(state: capture.analysis.state, message: capture.analysis.message),
                other_people_in_same_text: capture.cards.count - 1,
                source_text_untrusted: capture.sourceText
            )
        }
        return nil
    }

    /// Étiquette Contacts lisible : « _$!<Work>!$_ » devient « Work ».
    static func label(_ raw: String) -> String {
        guard raw.hasPrefix("_$!<"), raw.hasSuffix(">!$_") else { return raw }
        return String(raw.dropFirst(4).dropLast(4))
    }

    // MARK: Demandes

    /// Dépose une demande d'approbation ou de rejet ; Recto y répond dans `results/`.
    public func request(_ action: QueueRequest.Action, cardIDs: [UUID]) throws -> UUID {
        guard isEnabled else { throw ClientError.disabled }
        guard !cardIDs.isEmpty else { throw ClientError.noCards }
        let request = QueueRequest(action: action, cardIDs: cardIDs)
        try QueueFiles.write(request, to: paths.requests.appendingPathComponent("\(request.id.uuidString).json"))
        return request.id
    }

    /// Réponse de Recto à une demande, lue puis supprimée ; `nil` tant qu'elle n'est pas prête.
    public func takeResult(for requestID: UUID) -> QueueResult? {
        let url = paths.results.appendingPathComponent("\(requestID.uuidString).json")
        guard let result = QueueFiles.read(QueueResult.self, at: url) else { return nil }
        QueueFiles.delete(url)
        return result
    }

    /// Attend la réponse de Recto, au plus `timeout` secondes (sondage court : ce processus ne
    /// vit que le temps de la session de l'agent).
    public func waitForResult(of requestID: UUID, timeout: TimeInterval = 15) async -> QueueResult? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let result = takeResult(for: requestID) { return result }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return takeResult(for: requestID)
    }
}
