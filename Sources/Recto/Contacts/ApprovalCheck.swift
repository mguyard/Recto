import Foundation

/// Une fiche en attente peut-elle être enregistrée sans être rouverte ?
/// (« Tout approuver » dans la fenêtre des fiches en attente.)
///
/// Logique pure : l'appelant revérifie le doublon dans Contacts juste avant (la fiche a pu
/// changer depuis l'analyse) et passe le résultat.
enum ApprovalCheck {
    enum Verdict: Equatable {
        case approvable
        /// La personne est déjà dans Contacts et l'utilisateur n'a pas choisi quoi faire.
        case duplicateUnresolved
        /// Le doublon trouvé n'est plus celui que l'utilisateur avait tranché.
        case newDuplicate
        /// La fiche à mettre à jour a changé (ou disparu) depuis le choix de fusion.
        case existingContactChanged
    }

    /// - Parameters:
    ///   - currentDuplicateID: doublon trouvé à l'instant, s'il y en a un.
    ///   - currentFingerprint: empreinte actuelle de ce doublon.
    ///   - decision: doublon tranché par l'utilisateur dans la fiche.
    ///   - saveMode: mode d'enregistrement de la fiche.
    static func verdict(
        currentDuplicateID: String?, currentFingerprint: String?,
        decision: DuplicateDecision?, saveMode: SaveMode
    ) -> Verdict {
        guard let currentDuplicateID else {
            // Plus de doublon : on crée la fiche, sauf si l'utilisateur avait choisi de mettre
            // à jour une fiche qui a disparu ou ne correspond plus.
            return decision != nil && saveMode == .update ? .existingContactChanged : .approvable
        }
        guard let decision else { return .duplicateUnresolved }
        guard decision.contactID == currentDuplicateID else { return .newDuplicate }
        // Créer une nouvelle fiche ne touche pas à l'existante : ses changements n'importent pas.
        if saveMode == .update && decision.fingerprint != currentFingerprint {
            return .existingContactChanged
        }
        return .approvable
    }
}
