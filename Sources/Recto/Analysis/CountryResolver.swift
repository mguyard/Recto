import Foundation

/// Correspondances pays ↔ codes ISO, drapeaux et domaines nationaux.
enum CountryResolver {
    /// Codes ISO 3166-1 alpha-2 connus du système.
    static let allRegionCodes: [String] = Locale.Region.isoRegions
        .map(\.identifier)
        .filter { $0.count == 2 && $0.allSatisfy(\.isLetter) }
        .sorted()

    /// Nom du pays dans la langue de l'interface.
    static func localizedName(for code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }

    /// Drapeau emoji à partir du code ISO (« FR » → 🇫🇷).
    static func flag(for code: String) -> String {
        let base: UInt32 = 0x1F1E6 - 65
        var out = ""
        for scalar in code.uppercased().unicodeScalars where scalar.value >= 65 && scalar.value <= 90 {
            if let flagScalar = Unicode.Scalar(base + scalar.value) {
                out.unicodeScalars.append(flagScalar)
            }
        }
        return out
    }

    /// Index « nom de pays normalisé » → code ISO, dans plusieurs langues.
    private static let nameIndex: [String: String] = {
        var index: [String: String] = [:]
        let languages = ["en", "fr", "de", "es", "it", "nl", "pt"] + [Locale.current.language.languageCode?.identifier ?? "en"]
        for lang in Set(languages) {
            let locale = Locale(identifier: lang)
            for code in allRegionCodes {
                if let name = locale.localizedString(forRegionCode: code) {
                    index[TextTools.normalizeForMatch(name)] = code
                }
            }
        }
        // Formes courtes et usuelles absentes des noms officiels.
        let aliases: [String: String] = [
            "uk": "GB", "u k": "GB", "england": "GB", "angleterre": "GB", "great britain": "GB", "grande bretagne": "GB",
            "usa": "US", "u s a": "US", "us": "US", "united states of america": "US", "etats unis": "US", "etats unis d amerique": "US",
            "deutschland": "DE", "allemagne": "DE", "espana": "ES", "espagne": "ES", "italia": "IT", "italie": "IT",
            "schweiz": "CH", "suisse": "CH", "svizzera": "CH", "switzerland": "CH",
            "belgique": "BE", "belgie": "BE", "belgium": "BE", "nederland": "NL", "pays bas": "NL", "holland": "NL",
            "luxembourg": "LU", "monaco": "MC", "maroc": "MA", "morocco": "MA", "tunisie": "TN", "algerie": "DZ",
            "canada": "CA", "quebec": "CA", "france": "FR", "uae": "AE", "emirats arabes unis": "AE"
        ]
        for (k, v) in aliases { index[k] = v }
        return index
    }()

    /// Code ISO pour un nom de pays (« France », « Deutschland », « FR »…).
    static func isoCode(forCountry raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.count == 2, trimmed.allSatisfy(\.isLetter) {
            let upper = trimmed.uppercased()
            if allRegionCodes.contains(upper) { return upper }
        }
        return nameIndex[TextTools.normalizeForMatch(trimmed)]
    }

    /// Domaines nationaux trop souvent utilisés de façon générique pour indiquer un pays.
    private static let genericCCTLDs: Set<String> = ["io", "ai", "co", "tv", "me", "fm", "ly", "gg", "app", "cc", "ws", "to", "sh", "is", "la", "eu", "so", "vc"]

    /// Pays suggérés par les domaines (.fr, .de, .co.uk…) des e-mails et sites.
    static func regions(fromHosts hosts: [String]) -> [String] {
        var result: [String] = []
        for host in hosts {
            let parts = host.lowercased().split(separator: ".").map(String.init)
            guard let tld = parts.last, tld.count == 2, !genericCCTLDs.contains(tld) else { continue }
            let code = tld == "uk" ? "GB" : tld.uppercased()
            if allRegionCodes.contains(code), !result.contains(code) {
                result.append(code)
            }
        }
        return result
    }
}
