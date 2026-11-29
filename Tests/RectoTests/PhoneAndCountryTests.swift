import Testing
@testable import Recto

// Numéros fictifs uniquement.

@Suite("Téléphones (PhoneNormalizer)")
@MainActor
struct PhoneNormalizerTests {
    let normalizer = PhoneNormalizer()

    @Test("Mobile français mis au format international")
    func frenchMobile() throws {
        let result = try #require(normalizer.normalize("06 12 34 56 78", candidates: [], fallbackRegion: "FR", international: true))
        #expect(result.formatted == "+33 6 12 34 56 78")
        #expect(result.region == "FR")
        #expect(result.isMobile)
    }

    @Test("Le (0) national après l'indicatif est retiré")
    func nationalZero() throws {
        let result = try #require(normalizer.normalize("+33 (0)1 23 45 67 89", candidates: [], fallbackRegion: "FR", international: true))
        #expect(result.formatted == "+33 1 23 45 67 89")
        #expect(result.isFixedLine)
    }

    @Test("L'indicatif présent l'emporte sur le pays par défaut")
    func explicitCountryCode() throws {
        let result = try #require(normalizer.normalize("+32 470 12 34 56", candidates: [], fallbackRegion: "FR", international: true))
        #expect(result.region == "BE")
    }

    @Test("Le pays candidat (adresse, domaine) passe avant le pays par défaut")
    func candidateRegion() throws {
        let result = try #require(normalizer.normalize("0470 12 34 56", candidates: ["BE"], fallbackRegion: "FR", international: true))
        #expect(result.region == "BE")
        #expect(result.formatted.hasPrefix("+32"))
    }

    @Test("Sans conversion, l'écriture d'origine est gardée")
    func keepOriginal() throws {
        let result = try #require(normalizer.normalize(" 06 12 34 56 78 ", candidates: [], fallbackRegion: "FR", international: false))
        #expect(result.formatted == "06 12 34 56 78")
    }

    @Test("Trop peu de chiffres : pas un numéro")
    func tooShort() {
        #expect(normalizer.normalize("12 34", candidates: [], fallbackRegion: "FR", international: true) == nil)
    }
}

@Suite("Pays (CountryResolver)")
struct CountryResolverTests {
    @Test("Code ISO d'après le nom du pays", arguments: [
        ("France", "FR"), ("FR", "FR"), ("fr", "FR"), ("Deutschland", "DE"),
    ])
    func isoCode(name: String, expected: String) {
        #expect(CountryResolver.isoCode(forCountry: name) == expected)
    }

    @Test("Nom inconnu ou vide")
    func unknown() {
        #expect(CountryResolver.isoCode(forCountry: "") == nil)
        #expect(CountryResolver.isoCode(forCountry: "Atlantide") == nil)
    }

    @Test("Pays déduits des domaines, sans les domaines génériques")
    func regionsFromHosts() {
        #expect(CountryResolver.regions(fromHosts: ["exemple.fr", "exemple.co.uk", "exemple.io", "exemple.com", "autre.fr"]) == ["FR", "GB"])
    }
}
