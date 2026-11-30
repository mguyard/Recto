import AppKit
import Foundation

/// Numéro de version « 1.2.0 » (préfixe « v » accepté), comparé composant par composant.
/// Logique pure, testée.
struct AppVersion: Comparable, CustomStringConvertible {
    let parts: [Int]

    init?(_ text: String) {
        var value = text.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("v") || value.hasPrefix("V") { value.removeFirst() }
        let parts = value.split(separator: ".").map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    /// 1.1 et 1.1.0 sont la même version.
    static func == (a: AppVersion, b: AppVersion) -> Bool { a.compare(b) == 0 }
    static func < (a: AppVersion, b: AppVersion) -> Bool { a.compare(b) < 0 }

    private func compare(_ other: AppVersion) -> Int {
        for index in 0..<max(parts.count, other.parts.count) {
            let a = index < parts.count ? parts[index] : 0
            let b = index < other.parts.count ? other.parts[index] : 0
            if a != b { return a < b ? -1 : 1 }
        }
        return 0
    }
}

/// Recherche des nouvelles versions sur GitHub (liste publique des Releases).
///
/// Deuxième et dernier accès réseau de Recto avec LogoFetcher, demandé explicitement :
/// une seule requête, session éphémère, rien d'autre que l'adresse IP n'est transmis.
/// Au lancement puis au plus une fois par jour, à l'ouverture du panneau ou des réglages :
/// aucun minuteur. Désactivable dans Réglages › À propos.
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    struct Release: Codable, Equatable {
        let version: String
        let url: URL
        let published: Date?
    }

    static let releasesPage = URL(string: "https://github.com/mguyard/Recto/releases")!
    static let latestDownload = URL(string: "https://github.com/mguyard/Recto/releases/latest/download/Recto.dmg")!
    private static let latestAPI = URL(string: "https://api.github.com/repos/mguyard/Recto/releases/latest")!
    private static let interval: TimeInterval = 24 * 3600

    private enum Key {
        static let latest = "updateLatestRelease"
        static let lastCheck = "updateLastCheck"
    }

    private(set) var latest: Release?
    private(set) var lastCheck: Date?
    private(set) var isChecking = false
    /// Dernière vérification en échec (pas de réseau…).
    private(set) var failed = false

    private let defaults = UserDefaults.standard

    private init() {
        if let data = defaults.data(forKey: Key.latest) {
            latest = try? JSONDecoder().decode(Release.self, from: data)
        }
        lastCheck = defaults.object(forKey: Key.lastCheck) as? Date
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Version plus récente que celle installée, ou `nil`.
    var available: Release? {
        guard let latest, let remote = AppVersion(latest.version), let local = AppVersion(Self.currentVersion),
              remote > local else { return nil }
        return latest
    }

    /// Commande de mise à jour pour une installation Homebrew. `brew upgrade` seul ne voit pas
    /// la nouvelle version : Homebrew lit sa copie locale du dépôt de formules, rafraîchie par
    /// `brew update` (de lui-même au plus une fois par jour).
    static let homebrewUpgradeCommand = "brew update && brew upgrade recto"

    /// Installée par Homebrew : la mise à jour passe par `homebrewUpgradeCommand`.
    static var installedWithHomebrew: Bool {
        ["/opt/homebrew/Caskroom/recto", "/usr/local/Caskroom/recto"].contains {
            FileManager.default.fileExists(atPath: $0)
        }
    }

    /// Vérification automatique, si elle est activée et que la dernière date de plus d'un jour.
    func checkIfDue() {
        guard AppSettings.shared.autoCheckUpdates, !isChecking else { return }
        if let lastCheck, Date().timeIntervalSince(lastCheck) < Self.interval { return }
        Task { await check() }
    }

    func check() async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            let release = try await Self.fetchLatest()
            latest = release
            if let data = try? JSONEncoder().encode(release) { defaults.set(data, forKey: Key.latest) }
            failed = false
        } catch {
            failed = true
        }
        lastCheck = Date()
        defaults.set(lastCheck, forKey: Key.lastCheck)
    }

    func openDownload() {
        NSWorkspace.shared.open(Self.latestDownload)
    }

    private static func fetchLatest() async throws -> Release {
        var request = URLRequest(url: latestAPI, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // Nom générique : aucune donnée sur l'utilisateur.
        request.setValue("Recto", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try parse(data)
    }

    /// Réponse de l'API GitHub « dernière Release » (logique pure, testée).
    nonisolated static func parse(_ data: Data) throws -> Release {
        struct Payload: Decodable {
            let tag_name: String
            let html_url: URL
            let published_at: Date?
            let draft: Bool?
            let prerelease: Bool?
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(Payload.self, from: data)
        guard payload.draft != true, payload.prerelease != true, let version = AppVersion(payload.tag_name) else {
            throw URLError(.cannotParseResponse)
        }
        return Release(version: version.description, url: payload.html_url, published: payload.published_at)
    }
}
