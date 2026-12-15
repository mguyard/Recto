import Carbon.HIToolbox
import Combine
import Foundation

/// Raccourci clavier global (codes Carbon).
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    /// Texte affiché, ex. « ⌃⌘C ».
    var display: String
}

enum HotKeyAction: UInt32, CaseIterable, Identifiable {
    case analyzeSelection = 1
    case captureArea = 2
    case search = 3

    var id: UInt32 { rawValue }

    var title: String {
        switch self {
        case .analyzeSelection: return L10n.t("Analyze selection")
        case .captureArea: return L10n.t("Capture screen area")
        case .search: return L10n.t("Search contacts")
        }
    }

    var defaultShortcut: Shortcut {
        #if DEBUG
        // Recto Dev ajoute ⌥ : elle peut tourner en même temps que la version installée,
        // qui garde ⌃⌘C, ⌃⌘X et ⌃⌘K (un raccourci global n'appartient qu'à une seule app).
        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        let symbols = "⌃⌥⌘"
        #else
        let modifiers = UInt32(controlKey | cmdKey)
        let symbols = "⌃⌘"
        #endif
        switch self {
        case .analyzeSelection:
            return Shortcut(keyCode: UInt32(kVK_ANSI_C), modifiers: modifiers, display: symbols + "C")
        case .captureArea:
            return Shortcut(keyCode: UInt32(kVK_ANSI_X), modifiers: modifiers, display: symbols + "X")
        case .search:
            return Shortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: modifiers, display: symbols + "K")
        }
    }
}

