import Testing
@testable import Recto

// Données d'exemple fictives uniquement.

@Suite("TextTools")
struct TextToolsTests {
    @Test("Forme de comparaison : minuscules, sans accents ni ponctuation")
    func normalizeForMatch() {
        #expect(TextTools.normalizeForMatch("  Hélène DUPRÉ-Martin, ") == "helene dupre martin")
        #expect(TextTools.normalizeForMatch("—") == "")
    }

    @Test("Caractères invisibles des signatures copiées")
    func cleanInvisible() {
        #expect(TextTools.cleanInvisible("06\u{00A0}12\u{202F}34\u{200B}56") == "06 12 3456")
        #expect(TextTools.cleanInvisible("a\r\nb\rc") == "a\nb\nc")
    }

    @Test("Noms en majuscules remis en forme", arguments: [
        ("JEAN-PIERRE", "Jean-Pierre"),
        ("D'ALEMBERT", "D'Alembert"),
        ("jean de la fontaine", "Jean de La Fontaine"),
        ("VAN DER BERG", "Van der Berg"),
    ])
    func capitalizeName(input: String, expected: String) {
        #expect(TextTools.capitalizeName(input) == expected)
    }

    @Test("Civilités retirées, titres conservés à part")
    func stripHonorific() {
        #expect(TextTools.stripHonorific("Mme Claire Martin") == (nil, "Claire Martin"))
        #expect(TextTools.stripHonorific("M. Paul Leroy") == (nil, "Paul Leroy"))
        #expect(TextTools.stripHonorific("Dr Anne Petit") == ("Dr", "Anne Petit"))
        // Un seul mot : rien à retirer.
        #expect(TextTools.stripHonorific("Madame") == (nil, "Madame"))
    }

    @Test("Valeurs vides produites par les modèles de langage", arguments: ["", "N/A", "none", "Non renseigné", "inconnu"])
    func placeholders(value: String) {
        #expect(TextTools.isPlaceholder(value))
    }

    @Test("Une vraie valeur n'est pas un placeholder")
    func notPlaceholder() {
        #expect(!TextTools.isPlaceholder("Claire"))
    }

    @Test("Clé de comparaison d'URL")
    func normalizedURLKey() {
        #expect(TextTools.normalizedURLKey("https://www.Example.com/") == "example.com")
        #expect(TextTools.normalizedURLKey("http://example.com/equipe//") == "example.com/equipe")
    }

    @Test("Même valeur aux accents et à la casse près (#1)")
    func sameValue() {
        #expect(TextTools.isSameValue("Nordlicht Studio", "NORDLICHT  studio"))
        #expect(TextTools.isSameValue("Développement", "developpement"))
        #expect(!TextTools.isSameValue("Business Development", "Nordlicht Studio"))
        #expect(!TextTools.isSameValue("", ""))
    }

    @Test("Même personne : prénom et nom identiques, aux accents et à la casse près")
    func isSameName() {
        #expect(TextTools.isSameName(givenName: "Hélène", familyName: "DUPRÉ", otherGivenName: "helene", otherFamilyName: "Dupré"))
        // Même numéro de standard, autre personne : pas la même fiche.
        #expect(!TextTools.isSameName(givenName: "Camille", familyName: "Fournier", otherGivenName: "Claire", otherFamilyName: "Martin"))
        #expect(!TextTools.isSameName(givenName: "Claire", familyName: "Martin", otherGivenName: "Sophie", otherFamilyName: "Martin"))
        // Sans nom de famille, on ne conclut pas.
        #expect(!TextTools.isSameName(givenName: "Claire", familyName: "", otherGivenName: "Claire", otherFamilyName: ""))
    }

    @Test("Domaine recopié comme nom de société (#1)")
    func copiedDomain() {
        let domains: Set<String> = ["nordlicht-studio.example", "booking.com"]
        #expect(TextTools.isCopiedDomain("nordlicht-studio.example", domains: domains))
        #expect(TextTools.isCopiedDomain("www.nordlicht-studio.example", domains: domains))
        // Écrit avec une majuscule : c'est le nom de la société.
        #expect(!TextTools.isCopiedDomain("Booking.com", domains: domains))
        #expect(!TextTools.isCopiedDomain("Nordlicht Studio", domains: domains))
        #expect(!TextTools.isCopiedDomain("autre.example", domains: domains))
    }

    @Test("Majuscules et minuscules")
    func letterCase() {
        #expect(TextTools.isAllCaps("DUPONT"))
        #expect(!TextTools.isAllCaps("Dupont"))
        #expect(!TextTools.isAllCaps("A"))
        #expect(TextTools.isAllLowercase("dupont"))
    }
}

/// Le garde-fou contre les inventions de l'IA : une valeur n'est retenue que si elle figure
/// dans le texte source.
@Suite("Garde-fou de l'IA (isGrounded)")
struct GroundingTests {
    let source = TextTools.normalizeForMatch("""
        Claire Martin
        Responsable infrastructure & sécurité
        Groupe Hexagone — Paris
        """)

    @Test("Valeurs présentes dans le texte, même avec accents ou casse différents", arguments: [
        "Claire Martin", "CLAIRE MARTIN", "Responsable infrastructure & securite", "Groupe Hexagone", "Paris",
    ])
    func grounded(value: String) {
        #expect(TextTools.isGrounded(value, in: source))
    }

    @Test("Valeurs inventées refusées", arguments: ["Directrice", "Lyon", "Hexagone SA", "Claire Dupont"])
    func notGrounded(value: String) {
        #expect(!TextTools.isGrounded(value, in: source))
    }

    @Test("« & », « et » et « and » sont équivalents", arguments: [
        "Responsable infrastructure et sécurité", "Responsable infrastructure and securite",
    ])
    func connectorsFromAI(value: String) {
        // Le texte source a « & », l'IA a écrit « et » ou « and ».
        #expect(TextTools.isGrounded(value, in: source))
    }

    @Test("« & » de l'IA retrouvé dans un texte qui écrit « et »")
    func ampersandFromAI() {
        let source = TextTools.normalizeForMatch("Directrice achats et logistique")
        #expect(TextTools.isGrounded("Directrice achats & logistique", in: source))
    }

    @Test("Un mot de liaison seul n'est jamais retenu")
    func connectorAlone() {
        #expect(!TextTools.isGrounded("et", in: source))
        #expect(!TextTools.isGrounded("&", in: source))
    }

    @Test("Un fragment court doit correspondre à un mot entier")
    func shortFragment() {
        // « Par » est dans « Paris », mais trop court pour être accepté à l'intérieur d'un mot.
        #expect(!TextTools.isGrounded("Par", in: source))
    }

    @Test("Une valeur vide n'est jamais retenue")
    func empty() {
        #expect(!TextTools.isGrounded("  ", in: source))
    }
}
