import Contacts
import Foundation
import Observation

/// D'où vient le texte analysé. Sert à l'icône de la fiche et à la date « Ajouté depuis… ».
enum CaptureOrigin {
    case selection(app: String?)
    case service(app: String?)
    case clipboard
    case screenCapture
    case camera
    case file(name: String)
    case vCard
    /// Action de l'app Raccourcis.
    case shortcut
    /// Texte envoyé par un assistant (serveur MCP), avec la provenance qu'il a indiquée.
    case mcp(source: String?)
    case manual

    /// Nom de la source, pour l'étiquette « Ajouté depuis %@ ».
    var sourceName: String? {
        switch self {
        case .selection(let app), .service(let app): return app
        case .clipboard: return L10n.t("Clipboard")
        case .screenCapture: return L10n.t("Screen capture")
        case .camera: return "iPhone"
        case .file(let name): return name
        case .vCard: return "vCard"
        case .shortcut: return L10n.t("Shortcuts")
        case .mcp(let source): return source ?? "MCP"
        case .manual: return nil
        }
    }

    var symbol: String {
        switch self {
        case .selection, .service: return "text.cursor"
        case .clipboard: return "doc.on.clipboard"
        case .screenCapture: return "viewfinder"
        case .camera: return "iphone"
        case .file, .vCard: return "doc"
        case .shortcut: return "square.stack.3d.up"
        case .mcp: return "point.3.connected.trianglepath.dotted"
        case .manual: return "square.and.pencil"
        }
    }
}

enum AIState: Equatable {
    case idle
    case running
    case done(TimeInterval)
    case unavailable(String)
    case failed(String)
    case disabled
    case imported
}

enum SaveMode: String, Hashable {
    case create, update
}

/// Doublon tranché : la fiche Contacts concernée et son empreinte au moment du choix.
struct DuplicateDecision: Equatable {
    let contactID: String
    let fingerprint: String
}

enum LogoState: Equatable {
    case idle, loading, found, none
}

/// Une fiche de la capture (une capture peut contenir plusieurs personnes).
@MainActor
@Observable
final class CardModel: Identifiable {
    let id: UUID
    let draft = ContactDraft()

    /// `id` fourni pour une fiche relue depuis la file d'attente.
    init(id: UUID = UUID()) {
        self.id = id
    }

    /// Champs modifiés à la main : l'analyse n'y touche plus.
    var edited: Set<FieldKind> = []
    /// Champs que l'IA est en train de chercher (animation d'attente).
    var pending: Set<FieldKind> = []
    /// Champs tout juste remplis (bref surlignage).
    var flash: Set<FieldKind> = []

    /// Inclure cette fiche lors de l'enregistrement (captures à plusieurs personnes).
    var included = true

    var duplicate: DuplicateMatch?
    var saveMode: SaveMode = .create
    /// Dernier choix proposé par l'analyse : tant que `saveMode` lui est égal, l'utilisateur
    /// n'a rien changé et la proposition peut suivre l'analyse.
    var suggestedSaveMode: SaveMode = .create
    var excludedFields: Set<FieldKind> = []
    var excludedEntries: Set<UUID> = []
    /// Ajouter ou remplacer, pour chaque nouvelle valeur multiple (choix explicites seulement).
    var mergeChoices: [UUID: MergeChoice] = [:]
    /// Doublon tranché par l'utilisateur (mode d'enregistrement ou fusion choisis à la main).
    /// Seule une décision explicite compte : la proposition de l'analyse n'en est pas une.
    var duplicateDecision: DuplicateDecision?

    var accountID: String = ""
    var groupID: String? = nil
    /// Personne présente dans plusieurs comptes : compte dont la fiche liée est mise à jour,
    /// choisi par l'utilisateur. `nil` : choix par défaut (`DuplicateMatch.defaultCard`).
    var updateAccountID: String? = nil

    /// Fiche réelle complétée en mode `update` : celle du compte choisi, sinon celle par défaut.
    var updateTarget: LinkedCard? {
        guard let duplicate else { return nil }
        return duplicate.card(inAccount: updateAccountID) ?? duplicate.defaultCard(preferredAccount: accountID)
    }

    /// Nettoyage des doublons : la fiche est créée dans un autre compte pour y réunir la
    /// personne (compte choisi dans le menu Compte), et non pour quelqu'un d'autre.
    var movesPerson = false
    /// Vue réunie : valeurs décochées et valeurs retenues des champs simples.
    var unifiedChoices = UnifiedCard.Choices()

    /// Autres fiches de la personne, supprimées après l'enregistrement (Réglages › Contacts).
    /// Vide si le réglage les garde, si le doublon ne tient qu'au nom (un homonyme serait
    /// supprimé), ou si la fiche est enregistrée comme une autre personne.
    var cardsToRemove: [LinkedCard] {
        guard AppSettings.shared.duplicateCleanup != .keep, let duplicate, duplicate.reason != .name else { return [] }
        // Compte introuvable : l'annulation ne saurait pas où recréer la fiche, elle est gardée.
        let known = duplicate.personCards.filter { !$0.accountID.isEmpty }
        switch saveMode {
        case .update:
            guard let kept = updateTarget else { return [] }
            return known.filter { $0.identifier != kept.identifier }
        case .create:
            // Déplacement : seulement tant que Recto tient le doublon pour la même personne.
            return movesPerson && suggestedSaveMode == .update ? known : []
        }
    }

