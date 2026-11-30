import Foundation

/// Codes QR (ou Aztec, Data Matrix…) imprimés sur les cartes de visite : une vCard ou une
/// MeCard donnent des valeurs exactes, sans analyse ; un lien (profil, site) complète le texte lu.
enum ContactCode {
    /// vCard du code : telle quelle, ou convertie depuis une MeCard. `nil` pour un autre contenu.
    static func vCard(from payload: String) -> String? {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.uppercased().hasPrefix("BEGIN:VCARD") { return trimmed }
        if trimmed.uppercased().hasPrefix("MECARD:") { return vCard(fromMeCard: String(trimmed.dropFirst(7))) }
        return nil
    }

    /// Lien web du code (profil LinkedIn, site de l'entreprise), ajouté au texte à analyser.
    static func link(from payload: String) -> String? {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        guard lower.hasPrefix("https://") || lower.hasPrefix("http://") || lower.hasPrefix("www.") else { return nil }
        guard !trimmed.contains(where: \.isWhitespace) else { return nil }
        return trimmed
    }

    // MARK: MeCard

    /// « N:Martin,Claire;TEL:+33612345678;EMAIL:claire@exemple.example;; » → vCard 3.0.
    /// La note n'est pas reprise : Recto n'écrit pas ce champ.
    static func vCard(fromMeCard body: String) -> String? {
        var lines = ["BEGIN:VCARD", "VERSION:3.0"]
        var hasName = false
        for field in split(body, on: ";") where !field.isEmpty {
            guard let colon = firstUnescaped(":", in: field) else { continue }
            let key = field[..<colon].uppercased()
            let value = unescape(String(field[field.index(after: colon)...])).trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty else { continue }
            switch key {
            case "N":
                // « Nom,Prénom » (ordre japonais d'origine de la MeCard).
                let parts = split(String(field[field.index(after: colon)...]), on: ",").map { unescape($0).trimmingCharacters(in: .whitespaces) }
                let family = parts.first ?? "", given = parts.count > 1 ? parts[1] : ""
                lines.append("N:\(escape(family));\(escape(given));;;")
                lines.append("FN:\(escape([given, family].filter { !$0.isEmpty }.joined(separator: " ")))")
                hasName = true
            case "TEL": lines.append("TEL:\(escape(value))")
            case "EMAIL": lines.append("EMAIL:\(escape(value))")
            case "URL": lines.append("URL:\(escape(value))")
            case "ORG": lines.append("ORG:\(escape(value))")
            case "TITLE": lines.append("TITLE:\(escape(value))")
            case "NICKNAME": lines.append("NICKNAME:\(escape(value))")
            case "BDAY" where value.count == 8:
                // AAAAMMJJ → AAAA-MM-JJ
                let d = Array(value)
                lines.append("BDAY:\(String(d[0..<4]))-\(String(d[4..<6]))-\(String(d[6..<8]))")
            case "ADR":
                // Boîte postale, complément, rue, ville, région, code postal, pays : séparés par des virgules.
                let parts = split(String(field[field.index(after: colon)...]), on: ",").map { escape(unescape($0).trimmingCharacters(in: .whitespaces)) }
                lines.append("ADR;TYPE=WORK:" + parts.joined(separator: ";"))
            default:
                break
            }
        }
        guard hasName || lines.count > 2 else { return nil }
        lines.append("END:VCARD")
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// Découpe sur un séparateur non précédé d'une barre oblique inverse.
    private static func split(_ text: String, on separator: Character) -> [String] {
        var parts: [String] = []
        var current = ""
        var escaped = false
        for ch in text {
            if escaped {
                current.append("\\")
                current.append(ch)
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == separator {
                parts.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        parts.append(current)
        return parts
    }

    private static func firstUnescaped(_ target: Character, in text: String) -> String.Index? {
        var escaped = false
        for index in text.indices {
            let ch = text[index]
            if escaped { escaped = false } else if ch == "\\" { escaped = true } else if ch == target { return index }
        }
        return nil
    }

    private static func unescape(_ text: String) -> String {
        var out = ""
        var escaped = false
        for ch in text {
            if escaped { out.append(ch); escaped = false } else if ch == "\\" { escaped = true } else { out.append(ch) }
        }
        return out
    }

    /// Échappement d'une valeur texte de vCard 3.0.
    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}