/// Réglages de l'app, enregistrés dans les préférences utilisateur.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Key {
        static let useAI = "useAI"
        static let aiTimeout = "aiTimeout"
        static let internationalPhones = "internationalPhones"
        static let defaultRegion = "defaultRegion"
        static let fixCapitals = "fixCapitals"
        static let defaultContainerID = "defaultContainerID"
        static let template = "fieldTemplate"
        static let addOriginDate = "addOriginDate"
        static let fetchLogos = "fetchLogos"
        static let shortcuts = "shortcuts"
        static let interfaceLanguage = "interfaceLanguage"
        static let didOnboard = "didOnboard"
        static let onboardingResumePage = "onboardingResumePage"
        static let recentContactIDs = "recentContactIDs"
        static let defaultGroups = "defaultGroups"
        static let autoCheckUpdates = "autoCheckUpdates"
        static let receiveBetaUpdates = "receiveBetaUpdates"
        static let mcpEnabled = "mcpEnabled"
        static let mcpAutoApprove = "mcpAutoApprove"
        static let mcpAccountID = "mcpAccountID"
        static let mcpGroupID = "mcpGroupID"
        static let duplicateCleanup = "duplicateCleanup"
    }

    @Published var useAI: Bool { didSet { defaults.set(useAI, forKey: Key.useAI) } }
    /// Temps accordé à Apple Intelligence, en secondes ; au-delà, on garde l'analyse locale.
    @Published var aiTimeout: Int { didSet { defaults.set(aiTimeout, forKey: Key.aiTimeout) } }
    static let aiTimeoutChoices = [15, 30, 45, 60, 90, 120]
    @Published var internationalPhones: Bool { didSet { defaults.set(internationalPhones, forKey: Key.internationalPhones) } }
    @Published var defaultRegion: String { didSet { defaults.set(defaultRegion, forKey: Key.defaultRegion) } }
    @Published var fixCapitals: Bool { didSet { defaults.set(fixCapitals, forKey: Key.fixCapitals) } }
    /// Compte Contacts par défaut ; vide = celui choisi dans Contacts.
    @Published var defaultContainerID: String { didSet { defaults.set(defaultContainerID, forKey: Key.defaultContainerID) } }
    @Published var template: Set<FieldKind> { didSet { defaults.set(template.map(\.rawValue).sorted(), forKey: Key.template) } }
    @Published var addOriginDate: Bool { didSet { defaults.set(addOriginDate, forKey: Key.addOriginDate) } }
    @Published var fetchLogos: Bool { didSet { defaults.set(fetchLogos, forKey: Key.fetchLogos) } }
    @Published var shortcuts: [UInt32: Shortcut] { didSet { saveShortcuts() } }
    /// "system", "en" ou "fr".
    @Published var interfaceLanguage: String { didSet { applyInterfaceLanguage() } }
    @Published var didOnboard: Bool { didSet { defaults.set(didOnboard, forKey: Key.didOnboard) } }
    /// Page de la présentation affichée quand Recto s'est arrêté pendant celle-ci (macOS demande
    /// de relancer l'app après l'autorisation d'enregistrement de l'écran) : elle reprend à cette
    /// page au lancement suivant. `nil` quand la présentation a été fermée.
    var onboardingResumePage: Int? {
        get { defaults.object(forKey: Key.onboardingResumePage) as? Int }
        set {
            if let newValue { defaults.set(newValue, forKey: Key.onboardingResumePage) }
            else { defaults.removeObject(forKey: Key.onboardingResumePage) }
        }
    }
    /// Recherche automatique des nouvelles versions (UpdateChecker).
    @Published var autoCheckUpdates: Bool { didSet { defaults.set(autoCheckUpdates, forKey: Key.autoCheckUpdates) } }
    /// Proposer aussi les versions bêta (préversions GitHub). Désactivé par défaut.
    @Published var receiveBetaUpdates: Bool { didSet { defaults.set(receiveBetaUpdates, forKey: Key.receiveBetaUpdates) } }
    /// Serveur MCP : un assistant de ce Mac peut envoyer des textes à Recto. Désactivé par défaut.
    @Published var mcpEnabled: Bool { didSet { defaults.set(mcpEnabled, forKey: Key.mcpEnabled) } }
    /// Fiches de l'assistant enregistrées dès leur analyse, sauf doublon. Désactivé par défaut.
    @Published var mcpAutoApprove: Bool { didSet { defaults.set(mcpAutoApprove, forKey: Key.mcpAutoApprove) } }
    /// Compte des fiches de l'assistant ; vide : le même que pour les autres fiches.
    @Published var mcpAccountID: String { didSet { defaults.set(mcpAccountID, forKey: Key.mcpAccountID) } }
    /// Groupe des fiches de l'assistant ; vide : aucun.
    @Published var mcpGroupID: String { didSet { defaults.set(mcpGroupID, forKey: Key.mcpGroupID) } }
    /// Fiches de la même personne dans d'autres comptes, à l'enregistrement d'une fiche : gardées
    /// (par défaut), supprimées après confirmation, ou supprimées d'office.
    @Published var duplicateCleanup: DuplicateCleanup { didSet { defaults.set(duplicateCleanup.rawValue, forKey: Key.duplicateCleanup) } }
    /// Groupe par défaut pour chaque compte : [identifiant du compte : identifiant du groupe].
    @Published var defaultGroups: [String: String] { didSet { defaults.set(defaultGroups, forKey: Key.defaultGroups) } }

    private init() {
        // Variable locale : les propriétés de l'objet ne sont pas encore toutes initialisées.
        let defaults = UserDefaults.standard
        let region = Locale.current.region?.identifier ?? "FR"
        defaults.register(defaults: [
            Key.useAI: true,
            Key.aiTimeout: 60,
            Key.internationalPhones: true,
            Key.defaultRegion: region.count == 2 ? region : "FR",
            Key.fixCapitals: true,
            Key.defaultContainerID: "",
            Key.addOriginDate: true,
            Key.fetchLogos: false,
            Key.interfaceLanguage: "system",
            Key.didOnboard: false,
            Key.autoCheckUpdates: true,
            Key.receiveBetaUpdates: false,
            Key.mcpEnabled: false,
            Key.mcpAutoApprove: false,
            Key.mcpAccountID: "",
            Key.mcpGroupID: "",
            Key.duplicateCleanup: DuplicateCleanup.keep.rawValue
        ])
        useAI = defaults.bool(forKey: Key.useAI)
        aiTimeout = defaults.integer(forKey: Key.aiTimeout)
        internationalPhones = defaults.bool(forKey: Key.internationalPhones)
        defaultRegion = defaults.string(forKey: Key.defaultRegion) ?? "FR"
        fixCapitals = defaults.bool(forKey: Key.fixCapitals)
        defaultContainerID = defaults.string(forKey: Key.defaultContainerID) ?? ""
        addOriginDate = defaults.bool(forKey: Key.addOriginDate)
        fetchLogos = defaults.bool(forKey: Key.fetchLogos)
        interfaceLanguage = defaults.string(forKey: Key.interfaceLanguage) ?? "system"
        didOnboard = defaults.bool(forKey: Key.didOnboard)
        autoCheckUpdates = defaults.bool(forKey: Key.autoCheckUpdates)
        receiveBetaUpdates = defaults.bool(forKey: Key.receiveBetaUpdates)
        mcpEnabled = defaults.bool(forKey: Key.mcpEnabled)
        mcpAutoApprove = defaults.bool(forKey: Key.mcpAutoApprove)
        mcpAccountID = defaults.string(forKey: Key.mcpAccountID) ?? ""
        mcpGroupID = defaults.string(forKey: Key.mcpGroupID) ?? ""
        duplicateCleanup = DuplicateCleanup(rawValue: defaults.string(forKey: Key.duplicateCleanup) ?? "") ?? .keep
        defaultGroups = (defaults.dictionary(forKey: Key.defaultGroups) as? [String: String]) ?? [:]

        if let raw = defaults.array(forKey: Key.template) as? [String] {
            template = Set(raw.compactMap(FieldKind.init(rawValue:)))
        } else {
            template = FieldKind.defaultTemplate
        }

        var loaded: [UInt32: Shortcut] = [:]
        if let data = defaults.data(forKey: Key.shortcuts),
           let decoded = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            for (k, v) in decoded { if let id = UInt32(k) { loaded[id] = v } }
        }
        for action in HotKeyAction.allCases where loaded[action.rawValue] == nil {
            loaded[action.rawValue] = action.defaultShortcut
        }
        shortcuts = loaded
    }

    func shortcut(for action: HotKeyAction) -> Shortcut? {
        shortcuts[action.rawValue]
    }

    private func saveShortcuts() {
        let encodable = Dictionary(uniqueKeysWithValues: shortcuts.map { (String($0.key), $0.value) })
        if let data = try? JSONEncoder().encode(encodable) {
            defaults.set(data, forKey: Key.shortcuts)
        }
    }

    /// Langue forcée de l'interface : prise en compte au prochain lancement.
    private func applyInterfaceLanguage() {
        defaults.set(interfaceLanguage, forKey: Key.interfaceLanguage)
        if interfaceLanguage == "system" {
            defaults.removeObject(forKey: "AppleLanguages")
        } else {
            defaults.set([interfaceLanguage], forKey: "AppleLanguages")
        }
    }

    // MARK: Fiches récentes (affichées dans la recherche quand le champ est vide)

    var recentContactIDs: [String] {
        defaults.stringArray(forKey: Key.recentContactIDs) ?? []
    }

    func rememberContact(_ id: String) {
        var list = recentContactIDs.filter { $0 != id }
        list.insert(id, at: 0)
        defaults.set(Array(list.prefix(8)), forKey: Key.recentContactIDs)
    }

    /// Contact supprimé (enregistrement annulé) : retiré des fiches récentes.
    func forgetContact(_ id: String) {
        defaults.set(recentContactIDs.filter { $0 != id }, forKey: Key.recentContactIDs)
    }
}

/// Sort des autres fiches d'une personne (dans d'autres comptes) quand Recto enregistre la
/// sienne. Jamais appliqué aux fiches de l'assistant ni à « Tout approuver ».
enum DuplicateCleanup: String, CaseIterable, Identifiable {
    case keep, ask, automatic

    var id: String { rawValue }

    var title: String {
        switch self {
        // Libellés courts : le menu prend la largeur du plus long, la ligne explique le reste.
        case .keep: return L10n.t("Keep")
        case .ask: return L10n.t("Ask")
        case .automatic: return L10n.t("Delete")
        }
    }
}
