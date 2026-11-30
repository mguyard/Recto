import Contacts
import Foundation
import PhoneNumberKit

/// Reconnaît le pays d'un numéro et le met au format international (+33 6 12 34 56 78).
@MainActor
final class PhoneNormalizer {
    static let shared = PhoneNormalizer()

    struct Result {
        let formatted: String
        let region: String?
        let isMobile: Bool
        let isFixedLine: Bool
    }

    /// Chargé à la demande et libéré quand plus aucune fiche n'est ouverte :
    /// les métadonnées de tous les pays occupent quelques Mo une fois décodées.
    private var cachedUtility: PhoneNumberUtility?
    private var utility: PhoneNumberUtility {
        if let cachedUtility { return cachedUtility }
        let created = PhoneNumberUtility(metadataCallback: PhoneNormalizer.loadMetadata)
        cachedUtility = created
        return created
    }

    func releaseResources() {
        cachedUtility = nil
    }

    /// Le script de build copie les métadonnées de PhoneNumberKit dans les ressources de l'app.
    /// En développement (`swift run`), on retombe sur le chargement standard du paquet.
    nonisolated static func loadMetadata() throws -> Data? {
        if let url = Bundle.main.url(forResource: "PhoneNumberMetadata", withExtension: "json") {
            return try Data(contentsOf: url)
        }
        return try PhoneNumberUtility.defaultMetadataCallback()
    }

    /// Analyse un numéro en essayant les pays candidats dans l'ordre.
    /// - Parameters:
    ///   - raw: le numéro tel qu'écrit.
    ///   - candidates: pays probables (adresse, domaines…), du plus au moins sûr.
    ///   - fallbackRegion: pays par défaut des réglages.
    ///   - international: mettre au format international ou garder l'écriture d'origine.
    func normalize(_ raw: String, candidates: [String], fallbackRegion: String, international: Bool) -> Result? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // « +33 (0)1 23 45 67 89 » : le (0) national n'a rien à faire après l'indicatif.
        if cleaned.hasPrefix("+") || cleaned.hasPrefix("00") {
            cleaned = cleaned.replacingOccurrences(of: "(0)", with: "")
        }
        guard TextTools.digits(cleaned).count >= 6 else { return nil }

        var regions: [String] = []
        for code in candidates + [fallbackRegion, PhoneNumberUtility.defaultRegionCode()] where !regions.contains(code) {
            regions.append(code)
        }

        for region in regions {
            guard let number = try? utility.parse(cleaned, withRegion: region) else { continue }
            let detected = utility.getRegionCode(of: number) ?? region
            let output = international ? utility.format(number, toType: .international) : raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(
                formatted: output,
                region: detected,
                isMobile: number.type == .mobile,
                isFixedLine: number.type == .fixedLine
            )
        }
        return nil
    }

    /// Exemple de numéro mobile du pays, écrit comme sur place (démonstration de la présentation).
    func exampleNumber(for region: String) -> String? {
        utility.getFormattedExampleNumber(forCountry: region, ofType: .mobile, withFormat: .national)
    }

    /// Pays candidats pour les numéros d'une fiche, du plus fiable au moins fiable.
    static func candidateRegions(for draft: ContactDraft) -> [String] {
        var result: [String] = []
        for address in draft.addresses {
            if !address.isoCountryCode.isEmpty {
                result.append(address.isoCountryCode.uppercased())
            } else if let code = CountryResolver.isoCode(forCountry: address.country) {
                result.append(code)
            }
        }
        let hosts = draft.emails.compactMap { $0.value.split(separator: "@").last.map(String.init) }
            + draft.urls.compactMap { URL(string: $0.value.hasPrefix("http") ? $0.value : "https://" + $0.value)?.host() }
        for code in CountryResolver.regions(fromHosts: hosts) where !result.contains(code) {
            result.append(code)
        }
        return result
    }

    /// Met à jour les téléphones d'une fiche : pays, format, et étiquette mobile/fixe
    /// quand l'analyse n'en a pas trouvé.
    func apply(to draft: ContactDraft, international: Bool, fallbackRegion: String) {
        let candidates = Self.candidateRegions(for: draft)
        for index in draft.phones.indices {
            let entry = draft.phones[index]
            // Un numéro retouché à la main n'a plus d'original : on n'y touche pas ici.
            guard let original = entry.original else { continue }
            guard let result = normalize(original, candidates: candidates, fallbackRegion: fallbackRegion, international: international) else {
                draft.phones[index].region = nil
                draft.phones[index].value = original
                continue
            }
            draft.phones[index].value = result.formatted
            draft.phones[index].region = result.region
            // Étiquette déduite du type de ligne si le texte ne disait rien.
            if entry.labelIsGuess {
                if result.isMobile { draft.phones[index].label = CNLabelPhoneNumberMobile }
                else if result.isFixedLine { draft.phones[index].label = CNLabelWork }
            }
        }
    }
}
