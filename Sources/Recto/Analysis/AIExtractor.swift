import Foundation
import FoundationModels

// MARK: - Schéma de sortie

/// Ce que le modèle Apple doit produire. L'ordre des propriétés est l'ordre de
/// génération : les noms arrivent en premier, ce qui rend l'animation vivante.
@Generable
struct AIExtraction {
    @Guide(description: "Every distinct person whose own contact details appear in the text, in order of appearance. Usually exactly one.", .maximumCount(6))
    var people: [AIPerson]
}

@Generable
struct AIPerson {
    @Guide(description: "First name exactly as written, without honorifics such as M., Mme, Mr or Dr. Empty if absent.")
    var givenName: String
    @Guide(description: "Last name exactly as written. Words written in capitals like DUPONT are usually the last name. Empty if absent.")
    var familyName: String
    @Guide(description: "Job title or role exactly as written, for example Directeur commercial or Senior Engineer. Empty if absent.")
    var jobTitle: String
    @Guide(description: "Department, team or division exactly as written. Empty if absent.")
    var department: String
    @Guide(description: "Company or organization name exactly as written. Empty if absent.")
    var organization: String
    @Guide(description: "This person's email addresses exactly as written.", .maximumCount(3))
    var emails: [String]
    @Guide(description: "This person's phone numbers exactly as written.", .maximumCount(4))
    var phones: [AIPhone]
    @Guide(description: "Street part of the postal address (building, number, street), exactly as written. Empty if absent.")
    var street: String
    @Guide(description: "Postal code exactly as written. Empty if absent.")
    var postalCode: String
    @Guide(description: "City exactly as written. Empty if absent.")
    var city: String
    @Guide(description: "Country exactly as written. Empty if the text does not name a country.")
    var country: String
}

@Generable
struct AIPhone {
    @Guide(description: "The phone number exactly as written.")
    var number: String
    @Guide(description: "Kind of line.", .anyOf(["mobile", "work", "main", "fax", "home", "other"]))
    var kind: String
}

extension AIPerson.PartiallyGenerated {
    /// Valeurs détachées du modèle, pour la fusion (AIMerge).
    var values: AIPersonValues {
        AIPersonValues(
            givenName: givenName, familyName: familyName, jobTitle: jobTitle,
            department: department, organization: organization, emails: emails,
            phones: phones?.map { AIPhoneValues(number: $0.number, kind: $0.kind) },
            street: street, postalCode: postalCode, city: city, country: country
        )
    }
}

// MARK: - Extraction

enum AIAvailability: Equatable {
    case available
    case unavailable(String)
}

@MainActor
enum AIExtractor {
    static var availability: AIAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case .unavailable(.deviceNotEligible):
            return .unavailable(L10n.t("This Mac doesn't support Apple Intelligence."))
        case .unavailable(.appleIntelligenceNotEnabled):
            return .unavailable(L10n.t("Apple Intelligence is turned off in System Settings."))
        case .unavailable(.modelNotReady):
            return .unavailable(L10n.t("The Apple Intelligence model is still downloading."))
        case .unavailable(_):
            return .unavailable(L10n.t("Apple Intelligence is unavailable."))
        }
    }

    static let instructions = """
    You extract contact details from text a user selected: usually an email signature, \
    a business card, a list of attendees or a web page. The text may be in any language.
    Rules:
    - Copy every value exactly as it appears in the text. Never invent, translate, \
    reformat or complete a value. Leave a field empty when the text does not contain it.
    - Only list people whose own contact details appear. Ignore greetings, disclaimers \
    and people who are merely mentioned.
    - Assign each email address and phone number to the person it belongs to.
    - List each person only once, then stop.
    - jobTitle is the role, department the team or division, organization the company.
    """

    /// Prépare une session : le modèle commence à se charger pendant l'analyse locale.
    static func makeSession() -> LanguageModelSession {
        let session = LanguageModelSession(instructions: instructions)
        session.prewarm()
        return session
    }

    /// Lance l'extraction en flux : `onUpdate` reçoit les résultats partiels au fil de l'eau.
    /// - Returns: le dernier état reçu (complet si la génération est allée au bout).
    static func extract(
        text: String,
        session: LanguageModelSession,
        onUpdate: (AIExtraction.PartiallyGenerated) -> Void
    ) async throws -> AIExtraction.PartiallyGenerated? {
        let prompt = "Text:\n\"\"\"\n\(trimmed(text))\n\"\"\""
        let stream = session.streamResponse(
            to: prompt,
            generating: AIExtraction.self,
            options: GenerationOptions(samplingMode: .greedy)
        )
        var last: AIExtraction.PartiallyGenerated?
        #if DEBUG
        // Mesure : attente du premier résultat (chargement, lecture du texte) puis génération.
        let start = ContinuousClock.now
        var firstSnapshot: Duration?
        defer {
            let total = ContinuousClock.now - start
            print("[Recto IA] \(text.count) caractères · premier résultat : \(firstSnapshot.map { "\($0)" } ?? "aucun") · total : \(total)")
        }
        #endif
        for try await snapshot in stream {
            try Task.checkCancellation()
            #if DEBUG
            if firstSnapshot == nil { firstSnapshot = ContinuousClock.now - start }
            #endif
            // Le modèle réécrit parfois la même personne en boucle jusqu'au maximum :
            // on arrête la génération dès la première répétition.
            if let people = snapshot.content.people, isRepeating(people) {
                #if DEBUG
                print("[Recto IA] répétition détectée, génération arrêtée")
                #endif
                break
            }
            last = snapshot.content
            onUpdate(snapshot.content)
        }
        // Annulé (délai dépassé) : le flux s'arrête sans erreur et le dernier état est
        // coupé en plein champ (« place des Lumi »). On le signale au lieu de le renvoyer.
        try Task.checkCancellation()
        return last
    }

    /// La dernière personne reprend-elle une personne déjà listée ? On ne juge qu'une fois
    /// son nom terminé, c'est-à-dire quand le champ suivant (le poste) a commencé.
    static func isRepeating(_ people: [AIPerson.PartiallyGenerated]) -> Bool {
        guard people.count > 1, let last = people.last, last.jobTitle != nil else { return false }
        let key = identityKey(last)
        return !key.isEmpty && people.dropLast().contains { identityKey($0) == key }
    }

    /// Clé d'identité d'une personne (prénom et nom normalisés) ; vide si aucun nom.
    static func identityKey(_ person: AIPerson.PartiallyGenerated) -> String {
        let given = TextTools.normalizeForMatch(person.givenName ?? "")
        let family = TextTools.normalizeForMatch(person.familyName ?? "")
        return given.isEmpty && family.isEmpty ? "" : given + "|" + family
    }

    /// Le modèle embarqué a une fenêtre de contexte limitée : on garde la partie utile.
    static func trimmed(_ text: String, limit: Int = 2400) -> String {
        guard text.count > limit else { return text }
        // On centre la fenêtre sur la première adresse e-mail, en général dans la signature.
        if let at = text.firstIndex(of: "@") {
            let offset = text.distance(from: text.startIndex, to: at)
            let start = max(0, offset - limit / 2)
            let startIndex = text.index(text.startIndex, offsetBy: start)
            let endIndex = text.index(startIndex, offsetBy: limit, limitedBy: text.endIndex) ?? text.endIndex
            return String(text[startIndex..<endIndex])
        }
        return String(text.prefix(limit))
    }
}
