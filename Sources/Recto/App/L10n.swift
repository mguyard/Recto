import Foundation

/// Accès centralisé aux chaînes traduites.
///
/// Les clés sont les textes anglais. Les traductions vivent dans
/// `Packaging/Localization/<langue>.lproj/Localizable.strings`, copiées dans
/// le paquet de l'app par le script de build. Toutes les chaînes de l'interface
/// passent par `L10n.t` ou `L10n.f`, ce qui permet au script de vérification de
/// contrôler qu'aucune clé ne manque.
enum L10n {
    /// Chaîne simple.
    static func t(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    /// Chaîne avec paramètres (format printf : %@, %lld, %.1f…).
    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: args)
    }
}
