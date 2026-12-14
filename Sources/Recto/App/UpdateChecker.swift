import AppKit
import Foundation

/// Numéro de version « 1.2.0 » (préfixe « v » accepté), comparé composant par composant,
/// avec une préversion facultative à la manière de semver : « 1.4.0-beta.2 ».
/// Une préversion précède sa version : 1.4.0-beta.1 < 1.4.0-beta.2 < 1.4.0. Logique pure, testée.
struct AppVersion: Comparable, CustomStringConvertible {
    let parts: [Int]
    /// Identifiants de la préversion (« beta », « 2 ») ; vide pour une version stable.
    let prerelease: [String]

    init?(_ text: String) {
        var value = text.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("v") || value.hasPrefix("V") { value.removeFirst() }
        var prerelease: [String] = []
        if let dash = value.firstIndex(of: "-") {
            prerelease = value[value.index(after: dash)...].split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard !prerelease.isEmpty, prerelease.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber } }) else {
                return nil
            }
            value = String(value[..<dash])
        }
        let parts = value.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        self.parts = parts.compactMap { $0 }
        self.prerelease = prerelease
    }

    var isPrerelease: Bool { !prerelease.isEmpty }

    /// Forme du tag : « 1.4.0-beta.2 ».
    var description: String {
        let base = parts.map(String.init).joined(separator: ".")
        return prerelease.isEmpty ? base : base + "-" + prerelease.joined(separator: ".")
    }

    /// Forme affichée : « 1.4.0 », « 1.4.0 beta 2 » (traduit).
    var displayName: String {
        let base = parts.map(String.init).joined(separator: ".")
        if prerelease.count == 2, prerelease[0].lowercased() == "beta" {
            return L10n.f("%@ beta %@", base, prerelease[1])
        }
        return description
    }

    /// 1.1 et 1.1.0 sont la même version.
    static func == (a: AppVersion, b: AppVersion) -> Bool { a.compare(b) == 0 }
    static func < (a: AppVersion, b: AppVersion) -> Bool { a.compare(b) < 0 }

    private func compare(_ other: AppVersion) -> Int {
        for index in 0..<max(parts.count, other.parts.count) {
            let a = index < parts.count ? parts[index] : 0
            let b = index < other.parts.count ? other.parts[index] : 0
            if a != b { return a < b ? -1 : 1 }
        }
        // Même numéro : la version stable passe après ses préversions.
        switch (prerelease.isEmpty, other.prerelease.isEmpty) {
        case (true, true): return 0
        case (true, false): return 1
        case (false, true): return -1
        case (false, false): return Self.compare(prerelease, other.prerelease)
        }
    }

    /// Identifiants comparés un à un : nombres entre eux, texte par ordre alphabétique,
    /// un nombre avant du texte ; à égalité, la liste la plus courte d'abord (règles de semver).
    private static func compare(_ a: [String], _ b: [String]) -> Int {
        for (x, y) in zip(a, b) {
            switch (Int(x), Int(y)) {
            case let (i?, j?): if i != j { return i < j ? -1 : 1 }
            case (.some, nil): return -1
            case (nil, .some): return 1
            case (nil, nil): if x != y { return x < y ? -1 : 1 }
            }
        }
        return a.count == b.count ? 0 : (a.count < b.count ? -1 : 1)
    }
}

