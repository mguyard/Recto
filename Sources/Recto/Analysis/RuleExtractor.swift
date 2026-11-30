import Contacts
import Foundation

/// Indice d'étiquette trouvé à côté d'un numéro (« Mobile : », « Fax »…).
enum PhoneHint: Equatable {
    case mobile, work, main, fax, home

    var label: String {
        switch self {
        case .mobile: return CNLabelPhoneNumberMobile
        case .work: return CNLabelWork
        case .main: return CNLabelPhoneNumberMain
        case .fax: return CNLabelPhoneNumberWorkFax
        case .home: return CNLabelHome
        }
    }
}

struct RulePhone: Equatable {
    var raw: String
    var hint: PhoneHint?
    var digits: String { TextTools.digits(raw) }
}

/// Résultat de l'analyse locale, sans IA.
struct RuleResult {
    var namePrefix = ""
    var givenName = ""
    var middleName = ""
    var familyName = ""
    var jobTitle = ""
    var department = ""
    var organization = ""
    var emails: [String] = []
    var phones: [RulePhone] = []
    var urls: [String] = []
    var socials: [SocialEntry] = []
    var address: PostalEntry? = nil
    /// Personnes écrites « Nom <adresse> » (en-têtes d'e-mail, invitations).
    var mailboxes: [Mailbox] = []
}

/// Une personne d'une liste d'adresses : « Sofia Marín <sofia.marin@acme-industries.example> ».
struct Mailbox: Equatable {
    var name: String
    var email: String
}

/// Analyse locale par règles : instantanée, sert de base avant l'IA et de
/// solution de repli quand Apple Intelligence n'est pas disponible.
struct RuleExtractor {
    // MARK: Vocabulaire

    static let personalDomains: Set<String> = [
        "gmail.com", "googlemail.com", "outlook.com", "outlook.fr", "hotmail.com", "hotmail.fr", "live.com", "live.fr",
        "msn.com", "yahoo.com", "yahoo.fr", "icloud.com", "me.com", "mac.com", "aol.com", "orange.fr", "wanadoo.fr",
        "free.fr", "sfr.fr", "neuf.fr", "laposte.net", "bbox.fr", "numericable.fr", "gmx.fr", "gmx.com", "gmx.de",
        "web.de", "proton.me", "protonmail.com", "pm.me", "tutanota.com", "yandex.com", "mail.com", "skynet.be", "bluewin.ch"
    ]

    private static let closingPhrases = [
        "cordialement", "bien cordialement", "tres cordialement", "bien a vous", "bien a toi", "best regards", "regards",
        "kind regards", "warm regards", "sincerely", "merci", "thanks", "thank you", "bonne journee", "bonne soiree",
        "bonne fin de journee", "salutations", "sinceres salutations", "a bientot", "envoye de mon", "sent from my",
        "get outlook", "telecharger outlook", "cheers", "amities", "bises", "bonjour", "hello", "hi "
    ]

    private static let titleWords: Set<String> = [
        "manager", "directeur", "directrice", "director", "head", "responsable", "chef", "ingenieur", "ingenieure",
        "engineer", "consultant", "consultante", "architecte", "architect", "president", "presidente", "ceo", "cto",
        "cfo", "coo", "cio", "ciso", "cmo", "vp", "evp", "svp", "avp", "founder", "fondateur", "fondatrice", "cofondateur",
        "cofondatrice", "cofounder", "partner", "associe", "associee", "gerant", "gerante", "account", "sales",
        "commercial", "commerciale", "charge", "chargee", "assistant", "assistante", "analyst", "analyste", "developer",
        "developpeur", "developpeuse", "specialist", "specialiste", "officer", "lead", "principal", "senior", "junior",
        "executive", "administrator", "administrateur", "administratrice", "technicien", "technicienne", "technician",
        "coordinator", "coordinateur", "coordinatrice", "delegue", "deleguee", "attache", "attachee", "conseiller",
        "conseillere", "avocat", "avocate", "notaire", "expert", "experte", "maire", "adjoint", "adjointe", "secretaire",
        "comptable", "controleur", "auditeur", "auditrice", "owner", "designer", "rssi", "dsi", "drh", "daf", "pdg",
        "dg", "md", "intern", "stagiaire", "advisor", "conseil", "recruiter", "recruteur", "recruteuse", "buyer",
        "acheteur", "acheteuse", "superviseur", "supervisor", "professor", "professeur", "docteur", "doctor",
        "cheffe", "partenaire",
        // Allemand, espagnol, italien, néerlandais (sans accents, comme le texte comparé).
        "leiter", "leiterin", "geschaftsfuhrer", "geschaftsfuhrerin", "berater", "beraterin", "referent", "referentin",
        "inhaber", "inhaberin", "ingenieurin", "vorstand",
        "directora", "jefe", "jefa", "gerente", "ingeniero", "ingeniera", "asesor", "asesora", "consultor", "consultora",
        "coordinador", "coordinadora", "comercial",
        "responsabile", "direttore", "direttrice", "amministratore", "ingegnere", "consulente",
        "adviseur", "medewerker"
    ]