    /// Choix faits dans la fiche réunie (ou déplacement) : seul l'enregistrement depuis la
    /// fenêtre de la fiche les applique, jamais « Tout approuver » ni l'assistant.
    var usesCombinedChoices: Bool { movesPerson || unifiedChoices != UnifiedCard.Choices() }

    /// La fiche montre la vue réunie de toutes les fiches de la personne.
    var unifiesCards: Bool { !cardsToRemove.isEmpty }

    /// Provenance des valeurs du texte analysé, dans la vue réunie.
    static var signatureSource: String { L10n.t("Signature") }

    /// Sources de la vue réunie : la fiche gardée (mise à jour) d'abord, puis les fiches à
    /// supprimer, puis le texte analysé. `accountName` : nom affiché d'un compte.
    func unifiedSources(accountName: (String) -> String) -> [UnifiedCard.Source] {
        var sources: [UnifiedCard.Source] = []
        if saveMode == .update, let kept = updateTarget {
            sources.append(UnifiedCard.Source(name: accountName(kept.accountID), contact: kept.contact))
        }
        for card in cardsToRemove {
            sources.append(UnifiedCard.Source(name: accountName(card.accountID), contact: card.contact))
        }
        let analyzed = CNMutableContact()
        // Ce que l'utilisateur a déjà écarté de la fiche reste écarté.
        draft.filtered(excludingFields: excludedFields, entries: excludedEntries).write(to: analyzed, merge: false)
        sources.append(UnifiedCard.Source(name: Self.signatureSource, contact: analyzed))
        return sources
    }

    /// Fiche existante à laquelle la fiche est comparée et qu'elle complète : la fiche réelle,
    /// sinon (fiches liées illisibles) le contact tel que Contacts le présente.
    var existingContact: CNContact? {
        updateTarget?.contact ?? duplicate?.contact
    }

    var logoData: Data? = nil
    var logoState: LogoState = .idle
    /// Domaine sur lequel le logo a été cherché (affiché sous le logo).
    var logoDomain: String? = nil
    /// Logo comme photo d'une nouvelle fiche, ou d'une fiche existante sans photo.
    var useLogo = true
    /// Remplacer la photo d'une fiche existante par le logo : jamais par défaut.
    var replacePhoto = false

    /// Photo de la fiche existante, quand c'est elle que Recto met à jour.
    var existingPhoto: Data? {
        guard saveMode == .update, let existing = existingContact else { return nil }
        return existing.thumbnailImageData ?? ContactsService.photoData(of: existing)
    }

    /// Le logo sera-t-il enregistré comme photo ?
    var appliesLogo: Bool {
        guard logoData != nil else { return false }
        return existingPhoto == nil ? useLogo : replacePhoto
    }

    /// Image de l'en-tête : celle que la fiche aura une fois enregistrée.
    var headerPhoto: Data? {
        appliesLogo ? logoData : existingPhoto
    }

    var savedIdentifier: String? = nil

    /// À appeler quand l'utilisateur choisit le sort du doublon : mettre à jour ou créer,
    /// valeurs à fusionner. L'empreinte de la fiche existante permet de voir plus tard
    /// si elle a changé depuis cette décision.
    func recordDuplicateDecision() {
        guard let duplicate else { return }
        duplicateDecision = DuplicateDecision(
            contactID: duplicate.identifier, fingerprint: ContactFingerprint.of(duplicate.contact)
        )
    }

    func markEdited(_ kind: FieldKind) {
        edited.insert(kind)
        pending.remove(kind)
    }

    func flashField(_ kind: FieldKind) {
        flash.insert(kind)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            self?.flash.remove(kind)
        }
    }

    var title: String {
        Self.title(of: draft)
    }

    /// Nom, sinon entreprise, sinon premier e-mail.
    nonisolated static func title(of draft: ContactDraft) -> String {
        let name = draft.fullName
        if !name.isEmpty { return name }
        let org = draft.value(.organizationName)
        if !org.isEmpty { return org }
        return draft.emails.first?.value ?? L10n.t("New Contact")
    }
}

/// Une capture : le texte source et les fiches qui en sont tirées.
@MainActor
@Observable
final class CaptureSession: Identifiable {
    let id: UUID
    let sourceText: String
    let origin: CaptureOrigin
    let startedAt: Date
    /// Demande MCP d'où vient le texte (`submit_signatures`).
    var submissionID: UUID?

    var cards: [CardModel] = []
    var selectedID: UUID? = nil
    var aiState: AIState = .idle

    /// Lien LinkedIn repéré dans le presse-papiers, proposé à l'ajout.
    var linkedInSuggestion: String? = nil
    var isSaving = false
    var didSave = false
    var errorMessage: String? = nil

    /// `id` et `startedAt` fournis pour une capture relue depuis la file d'attente.
    init(id: UUID = UUID(), sourceText: String, origin: CaptureOrigin, startedAt: Date = Date()) {
        self.id = id
        self.sourceText = sourceText
        self.origin = origin
        self.startedAt = startedAt
    }

    var selectedCard: CardModel? {
        cards.first { $0.id == selectedID } ?? cards.first
    }

    var isAnalyzing: Bool { aiState == .running }

    /// Texte envoyé par un assistant (serveur MCP).
    var isFromMCP: Bool {
        if case .mcp = origin { return true }
        return false
    }

    /// Nom de la capture : fiches en attente, notifications.
    var title: String {
        guard cards.count > 1 else { return selectedCard?.title ?? L10n.t("New Contact") }
        return cards.map(\.title).joined(separator: ", ")
    }

    var includedCards: [CardModel] {
        cards.filter { $0.included && $0.draft.isSavable }
    }
}
