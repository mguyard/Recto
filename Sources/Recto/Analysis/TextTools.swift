import Foundation

/// Petits outils de texte partagés par l'analyse et l'enregistrement.
enum TextTools {
    /// Remplace les caractères invisibles ou exotiques des signatures copiées
    /// (espaces insécables, caractères de largeur nulle, puces…).
    static func cleanInvisible(_ s: String) -> String {
        var out = s
        let replacements: [(String, String)] = [
            ("\u{00A0}", " "), ("\u{202F}", " "), ("\u{2007}", " "), ("\u{2009}", " "),
            ("\u{200B}", ""), ("\u{200C}", ""), ("\u{200D}", ""), ("\u{FEFF}", ""), ("\u{00AD}", ""),
            ("\r\n", "\n"), ("\r", "\n"), ("\u{2028}", "\n"), ("\u{2029}", "\n"), ("\t", " ")
        ]
        for (from, to) in replacements {
            out = out.replacingOccurrences(of: from, with: to)
        }
        return out
    }

    /// Forme de comparaison : minuscules, sans accents, sans ponctuation, espaces simples.
    static func normalizeForMatch(_ s: String) -> String {
        let folded = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var out = ""
        var lastWasSpace = true
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                out.unicodeScalars.append(scalar)
                lastWasSpace = false
            } else if !lastWasSpace {
                out.append(" ")
                lastWasSpace = true
            }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    static func digits(_ s: String) -> String {
        String(s.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }.map(Character.init))
    }

    /// Clé de comparaison d'URL : sans schéma, sans « www. », sans « / » final.
    static func normalizedURLKey(_ s: String) -> String {
        var v = s.trimmingCharacters(in: .whitespaces).lowercased()
        for prefix in ["https://", "http://"] where v.hasPrefix(prefix) {
            v.removeFirst(prefix.count)
        }
        if v.hasPrefix("www.") { v.removeFirst(4) }
        while v.hasSuffix("/") { v.removeLast() }
        return v
    }

    static func hasLetters(_ s: String) -> Bool {
        s.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }

    /// Toutes les lettres sont en majuscules (et il y en a au moins deux).
    static func isAllCaps(_ s: String) -> Bool {
        let letters = s.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard letters.count >= 2 else { return false }
        return letters.allSatisfy { CharacterSet.uppercaseLetters.contains($0) }
    }

    static func isAllLowercase(_ s: String) -> Bool {
        let letters = s.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard letters.count >= 2 else { return false }
        return letters.allSatisfy { CharacterSet.lowercaseLetters.contains($0) }
    }

    /// Particules de noms gardées en minuscules quand elles ne commencent pas le nom.
    private static let particles: Set<String> = ["de", "du", "des", "van", "von", "der", "den", "da", "di", "del", "dos", "y"]

    /// « JEAN-PIERRE » → « Jean-Pierre », « D'ALEMBERT » → « D'Alembert »,
    /// « jean de la fontaine » → « Jean de La Fontaine ».
    static func capitalizeName(_ s: String) -> String {
        let words = s.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        return words.enumerated().map { index, word -> String in
            let lower = word.lowercased()
            if index > 0 && particles.contains(lower) { return lower }
            return capitalizeWord(lower)
        }.joined(separator: " ")
    }

    private static func capitalizeWord(_ word: String) -> String {
        var result = ""
        var capitalizeNext = true
        for ch in word {
            if capitalizeNext && ch.isLetter {
                result += String(ch).uppercased()
                capitalizeNext = false
            } else {
                result.append(ch)
            }
            if ch == "-" || ch == "'" || ch == "’" {
                capitalizeNext = true
            }
        }
        return result
    }

    /// Civilités retirées des noms. Les titres (Dr, Pr, Me) sont conservés à part.
    static let droppedHonorifics: Set<String> = ["m", "mr", "mrs", "ms", "mme", "mlle", "mmes", "mm", "monsieur", "madame", "mademoiselle", "miss", "sir"]
    static let keptTitles: [String: String] = ["dr": "Dr", "pr": "Pr", "prof": "Prof.", "me": "Me", "maitre": "Me", "maître": "Me"]

    /// Sépare une éventuelle civilité en tête de nom.
    /// - Returns: (titre conservé éventuel, nom sans civilité)
    static func stripHonorific(_ name: String) -> (title: String?, rest: String) {
        var words = name.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard words.count >= 2, let first = words.first else { return (nil, name) }
        let key = first.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if droppedHonorifics.contains(key) {
            words.removeFirst()
            return (nil, words.joined(separator: " "))
        }
        if let title = keptTitles[key] {
            words.removeFirst()
            return (title, words.joined(separator: " "))
        }
        return (nil, name)
    }

    /// Valeurs « vides » que les modèles de langage produisent parfois.
    private static let placeholders: Set<String> = [
        "", "n a", "na", "none", "null", "nil", "unknown", "not specified", "not available", "not provided",
        "inconnu", "inconnue", "non specifie", "non specifiee", "non renseigne", "aucun", "aucune", "empty", "vide"
    ]

    static func isPlaceholder(_ s: String) -> Bool {
        placeholders.contains(normalizeForMatch(s))
    }

    /// La valeur figure-t-elle réellement dans le texte source ?
    /// Sert de garde-fou contre les inventions de l'IA.
    static func isGrounded(_ value: String, in normalizedSource: String) -> Bool {
        let v = withoutConnectors(normalizeForMatch(value))
        guard !v.isEmpty else { return false }
        let source = withoutConnectors(normalizedSource)
        return (" " + source + " ").contains(" " + v + " ")
            || (v.count >= 4 && source.contains(v))
    }

    /// Orthographe exacte d'une valeur dans le texte : la suite de mots du texte qui lui est
    /// identique aux accents, à la casse et à la ponctuation près, sur une seule ligne. L'IA
    /// réécrit parfois un nom sans ses accents (« Selection » pour « Sélection ») ; le garde-fou
    /// l'accepte, et c'est l'orthographe du texte qui doit être gardée. `nil` si introuvable.
    static func sourceSpelling(of value: String, in source: String) -> String? {
        let wanted = normalizeForMatch(value).split(separator: " ").map(String.init)
        guard !wanted.isEmpty else { return nil }
        for line in source.split(whereSeparator: \.isNewline) {
            // Mots de la ligne (suites de lettres et chiffres) et leur place dans la ligne.
            var words: [(text: String, range: Range<String.Index>)] = []
            var start: String.Index?
            var index = line.startIndex
            while index <= line.endIndex {
                let isWordCharacter = index < line.endIndex
                    && line[index].unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
                if isWordCharacter, start == nil { start = index }
                if !isWordCharacter, let wordStart = start {
                    words.append((String(line[wordStart..<index]), wordStart..<index))
                    start = nil
                }
                if index == line.endIndex { break }
                index = line.index(after: index)
            }
            guard words.count >= wanted.count else { continue }
            for first in 0...(words.count - wanted.count) {
                let candidate = words[first..<(first + wanted.count)]
                if zip(candidate, wanted).allSatisfy({ normalizeForMatch($0.text) == $1 }) {
                    return String(line[candidate.first!.range.lowerBound..<candidate.last!.range.upperBound])
                }
            }
        }
        return nil
    }

    /// Même valeur, aux accents, à la casse et à la ponctuation près. Deux valeurs vides ne
    /// sont pas « la même valeur ».
    static func isSameValue(_ a: String, _ b: String) -> Bool {
        let na = normalizeForMatch(a)
        return !na.isEmpty && na == normalizeForMatch(b)
    }

    /// Même prénom et même nom, aux accents, à la casse et à la ponctuation près.
    /// Sans nom de famille d'un côté ou de l'autre, on ne peut pas conclure : faux.
    static func isSameName(givenName: String, familyName: String, otherGivenName: String, otherFamilyName: String) -> Bool {
        isSameValue(familyName, otherFamilyName)
            && normalizeForMatch(givenName) == normalizeForMatch(otherGivenName)
    }

    /// La valeur n'est qu'un domaine d'e-mail ou de site recopié tel quel
    /// (« nordlicht-studio.example »). Un nom écrit avec des majuscules (« Booking.com »)
    /// est gardé : c'est alors le nom de la société.
    static func isCopiedDomain(_ value: String, domains: Set<String>) -> Bool {
        let v = value.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty, v == v.lowercased() else { return false }
        let host = v.hasPrefix("www.") ? String(v.dropFirst(4)) : v
        return domains.contains(host)
    }

    /// Mots de liaison ignorés par le garde-fou : l'IA écrit parfois « et » ou « and » là où
    /// le texte a « & » (que normalizeForMatch retire), ou l'inverse.
    private static let connectors: Set<Substring> = ["et", "and"]

    private static func withoutConnectors(_ normalized: String) -> String {
        normalized.split(separator: " ").filter { !connectors.contains($0) }.joined(separator: " ")
    }
}