    private static let departmentWords: Set<String> = [
        "service", "departement", "department", "dept", "division", "pole", "team", "equipe", "bu", "unit", "direction"
    ]

    private static let companySuffixes: Set<String> = [
        "sa", "sas", "sasu", "sarl", "eurl", "sci", "sca", "snc", "scop", "inc", "llc", "llp", "ltd", "limited", "gmbh",
        "ag", "plc", "corp", "corporation", "group", "groupe", "holding", "bv", "nv", "spa", "srl", "oy", "ab", "pty",
        "kg", "se", "co", "company", "companies", "technologies", "solutions", "systems", "consulting", "partners"
    ]

    /// Mots qui ouvrent un nom d'organisation (« Mairie de… », « Hôpital… »).
    private static let organizationWords: Set<String> = [
        "mairie", "commune", "ville", "hopital", "clinique", "universite", "ecole", "lycee", "college", "institut",
        "association", "fondation", "cabinet", "agence", "banque", "ministere", "conseil", "chambre", "prefecture",
        "hospital", "clinic", "university", "school", "institute", "foundation", "agency", "bank", "ministry", "council"
    ]

    private static let streetWords: Set<String> = [
        "rue", "avenue", "av", "ave", "bd", "boulevard", "blvd", "chemin", "place", "allee", "quai", "impasse", "route",
        "rte", "cours", "square", "esplanade", "parvis", "voie", "passage", "faubourg", "fbg", "street", "st", "road",
        "rd", "lane", "drive", "dr", "way", "strasse", "str", "via", "calle", "tour", "batiment", "bat", "immeuble",
        "residence", "zone", "za", "zi", "zac", "parc", "campus", "cs", "bp", "lieu", "dit", "hameau", "lotissement",
        "suite", "floor", "etage", "building", "plaza", "piazza", "platz", "weg", "laan", "straat", "avinguda", "rua"
    ]

    // MARK: Expressions

