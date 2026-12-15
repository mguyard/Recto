import Contacts
import Foundation

/// Fiche réelle d'un contact. Contacts réunit les fiches liées d'une même personne, une par
/// compte (iCloud, Exchange…), en un seul contact « unifié » : c'est lui que renvoient les
/// recherches. Son identifiant ne désigne aucune fiche réelle ; l'app Contacts ne le connaît pas,
/// et une modification doit viser une fiche réelle, avec ses propres valeurs.
struct LinkedCard {
    let contact: CNContact
    /// Compte de la fiche (identifiant d'`AccountInfo`), vide s'il est introuvable.
    let accountID: String
    let isExchange: Bool
    /// La fiche contient la valeur qui a fait repérer le doublon (e-mail, numéro, nom).
    let containsMatch: Bool

    var identifier: String { contact.identifier }
}

/// Choix de la fiche à compléter parmi les fiches liées d'une personne (logique pure, testée).
enum LinkedCardPicker {
    struct Candidate: Equatable {
        let accountID: String
        let isExchange: Bool
        let containsMatch: Bool
    }

    /// Dans l'ordre : la fiche qui contient la valeur reconnue ; à égalité, celle du compte de
    /// la fiche dans Recto ; sinon la première que macOS laisse modifier directement (les fiches
    /// Exchange ont toutes une note, leur mise à jour passe par l'app Contacts) ; sinon la première.
    static func pick(_ candidates: [Candidate], preferredAccount: String) -> Int? {
        let matching = candidates.indices.filter { candidates[$0].containsMatch }
        let pool = matching.isEmpty ? Array(candidates.indices) : matching
        guard pool.count > 1 else { return pool.first }
        if !preferredAccount.isEmpty, let index = pool.first(where: { candidates[$0].accountID == preferredAccount }) {
            return index
        }
        return pool.first { !candidates[$0].isExchange } ?? pool.first
    }
}
