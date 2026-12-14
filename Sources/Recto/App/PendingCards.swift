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
        enum State: Equatable { case analyzing, ready, failed }

        let id: UUID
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
            title = titles.count > 1 ? titles.joined(separator: ", ") : (titles.first ?? L10n.t("New Contact"))
            organization = selected?.draft.text[FieldKind.organizationName.rawValue] ?? ""
            if capture.status == .analyzing {
                state = .analyzing
            } else {
                state = capture.analysis.state == "failed" ? .failed : .ready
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

    /// Fiche enregistrée ou rejetée : retirée de la file et du disque.
    func remove(_ id: UUID) {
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

    func markOpen(_ id: UUID) {
        openIDs.insert(id)
    }

    func markClosed(_ id: UUID) {
        openIDs.remove(id)
    }
}