    private static let emailRegex = try! NSRegularExpression(
        pattern: #"[A-Z0-9._%+'\-]+@[A-Z0-9.\-]+\.[A-Z]{2,24}"#, options: [.caseInsensitive])

    /// Repli pour les numéros que le détecteur système ne voit pas.
    private static let phoneRegex = try! NSRegularExpression(
        pattern: #"(?<![\w+])(?:\+|00|\()?\d[\d \.\-\(\)/]{6,22}\d(?!\w)"#)

    /// « Nom <adresse> », avec ou sans guillemets. Le nom s'arrête aux séparateurs de liste
    /// et aux deux-points des en-têtes (« De : », « To: »).
    private static let mailboxRegex = try! NSRegularExpression(
        pattern: #"([^<>,;:"\n]*[\p{L}][^<>,;:"\n]*?)"?\s*<\s*([A-Z0-9._%+'\-]+@[A-Z0-9.\-]+\.[A-Z]{2,24})\s*>"#,
        options: [.caseInsensitive])

    private static let postalCityRegex = try! NSRegularExpression(
        pattern: #"(?:^|[\s,])((?:[A-Z]{1,2}-)?\d{4,5})\s+([\p{L}][\p{L}'’\- ]{1,40}?)\s*(?:,|$)"#)

    /// Créé pour chaque analyse puis libéré : rien ne reste en mémoire entre deux captures.
    private static func makeDetector() -> NSDataDetector? {
        try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue
                | NSTextCheckingResult.CheckingType.link.rawValue
                | NSTextCheckingResult.CheckingType.address.rawValue)
    }

    // MARK: Analyse

    func extract(from rawText: String) -> RuleResult {
        let text = TextTools.cleanInvisible(rawText)
        var result = RuleResult()
        let segments = Self.segments(of: text)

        let detector = Self.makeDetector()
        result.emails = Self.findEmails(in: text)
        result.phones = Self.findPhones(in: segments, detector: detector)
        let (urls, socials) = Self.findLinks(in: text, emails: result.emails, detector: detector)
        result.urls = urls
        result.socials = socials
        result.address = Self.findAddress(in: segments) ?? Self.detectorAddress(in: text, detector: detector)
        Self.findIdentity(in: segments, emails: result.emails, into: &result)
        result.mailboxes = Self.findMailboxes(in: text)
        return result
    }

    // MARK: Listes d'adresses

    /// Personnes écrites « Nom <adresse> » : en-têtes d'e-mail (De, À, Cc), invitations.
    /// Une adresse n'est comptée qu'une fois ; une adresse sans nom est ignorée.
    static func findMailboxes(in text: String) -> [Mailbox] {
        let ns = text as NSString
        var seen = Set<String>()
        var out: [Mailbox] = []
        for match in mailboxRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "'\"")))
            let email = ns.substring(with: match.range(at: 2))
            guard TextTools.hasLetters(name), !name.contains("@"), seen.insert(email.lowercased()).inserted else { continue }
            out.append(Mailbox(name: name, email: email))
        }
        return out
    }

    /// « Sofia Marín » → (Sofia, Marín) ; « DUPONT Jean » → (Jean, DUPONT), le nom en
    /// majuscules étant le nom de famille.
    static func splitName(_ name: String) -> (given: String, family: String) {
        let words = name.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard words.count >= 2 else { return (words.first ?? "", "") }
        if TextTools.isAllCaps(words[0]), !TextTools.isAllCaps(words[1]) {
            return (words[1...].joined(separator: " "), words[0])
        }
        return (words[0], words[1...].joined(separator: " "))
    }

    /// Lignes de texte, découpées aussi sur les séparateurs fréquents des signatures.
    static func segments(of text: String) -> [String] {
        var out: [String] = []
        for line in text.components(separatedBy: "\n") {
            var parts = [line]
            for sep in [" | ", "|", " • ", "•", " · ", " ¦ ", " ║ "] {
                parts = parts.flatMap { $0.components(separatedBy: sep) }
            }
            for part in parts {
                let trimmed = part.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "-–—_*>")))
                if !trimmed.isEmpty { out.append(trimmed) }
            }
        }
        return out
    }

    // MARK: E-mails

    static func findEmails(in text: String) -> [String] {
        let ns = text as NSString
        var seen = Set<String>()
        var out: [String] = []
        for match in emailRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            var email = ns.substring(with: match.range).trimmingCharacters(in: CharacterSet(charactersIn: ".-'"))
            if email.lowercased().hasPrefix("mailto:") { email.removeFirst(7) }
            if seen.insert(email.lowercased()).inserted {
                out.append(email)
            }
        }
        return out
    }

    // MARK: Téléphones

    static func findPhones(in segments: [String], detector: NSDataDetector?) -> [RulePhone] {
        var out: [RulePhone] = []
        var seenTails = Set<String>()

        func add(_ raw: String, prefix: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            let digits = TextTools.digits(trimmed)
            guard (8...15).contains(digits.count) else { return }
            // Les 8 derniers chiffres suffisent à reconnaître un doublon (0612… = +33612…).
            let tail = String(digits.suffix(8))
            guard seenTails.insert(tail).inserted else { return }
            out.append(RulePhone(raw: trimmed, hint: hint(forPrefix: prefix)))
        }

        for segment in segments {
            let folded = TextTools.normalizeForMatch(segment)
            // Numéros administratifs : SIRET, TVA, RCS, IBAN…
            if ["siret", "siren", "tva", "vat", "rcs", "iban", "bic", "capital", "naf", "ape", "rib"].contains(where: { folded.contains($0) }) {
                continue
            }
            let ns = segment as NSString
            let full = NSRange(location: 0, length: ns.length)
            var found = false
            // L'indice d'étiquette se lit entre le numéro précédent et celui-ci.
            var lastEnd = 0
            func prefix(before range: NSRange) -> String {
                let start = min(lastEnd, range.location)
                defer { lastEnd = range.location + range.length }
                return ns.substring(with: NSRange(location: start, length: range.location - start))
            }
            for match in detector?.matches(in: segment, range: full) ?? [] where match.resultType == .phoneNumber {
                if let number = match.phoneNumber {
                    add(number, prefix: prefix(before: match.range))
                    found = true
                }
            }
            if !found {
                lastEnd = 0
                for match in phoneRegex.matches(in: segment, range: full) {
                    let raw = ns.substring(with: match.range)
                    // Évite les dates (12/10/2026) et les codes postaux collés.
                    if raw.contains("/") && raw.split(separator: "/").count >= 3 { continue }
                    let digits = TextTools.digits(raw)
                    let looksInternational = raw.hasPrefix("+") || raw.hasPrefix("00")
                    let looksNational = raw.hasPrefix("0") || raw.hasPrefix("(")
                    if looksInternational || looksNational || digits.count == 10 {
                        add(raw, prefix: prefix(before: match.range))
                    }
                }
            }
        }
        return out
    }

    /// Caractères d'un numéro écrit : chiffres, indicatif, séparateurs usuels.
    private static let phoneCharacters = Set("0123456789+.-() ")

    /// Écriture, dans le texte, d'un numéro proposé par l'IA. Le numéro n'est retenu que si
    /// ses 8 derniers chiffres terminent un numéro du texte ; on garde alors l'écriture du
    /// texte, jamais celle du modèle (qui peut inventer l'indicatif).
    static func writtenPhone(matching number: String, in text: String) -> String? {
        let digits = TextTools.digits(number)
        guard digits.count >= 8 else { return nil }
        let tail = digits.suffix(8)
        // Suites de caractères de numéro ; « / », lettres et retours à la ligne les séparent.
        var runs: [Substring] = []
        var start = text.startIndex
        for index in text.indices where !phoneCharacters.contains(text[index]) {
            runs.append(text[start..<index])
            start = text.index(after: index)
        }
        runs.append(text[start...])

        for run in runs {
            guard let first = run.firstIndex(where: { $0.isWholeNumber || $0 == "+" || $0 == "(" }),
                  let last = run.lastIndex(where: \.isWholeNumber), first <= last else { continue }
            let raw = String(run[first...last])
            let runDigits = TextTools.digits(raw)
            // Plus de 16 chiffres : plusieurs numéros à la suite, on ne sait pas lequel.
            guard (8...16).contains(runDigits.count), runDigits.hasSuffix(tail) else { continue }
            // Mêmes critères que l'analyse locale : écarte SIRET, TVA et autres identifiants.
            let looksLikePhone = raw.hasPrefix("+") || raw.hasPrefix("0") || raw.hasPrefix("(") || runDigits.count == 10
            if looksLikePhone { return raw }
        }
        return nil
    }

    /// Indice d'étiquette à partir du texte qui précède le numéro sur la même ligne.
    static func hint(forPrefix prefix: String) -> PhoneHint? {
        if prefix.contains("📱") { return .mobile }
        if prefix.contains("📠") { return .fax }
        if prefix.contains("☎") || prefix.contains("📞") { return .work }
        let tokens = TextTools.normalizeForMatch(prefix).split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return nil }
        let set = Set(tokens)
        if !set.isDisjoint(with: ["mobile", "mob", "portable", "port", "cell", "cellulaire", "gsm", "handy", "mobil", "cellphone", "iphone"]) { return .mobile }
        if !set.isDisjoint(with: ["fax", "telecopie", "telefax"]) { return .fax }
        if !set.isDisjoint(with: ["standard", "switchboard", "accueil", "main", "reception"]) { return .main }
        if !set.isDisjoint(with: ["domicile", "home", "perso", "personnel", "prive"]) { return .home }
        if !set.isDisjoint(with: ["tel", "telephone", "phone", "office", "bureau", "direct", "ligne", "fixe", "landline", "work"]) { return .work }
        // Abréviations d'une lettre : « M: », « T. », « F : »
        switch tokens.last ?? "" {
        case "m": return .mobile
        case "f": return .fax
        case "t", "p", "o", "d": return .work
        default: return nil
        }
    }

    // MARK: Liens

    static func findLinks(in text: String, emails: [String], detector: NSDataDetector?) -> (urls: [String], socials: [SocialEntry]) {
        let ns = text as NSString
        var urls: [String] = []
        var socials: [SocialEntry] = []
        var seen = Set<String>()
        let emailDomains = Set(emails.compactMap { $0.split(separator: "@").last.map { $0.lowercased() } })

        for match in detector?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? [] where match.resultType == .link {
            guard let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { continue }
            let written = ns.substring(with: match.range)
            guard var host = url.host()?.lowercased() else { continue }
            // Un domaine d'e-mail détecté seul (« acme-industries.example » dans l'adresse) n'est pas un site.
            if emailDomains.contains(host) && !written.lowercased().hasPrefix("http") && !written.lowercased().hasPrefix("www") {
                let isPartOfEmail = emails.contains { $0.lowercased().hasSuffix("@" + written.lowercased()) }
                if isPartOfEmail { continue }
            }
            if host.hasPrefix("www.") { host.removeFirst(4) }
            let key = TextTools.normalizedURLKey(url.absoluteString)
            guard seen.insert(key).inserted else { continue }

            if let service = socialService(forHost: host) {
                socials.append(SocialEntry(service: service, username: "", url: url.absoluteString))
                continue
            }
            // On écarte les liens de pied de mail (confidentialité, désinscription, suivi).
            let path = url.path()
            let segmentsCount = path.split(separator: "/").count
            if url.query() != nil || segmentsCount > 1 || personalDomains.contains(host) { continue }
            let display = written.lowercased().hasPrefix("http") ? written : url.absoluteString
            urls.append(display.trimmingCharacters(in: CharacterSet(charactersIn: ".,;")))
        }
        return (urls, socials)
    }

    static func socialService(forHost host: String) -> String? {
        if host.hasSuffix("linkedin.com") { return CNSocialProfileServiceLinkedIn }
        if host == "twitter.com" || host == "x.com" { return CNSocialProfileServiceTwitter }
        if host.hasSuffix("facebook.com") { return CNSocialProfileServiceFacebook }
        if host == "github.com" { return "GitHub" }
        if host.hasSuffix("instagram.com") { return "Instagram" }
        if host == "bsky.app" { return "Bluesky" }
        return nil
    }

    // MARK: Adresse

    /// Adresses européennes : « 4 place des Saisons » puis « 92400 Courbevoie ».
    static func findAddress(in segments: [String]) -> PostalEntry? {
        for (index, segment) in segments.enumerated() {
            // Une même ligne peut tout contenir, séparé par des virgules.
            let parts = segment.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            for (partIndex, part) in parts.enumerated() {
                guard let found = postalAndCity(in: part) else { continue }
                let (postal, city) = found
                var entry = PostalEntry()
                entry.postalCode = postal
                entry.city = city

                // Rue : ce qui précède sur la même ligne, sinon les lignes au-dessus.
                var streetLines: [String] = []
                let before = parts[..<partIndex].map { $0 }
                let inlineBefore = part.components(separatedBy: postal).first?.trimmingCharacters(in: .whitespaces) ?? ""
                let streetBefore = before.filter(looksLikeStreet)
                if !streetBefore.isEmpty {
                    streetLines = streetBefore
                } else if !inlineBefore.isEmpty, looksLikeStreet(inlineBefore) {
                    streetLines = [inlineBefore]
                } else {
                    var i = index - 1
                    while i >= 0, streetLines.count < 2, looksLikeStreet(segments[i]) {
                        streetLines.insert(segments[i], at: 0)
                        i -= 1
                    }
                }
                if !inlineBefore.isEmpty, !streetBefore.isEmpty, looksLikeStreet(inlineBefore) {
                    streetLines.append(inlineBefore)
                }
                // Code à 4 chiffres (Belgique, Suisse…) : seulement s'il y a une rue, sinon c'est sans doute une année.
                if postal.filter(\.isNumber).count == 4 && streetLines.isEmpty { continue }
                entry.street = streetLines.joined(separator: "\n")

                // « 75008 Paris France » sans virgule : le pays est collé à la ville.
                let cityWords = city.split(separator: " ").map(String.init)
                for count in stride(from: min(3, cityWords.count - 1), through: 1, by: -1) {
                    let tail = cityWords.suffix(count).joined(separator: " ")
                    if let code = CountryResolver.isoCode(forCountry: tail), tail.count > 2 {
                        entry.city = cityWords.dropLast(count).joined(separator: " ")
                        entry.country = tail
                        entry.isoCountryCode = code
                        break
                    }
                }
                if TextTools.isAllCaps(entry.city) { entry.city = TextTools.capitalizeName(entry.city) }

                // Pays : la partie suivante ou la ligne suivante.
                let after = parts.count > partIndex + 1 ? parts[partIndex + 1] : (index + 1 < segments.count ? segments[index + 1] : "")
                if entry.isoCountryCode.isEmpty, let code = CountryResolver.isoCode(forCountry: after) {
                    entry.country = after
                    entry.isoCountryCode = code
                }
                return entry
            }
        }
        return nil
    }

    private static func postalAndCity(in text: String) -> (String, String)? {
        // Trop de chiffres : c'est un numéro de téléphone, pas une adresse.
        if TextTools.digits(text).count > 8 { return nil }
        let ns = text as NSString
        guard let match = postalCityRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 3 else { return nil }
        let postal = ns.substring(with: match.range(at: 1))
        let city = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
        // « 2026 Paris » dans une date, « 0612 34… » dans un numéro : on écarte.
        let folded = TextTools.normalizeForMatch(city)
        if folded.isEmpty || titleWords.contains(folded) { return nil }
        if text.contains("@") || text.lowercased().contains("http") { return nil }
        return (postal, city)
    }

    static func looksLikeStreet(_ s: String) -> Bool {
        if s.contains("@") || s.lowercased().contains("http") || s.count > 80 { return false }
        let tokens = TextTools.normalizeForMatch(s).split(separator: " ").map(String.init)
        guard let first = tokens.first else { return false }
        if first.allSatisfy(\.isNumber) && first.count <= 4 && tokens.count >= 2 { return true }
        return tokens.contains { streetWords.contains($0) }
    }

    /// Repli : détecteur d'adresses du système (meilleur sur les formats américains).
    static func detectorAddress(in text: String, detector: NSDataDetector?) -> PostalEntry? {
        let ns = text as NSString
        for match in detector?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? [] where match.resultType == .address {
            guard let c = match.addressComponents else { continue }
            var entry = PostalEntry()
            entry.street = c[.street] ?? ""
            entry.city = c[.city] ?? ""
            entry.postalCode = c[.zip] ?? ""
            entry.state = c[.state] ?? ""
            entry.country = c[.country] ?? ""
            entry.isoCountryCode = CountryResolver.isoCode(forCountry: entry.country) ?? ""
            if !entry.city.isEmpty || !entry.street.isEmpty { return entry }
        }
        return nil
    }

    // MARK: Nom, poste, société

    static func findIdentity(in segments: [String], emails: [String], into result: inout RuleResult) {
        let workEmail = emails.first { !personalDomains.contains(domain(of: $0)) } ?? emails.first
        let localTokens: [String] = workEmail.map { email in
            let local = email.split(separator: "@").first.map(String.init) ?? ""
            return local.split(whereSeparator: { ".-_".contains($0) }).map { TextTools.normalizeForMatch(String($0)) }
        } ?? []

        // 1. Nom : meilleure ligne candidate.
        var best: (index: Int, score: Int, name: String, rest: String)?
        for (index, segment) in segments.enumerated() {
            let folded = TextTools.normalizeForMatch(segment)
            if closingPhrases.contains(where: { folded.hasPrefix($0) }) { continue }
            // « Jean Dupont – Directeur commercial » : le nom avant le tiret.
            var namePart = segment
            var rest = ""
            for sep in [" – ", " — ", " - ", ", "] {
                if let range = segment.range(of: sep) {
                    namePart = String(segment[..<range.lowerBound])
                    rest = String(segment[range.upperBound...])
                    break
                }
            }
            guard let score = nameScore(namePart, localTokens: localTokens) else { continue }
            // Petit bonus pour le premier candidat : les signatures commencent par le nom.
            let position = best == nil ? 1 : 0
            let total = score + position - index / 4
            if best == nil || total > best!.score {
                best = (index, total, namePart, rest)
            }
        }

        var nameIndex: Int? = nil
        if let best, best.score >= 2 {
            nameIndex = best.index
            applyName(best.name, localTokens: localTokens, into: &result)
            if !best.rest.isEmpty, isTitleLike(best.rest) {
                result.jobTitle = best.rest.trimmingCharacters(in: .whitespaces)
            }
        } else if localTokens.count >= 2, localTokens.allSatisfy({ $0.count >= 2 && $0.allSatisfy(\.isLetter) }) {
            // Repli : prenom.nom@…
            result.givenName = TextTools.capitalizeName(localTokens[0])
            result.familyName = TextTools.capitalizeName(localTokens[1...].joined(separator: " "))
        }

        // 2. Poste et service : les lignes qui suivent le nom.
        let startIndex = (nameIndex ?? -1) + 1
        for segment in segments[min(startIndex, segments.count)...].prefix(4) {
            if isDataLine(segment) { break }
            let folded = TextTools.normalizeForMatch(segment)
            let tokens = Set(folded.split(separator: " ").map(String.init))
            let hasDepartmentWord = !tokens.isDisjoint(with: departmentWords)
            let hasTitleWord = tokens.contains { titleWords.contains($0) }
            let startsAsDepartment = ["direction", "service", "departement", "department", "division", "pole"].contains { folded.hasPrefix($0) }
            if result.department.isEmpty, hasDepartmentWord, !hasTitleWord || startsAsDepartment {
                result.department = segment
                continue
            }
            if result.jobTitle.isEmpty, isTitleLike(segment) {
                // « Directeur commercial - Division Grands Comptes »
                if let range = segment.range(of: " - ") ?? segment.range(of: " – ") {
                    let first = String(segment[..<range.lowerBound])
                    let second = String(segment[range.upperBound...])
                    let secondTokens = Set(TextTools.normalizeForMatch(second).split(separator: " ").map(String.init))
                    if !secondTokens.isDisjoint(with: departmentWords) {
                        result.jobTitle = first
                        result.department = second
                        continue
                    }
                }
                result.jobTitle = segment
                continue
            }
            if result.organization.isEmpty, isCompanyLike(segment, emailDomain: workEmail.map(domain(of:))) {
                result.organization = segment
            }
        }

        // 3. Société : ligne avec forme juridique ou nom du domaine, sinon le domaine lui-même.
        if result.organization.isEmpty {
            let emailDomain = workEmail.map(domain(of:))
            for (index, segment) in segments.enumerated() where index != nameIndex {
                if isDataLine(segment) || segment.count > 60 { continue }
                if isCompanyLike(segment, emailDomain: emailDomain), !isTitleLike(segment) {
                    result.organization = segment
                    break
                }
            }
        }
        if result.organization.isEmpty, let email = workEmail {
            let d = domain(of: email)
            if !personalDomains.contains(d), let label = organizationLabel(fromDomain: d) {
                let nameTokens = Set([result.givenName, result.familyName].map(TextTools.normalizeForMatch))
                if !nameTokens.contains(TextTools.normalizeForMatch(label)) {
                    result.organization = label
                }
            }
        }
    }

    /// Score d'une ligne candidate au nom ; `nil` si ce n'en est clairement pas un.
    private static func nameScore(_ raw: String, localTokens: [String]) -> Int? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard s.count >= 3, s.count <= 45, !s.contains("@"), !s.lowercased().contains("www"), !s.lowercased().contains("http") else { return nil }
        guard s.rangeOfCharacter(from: .decimalDigits) == nil else { return nil }
        let (_, withoutTitle) = TextTools.stripHonorific(s)
        let words = withoutTitle.split(separator: " ").map(String.init)
        guard (2...4).contains(words.count) else { return nil }
        let tokens = words.map(TextTools.normalizeForMatch)
        if tokens.contains(where: { titleWords.contains($0) || companySuffixes.contains($0) || streetWords.contains($0) }) { return nil }
        if CountryResolver.isoCode(forCountry: withoutTitle) != nil { return nil }
        // Chaque mot commence par une majuscule (ou est une particule).
        let particles: Set<String> = ["de", "du", "des", "van", "von", "der", "den", "da", "di", "del", "la", "le"]
        for word in words {
            guard let first = word.first else { return nil }
            if !first.isUppercase && !particles.contains(word.lowercased()) { return nil }
        }
        var score = 2
        let overlap = tokens.filter { localTokens.contains($0) }.count
        score += overlap * 3
        if words.contains(where: { TextTools.isAllCaps($0) }) && !words.allSatisfy({ TextTools.isAllCaps($0) }) { score += 1 }
        return score
    }

    private static func applyName(_ raw: String, localTokens: [String], into result: inout RuleResult) {
        let (title, cleaned) = TextTools.stripHonorific(raw.trimmingCharacters(in: .whitespaces))
        if let title { result.namePrefix = title }
        var words = cleaned.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return }

        // « Jean DUPONT » ou « DUPONT Jean » : le mot en capitales est le nom.
        let capsIndices = words.indices.filter { TextTools.isAllCaps(words[$0]) }
        if !capsIndices.isEmpty && capsIndices.count < words.count {
            let family = capsIndices.map { words[$0] }.joined(separator: " ")
            let given = words.indices.filter { !capsIndices.contains($0) }.map { words[$0] }.joined(separator: " ")
            result.givenName = given
            result.familyName = family
            return
        }
        // « Dupont Jean » avec un e-mail jean.dupont@ : l'e-mail donne l'ordre.
        if words.count == 2, localTokens.count >= 2,
           TextTools.normalizeForMatch(words[0]) == localTokens[1], TextTools.normalizeForMatch(words[1]) == localTokens[0] {
            words.swapAt(0, 1)
        }
        if words.count == 3, words[1].hasSuffix("."), words[1].count <= 3 {
            result.givenName = words[0]
            result.middleName = words[1]
            result.familyName = words[2]
            return
        }
        result.givenName = words[0]
        result.familyName = words.dropFirst().joined(separator: " ")
    }

    static func isTitleLike(_ s: String) -> Bool {
        guard s.count <= 90, !isDataLine(s) else { return false }
        let tokens = TextTools.normalizeForMatch(s).split(separator: " ").map(String.init)
        return tokens.contains { titleWords.contains($0) }
    }

    private static func isCompanyLike(_ s: String, emailDomain: String?) -> Bool {
        guard s.count <= 60, !isDataLine(s) else { return false }
        let folded = TextTools.normalizeForMatch(s)
        let tokens = folded.split(separator: " ").map(String.init)
        guard !tokens.isEmpty, tokens.count <= 6 else { return false }
        if let last = tokens.last, companySuffixes.contains(last), tokens.count >= 2 { return true }
        if let first = tokens.first, organizationWords.contains(first), tokens.count >= 2 { return true }
        if let emailDomain, let label = organizationLabel(fromDomain: emailDomain) {
            let l = TextTools.normalizeForMatch(label)
            if l.count >= 3 && (tokens.first == l || folded.replacingOccurrences(of: " ", with: "") == l.replacingOccurrences(of: " ", with: "")) {
                return true
            }
        }
        return false
    }

    /// La ligne contient-elle des coordonnées (e-mail, numéro, lien, adresse) ?
    static func isDataLine(_ s: String) -> Bool {
        if s.contains("@") || s.lowercased().contains("www.") || s.lowercased().contains("http") { return true }
        if TextTools.digits(s).count >= 5 { return true }
        return looksLikeStreet(s) && s.rangeOfCharacter(from: .decimalDigits) != nil
    }

    static func domain(of email: String) -> String {
        email.split(separator: "@").last.map { $0.lowercased() } ?? ""
    }

    /// « mail.acme-industries.example » → « Acme Industries », « groupe-abc.fr » → « Groupe Abc ».
    /// Avant-dernière partie des suffixes nationaux en deux parties : « co.uk », « com.au », « gouv.fr ».
    static let secondLevelLabels: Set<String> = ["co", "com", "org", "net", "gouv", "gov", "ac", "edu"]

    static func organizationLabel(fromDomain domain: String) -> String? {
        var parts = domain.split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return nil }
        parts.removeLast()
        // Domaines du type « co.uk », « com.au »
        if let last = parts.last, secondLevelLabels.contains(last), parts.count >= 2 {
            parts.removeLast()
        }
        guard let label = parts.last, label.count >= 2 else { return nil }
        return label.split(separator: "-").map { TextTools.capitalizeName(String($0)) }.joined(separator: " ")
    }
}
