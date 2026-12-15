import Foundation
import Observation
import RectoExchange

/// File des fiches en attente de validation (bouton jaune, ⌘M), conservée sur le disque :
/// elle survit à l'arrêt de Recto et au redémarrage du Mac.
///
/// En mémoire, seulement un résumé de chaque fiche (titre, état) pour le panneau et la fenêtre
/// des fiches en attente : la fiche elle-même n'est relue qu'à son ouverture ou à son
/// enregistrement, puis libérée. Cent fiches en attente ne coûtent ainsi que quelques Ko.
@MainActor
@Observable
final class PendingCards {
    static let shared = PendingCards()

    /// Fiches montrées dans le panneau ; au-delà, « Tout afficher » ouvre la fenêtre.
    static let panelLimit = 5

    struct Summary: Identifiable, Equatable {
        enum State: Equatable { case queued, analyzing, ready, failed }

        let id: UUID
        /// Fiches de la capture (une par personne).
        let cardIDs: [UUID]
        /// Texte envoyé par un assistant (serveur MCP).
        let isFromMCP: Bool
        let title: String
        let organization: String
        let state: State
        /// Une des personnes est déjà dans Contacts (lors de la dernière vérification).
        let hasDuplicate: Bool
        let queuedAt: Date
        /// Texte capturé, pour reconnaître une nouvelle capture du même texte.
        let textKey: String

        init(capture: PendingCapture) {
            let titles = capture.cards.map { record -> String in
                let draft = ContactDraft()
                draft.apply(record.draft)
                return CardModel.title(of: draft)
            }
            let selected = capture.cards.first { $0.id == capture.selectedCardID } ?? capture.cards.first
            id = capture.id
            cardIDs = capture.cards.map(\.id)
            isFromMCP = capture.origin.kind == "mcp"
            // Texte pas encore analysé : sa première ligne en guise de titre.
            let firstLine = capture.sourceText.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            title = titles.count > 1 ? titles.joined(separator: ", ")
                : (titles.first ?? (firstLine.isEmpty ? L10n.t("New Contact") : firstLine))
            organization = selected?.draft.text[FieldKind.organizationName.rawValue] ?? ""
            switch capture.status {
            case .queued: state = .queued
            case .analyzing: state = .analyzing
            case .ready: state = capture.analysis.state == "failed" ? .failed : .ready
            }
            hasDuplicate = capture.cards.contains { $0.included && $0.duplicateIdentifier != nil }
            queuedAt = capture.queuedAt
            textKey = Self.textKey(capture.sourceText)
        }

        static func textKey(_ text: String) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// Fiches de la file, la plus récente d'abord.
    private(set) var summaries: [Summary] = []
    /// Fiches de la file ouvertes à l'écran : toujours sur le disque, mais pas listées.
    private(set) var openIDs: Set<UUID> = []

    /// Recto s'arrête : les fenêtres qui se ferment ne retirent rien de la file.
    @ObservationIgnored var isTerminating = false
    @ObservationIgnored private let files: PendingStore
    /// Traces des fiches d'un assistant une fois traitées (`Queue/done`, à côté de `Queue/cards`).
    @ObservationIgnored private var traces: URL { files.directory.deletingLastPathComponent().appendingPathComponent("done") }

    /// Fiches à montrer : celles qui ne sont pas ouvertes à l'écran.
    var waiting: [Summary] {
        summaries.filter { !openIDs.contains($0.id) }
    }

    init(store: PendingStore = PendingCards.defaultStore) {
        files = store
    }

    private static var defaultStore: PendingStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let bundleID = Bundle.main.bundleIdentifier ?? "com.mguyard.recto"
        return PendingStore(directory: PendingStore.directory(bundleIdentifier: bundleID, applicationSupport: support))
    }

    // MARK: Lecture

    /// Au lancement : relit la file. Renvoie les captures dont l'analyse a été interrompue
    /// par l'arrêt de Recto, à relancer.
    func load() -> [PendingCapture] {
        let captures = files.loadAll().captures
        summaries = captures.map(Summary.init(capture:)).sorted { $0.queuedAt > $1.queuedAt }
        return captures.filter { $0.status == .analyzing }
    }

    func contains(_ id: UUID) -> Bool {
        summaries.contains { $0.id == id }
    }

    func capture(for id: UUID) -> PendingCapture? {
        try? files.load(id: id)
    }

    /// Fiche de la file capturée depuis le même texte.
    func matching(text: String) -> UUID? {
        let key = Summary.textKey(text)
        guard !key.isEmpty else { return nil }
        return summaries.first { $0.textKey == key }?.id
    }