/// Recherche des nouvelles versions sur GitHub (liste publique des Releases).
///
/// Deuxième et dernier accès réseau de Recto avec LogoFetcher, demandé explicitement :
/// une seule requête, session éphémère, rien d'autre que l'adresse IP n'est transmis.
/// Au lancement puis au plus une fois par jour, à l'ouverture du panneau ou des réglages :
/// aucun minuteur. Désactivable dans Réglages › À propos.
///
/// Versions bêta (préversions GitHub) : proposées seulement avec « Recevoir les versions bêta »
/// ou quand une bêta est déjà installée. La requête lit alors les dernières Releases au lieu
/// de la seule dernière version stable.
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    struct Release: Codable, Equatable {
        let version: String
        let url: URL
        let published: Date?

        /// « 1.4.0 », « 1.4.0 beta 2 ».
        var displayVersion: String { AppVersion(version)?.displayName ?? version }

        /// Le .dmg de cette Release (nom stable sur GitHub).
        var downloadURL: URL {
            URL(string: "https://github.com/mguyard/Recto/releases/download/v\(version)/Recto.dmg")!
        }
    }

    static let releasesPage = URL(string: "https://github.com/mguyard/Recto/releases")!
    private static let latestAPI = URL(string: "https://api.github.com/repos/mguyard/Recto/releases/latest")!
    /// Dernières Releases, préversions comprises (canal bêta).
    private static let recentAPI = URL(string: "https://api.github.com/repos/mguyard/Recto/releases?per_page=10")!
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

    /// Version installée, préversion comprise : « 1.4.0 », « 1.4.0-beta.2 ».
    /// La préversion vient de la clé `RectoPrerelease` d'Info.plist (vide pour une version stable),
    /// remplie par `build-app.sh` : `CFBundleShortVersionString` garde trois nombres.
    static var currentVersion: String {
        let base = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let prerelease = (Bundle.main.object(forInfoDictionaryKey: "RectoPrerelease") as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        return prerelease.isEmpty ? base : base + "-" + prerelease
    }

    /// Version affichée : « 1.4.0 », « 1.4.0 beta 2 ».
    static var currentDisplayVersion: String {
        AppVersion(currentVersion)?.displayName ?? currentVersion
    }

    /// Une bêta est installée : les bêta suivantes sont proposées, même sans le réglage.
    static var isRunningBeta: Bool {
        AppVersion(currentVersion)?.isPrerelease == true
    }

    /// Versions bêta proposées : réglage activé, ou bêta déjà installée.
    static var offersBetas: Bool {
        AppSettings.shared.receiveBetaUpdates || isRunningBeta
    }

    /// Version plus récente que celle installée, ou `nil`.
    var available: Release? {
        guard let latest, let remote = AppVersion(latest.version), let local = AppVersion(Self.currentVersion),
              remote > local, !remote.isPrerelease || Self.offersBetas else { return nil }
        return latest
    }

    /// Cask Homebrew installé : `recto`, ou `recto@beta` pour les versions bêta.
    static var homebrewCask: String? {
        ["recto", "recto@beta"].first { cask in
            ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"].contains {
                FileManager.default.fileExists(atPath: "\($0)/\(cask)")
            }
        }
    }

    /// Commande de mise à jour pour une installation Homebrew. `brew upgrade` seul ne voit pas
    /// la nouvelle version : Homebrew lit sa copie locale du dépôt de formules, rafraîchie par
    /// `brew update` (de lui-même au plus une fois par jour).
    static var homebrewUpgradeCommand: String {
        "brew update && brew upgrade " + (homebrewCask ?? "recto")
    }

    /// Installée par Homebrew : la mise à jour passe par `homebrewUpgradeCommand`.
    static var installedWithHomebrew: Bool {
        homebrewCask != nil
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
            let release = try await Self.fetch(betas: Self.offersBetas)
            latest = release
            if let data = try? JSONEncoder().encode(release) { defaults.set(data, forKey: Key.latest) }
            failed = false
        } catch {
            failed = true
        }
        lastCheck = Date()
        defaults.set(lastCheck, forKey: Key.lastCheck)
    }

    /// Réglage « Recevoir les versions bêta » modifié : la version proposée change, on vérifie
    /// tout de suite (sans attendre le délai d'un jour).
    func betaPreferenceChanged() {
        Task { await check() }
    }

    func openDownload() {
        guard let release = available else { return }
        NSWorkspace.shared.open(release.downloadURL)
    }

    private static func fetch(betas: Bool) async throws -> Release {
        var request = URLRequest(url: betas ? recentAPI : latestAPI, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // Nom générique : aucune donnée sur l'utilisateur.
        request.setValue("Recto", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try betas ? parseRecent(data) : parse(data)
    }

    private struct Payload: Decodable {
        let tag_name: String
        let html_url: URL
        let published_at: Date?
        let draft: Bool?
        let prerelease: Bool?
    }

    private nonisolated static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Réponse de l'API GitHub « dernière Release » (logique pure, testée).
    nonisolated static func parse(_ data: Data) throws -> Release {
        let payload = try decoder.decode(Payload.self, from: data)
        guard payload.draft != true, payload.prerelease != true, let version = AppVersion(payload.tag_name) else {
            throw URLError(.cannotParseResponse)
        }
        return Release(version: version.description, url: payload.html_url, published: payload.published_at)
    }

    /// Réponse de l'API GitHub « dernières Releases » (canal bêta) : la plus haute version publiée,
    /// préversions comprises, brouillons exclus (logique pure, testée).
    nonisolated static func parseRecent(_ data: Data) throws -> Release {
        let payloads = try decoder.decode([Payload].self, from: data)
        let releases = payloads.compactMap { payload -> (AppVersion, Payload)? in
            guard payload.draft != true, let version = AppVersion(payload.tag_name) else { return nil }
            return (version, payload)
        }
        guard let (version, payload) = releases.max(by: { $0.0 < $1.0 }) else {
            throw URLError(.cannotParseResponse)
        }
        return Release(version: version.description, url: payload.html_url, published: payload.published_at)
    }
}
