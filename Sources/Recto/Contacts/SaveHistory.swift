import Contacts
import Observation

/// Un enregistrement dans Contacts, gardé pour pouvoir l'annuler.
struct SaveRecord {
    struct Entry {
        let identifier: String
        let name: String
        /// Fiche avant l'enregistrement ; `nil` pour un contact créé (l'annuler le supprime).
        let before: CNContact?
        /// Fiche juste après l'enregistrement : si elle a changé depuis dans Contacts,
        /// l'annulation n'y touche pas (elle effacerait ces modifications).
        let after: CNContact
        /// Autre fiche de la personne supprimée par le nettoyage des doublons : son compte.
        /// L'annulation la recrée là, d'après `before`.
        var deletedFromAccount: String? = nil
    }

    let entries: [Entry]

    var title: String {
        entries.count == 1 ? entries[0].name : L10n.f("%lld contacts", entries.count)
    }
}

/// Dernier enregistrement, annulable jusqu'au suivant ou à la fermeture de Recto.
/// Gardé en mémoire uniquement : rien n'est écrit sur le disque.
@MainActor
@Observable
final class SaveHistory {
    static let shared = SaveHistory()

    private(set) var last: SaveRecord?

    private init() {}

    func record(_ record: SaveRecord) {
        last = record
    }

    func clear() {
        last = nil
    }

    /// Fiches supprimées depuis l'enregistrement (dans l'app Contacts, par exemple) : il n'y a
    /// plus rien à annuler. Vérifié à l'ouverture du panneau, car macOS ne signale pas à Recto
    /// les suppressions faites dans une autre app.
    func dropIfDeleted() {
        // Une fiche supprimée par le nettoyage n'existe plus, normalement : elle ne compte pas.
        guard let last, !last.entries.contains(where: {
            $0.deletedFromAccount == nil && ContactsService.shared.snapshot($0.identifier) != nil
        }) else { return }
        self.last = nil
    }
}