    // MARK: Écriture

    /// Écrit la capture dans la file (nouvelle fiche, ou fiche mise à jour).
    /// Renvoie `false` si l'écriture a échoué : la fiche ne doit alors pas être libérée.
    @discardableResult
    func store(_ session: CaptureSession) -> Bool {
        let queuedAt = summaries.first { $0.id == session.id }?.queuedAt ?? Date()
        let capture = PendingCapture(session: session, queuedAt: queuedAt)
        do {
            try files.save(capture)
        } catch {
            return false
        }
        let summary = Summary(capture: capture)
        if let index = summaries.firstIndex(where: { $0.id == session.id }) {
            summaries[index] = summary
        } else {
            summaries.insert(summary, at: 0)
        }
        return true
    }

    /// Capture écrite telle quelle (texte reçu d'un assistant, fiche retirée d'une capture).
    @discardableResult
    func storeCapture(_ capture: PendingCapture) -> Bool {
        do {
            try files.save(capture)
        } catch {
            return false
        }
        let summary = Summary(capture: capture)
        if let index = summaries.firstIndex(where: { $0.id == capture.id }) {
            summaries[index] = summary
        } else {
            summaries.insert(summary, at: 0)
            summaries.sort { $0.queuedAt > $1.queuedAt }
        }
        return true
    }

    /// Une fiche d'une capture enregistrée ou rejetée (demande d'un assistant) : retirée, et la
    /// capture avec elle si c'était la dernière.
    func removeCard(_ cardID: UUID, from captureID: UUID, status: CardTrace.Status, contactID: String? = nil) {
        guard var capture = capture(for: captureID),
              let card = capture.cards.first(where: { $0.id == cardID }) else { return }
        if capture.origin.kind == "mcp" {
            writeTrace(captureID: captureID, submissionID: capture.submissionID, cardID: cardID,
                       title: card.draft.nameOrCompany, status: status, contactID: contactID)
        }
        capture.cards.removeAll { $0.id == cardID }
        if capture.cards.isEmpty {
            files.delete(id: captureID)
            summaries.removeAll { $0.id == captureID }
            openIDs.remove(captureID)
        } else {
            if capture.selectedCardID == cardID { capture.selectedCardID = capture.cards.first?.id }
            storeCapture(capture)
        }
    }

    /// Fiche enregistrée ou rejetée : retirée de la file et du disque. Pour un texte d'un assistant,
    /// une trace (sans coordonnées) garde l'issue de chaque fiche 7 jours, pour `list_cards`.
    /// - Parameter saved: la capture enregistrée ; `nil` pour un rejet.
    func remove(_ id: UUID, saved: CaptureSession? = nil) {
        if let saved, saved.isFromMCP {
            // Fiches telles qu'enregistrées (l'analyse a pu en ajouter depuis la dernière écriture).
            for card in saved.cards {
                writeTrace(captureID: id, submissionID: saved.submissionID, cardID: card.id,
                           title: DraftSnapshot(card.draft).nameOrCompany,
                           status: card.savedIdentifier == nil ? .rejected : .saved, contactID: card.savedIdentifier)
            }
        } else if summaries.first(where: { $0.id == id })?.isFromMCP == true, let capture = capture(for: id) {
            for card in capture.cards {
                writeTrace(captureID: id, submissionID: capture.submissionID, cardID: card.id,
                           title: card.draft.nameOrCompany, status: .rejected, contactID: nil)
            }
        }
        files.delete(id: id)
        summaries.removeAll { $0.id == id }
        openIDs.remove(id)
    }

    /// Fiche dont le fichier n'a pas pu être relu : retirée de la liste, fichier laissé tel quel
    /// (version plus récente du format, lecture momentanément impossible).
    func forget(_ id: UUID) {
        summaries.removeAll { $0.id == id }
        openIDs.remove(id)
    }

    /// Trace d'une fiche d'un assistant : nom ou entreprise seulement, jamais une coordonnée.
    private func writeTrace(captureID: UUID, submissionID: UUID?, cardID: UUID, title: String?,
                            status: CardTrace.Status, contactID: String?) {
        let trace = CardTrace(cardID: cardID, captureID: captureID, submissionID: submissionID, status: status,
                              title: title ?? L10n.t("New Contact"), contactID: contactID)
        try? QueueFiles.write(trace, to: traces.appendingPathComponent("\(cardID.uuidString).json"))
    }

    func markOpen(_ id: UUID) {
        openIDs.insert(id)
    }

    func markClosed(_ id: UUID) {
        openIDs.remove(id)
    }
}
