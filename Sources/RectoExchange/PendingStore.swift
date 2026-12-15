import Foundation

/// Dossier des captures en attente : un fichier JSON par capture (`<id>.json`).
///
/// Dossiers en `0700`, fichiers en `0600` : ils contiennent des données de contact.
/// Chaque écriture est atomique (fichier temporaire, puis renommage) : un lecteur ne voit
/// jamais un fichier à moitié écrit, et un arrêt brutal laisse l'ancienne version intacte.
public struct PendingStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `<Application Support>/<identifiant de l'app>/Queue/cards` : Recto et Recto Dev
    /// ont chacun leur dossier.
    public static func directory(bundleIdentifier: String, applicationSupport: URL) -> URL {
        applicationSupport
            .appendingPathComponent(bundleIdentifier, isDirectory: true)
            .appendingPathComponent("Queue", isDirectory: true)
            .appendingPathComponent("cards", isDirectory: true)
    }

    public enum StoreError: Error, Equatable {
        /// Fichier d'une version plus récente du format.
        case unknownSchema(Int)
        /// Capture sans aucune fiche : rien à relire ni à enregistrer.
        case noCards
        case writeFailed(String)
    }

    /// Résultat de la lecture du dossier : les fichiers illisibles ou d'une version inconnue
    /// sont listés à part et laissés sur le disque (une version plus récente de Recto les lira).
    public struct Contents: Sendable {
        public var captures: [PendingCapture]
        public var skipped: [URL]
    }

    public func url(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }

    // MARK: Écriture

    public func save(_ capture: PendingCapture) throws {
        try Self.write(capture, to: url(for: capture.id))
    }

    /// Écriture atomique d'un fichier JSON en `0600`, dans un dossier en `0700` créé au besoin.
    /// Sert à tous les fichiers de la file (fiches, demandes, résultats, traces).
    public static func write(_ value: some Encodable, to destination: URL) throws {
        let directory = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        // Dossier déjà créé avec d'autres droits : on les resserre.
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let data = try encoder.encode(value)
        let temporary = directory.appendingPathComponent(".\(UUID().uuidString).tmp")
        guard FileManager.default.createFile(
            atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]
        ) else {
            throw StoreError.writeFailed(temporary.path)
        }
        guard rename(temporary.path, destination.path) == 0 else {
            try? FileManager.default.removeItem(at: temporary)
            throw StoreError.writeFailed(destination.path)
        }
    }

    /// Supprime la capture ; sans erreur si elle n'existe plus.
    public func delete(id: UUID) {
        try? FileManager.default.removeItem(at: url(for: id))
    }

    // MARK: Lecture

    public func load(id: UUID) throws -> PendingCapture {
        try Self.decode(Data(contentsOf: url(for: id)))
    }

    public func loadAll() -> Contents {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )) ?? []
        var contents = Contents(captures: [], skipped: [])
        for file in files where file.pathExtension == "json" {
            if let data = try? Data(contentsOf: file), let capture = try? Self.decode(data) {
                contents.captures.append(capture)
            } else {
                contents.skipped.append(file)
            }
        }
        return contents
    }

    /// Lit d'abord la version du format : un fichier plus récent n'est pas interprété.
    public static func decode(_ data: Data) throws -> PendingCapture {
        struct Header: Decodable { let schema: Int }
        let header = try decoder.decode(Header.self, from: data)
        guard header.schema <= PendingCapture.currentSchema else {
            throw StoreError.unknownSchema(header.schema)
        }
        let capture = try decoder.decode(PendingCapture.self, from: data)
        // Seul un texte pas encore analysé peut être sans fiche.
        guard !capture.cards.isEmpty || capture.status == .queued else { throw StoreError.noCards }
        return capture
    }

    // MARK: Format JSON

    /// Dates au format ISO 8601, avec les millisecondes : lisibles par d'autres programmes.
    private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(dateStyle))
        }
        return encoder
    }

    public static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = try? dateStyle.parse(text) { return date }
            return try Date.ISO8601FormatStyle().parse(text)
        }
        return decoder
    }
}
