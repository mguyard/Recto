import AppKit
import Contacts
import SwiftUI

// Nettoyage des doublons (Réglages › Contacts) : une fois la fiche d'une personne enregistrée
// depuis sa fenêtre, ses autres fiches (autres comptes, fiches liées ou même e-mail ou numéro)
// sont supprimées, d'office ou après confirmation. Jamais pour « Tout approuver », l'assistant
// ou Raccourcis : seul `save(_:openAfter:)` y fait appel.
extension AppController {
    /// Autres fiches d'une personne enregistrée, à supprimer.
    struct Removal {
        let name: String
        let cards: [LinkedCard]
    }

    /// Fiche telle que la vue réunie la donne : la fiche gardée (ou une nouvelle) avec exactement
    /// les valeurs cochées ; sans photo, celle d'une des autres fiches de la personne.
    func unifiedContact(of card: CardModel) -> CNMutableContact {
        let sources = card.unifiedSources(accountName: contacts.accountName)
        let base = card.saveMode == .update ? card.updateTarget?.contact.mutableCopy() as? CNMutableContact : nil
        let contact = base ?? CNMutableContact()
        UnifiedCard.apply(sources, choices: card.unifiedChoices, preferredSource: CardModel.signatureSource, to: contact)
        if ContactsService.photoData(of: contact) == nil,
           let photo = card.cardsToRemove.lazy.compactMap({ ContactsService.photoData(of: $0.contact) }).first {
            contact.imageData = photo
        }
        return contact
    }

    /// Une des fiches de la personne a changé dans Contacts depuis sa lecture (fiche gardée ou à
    /// supprimer) : la fiche réunie montrée à l'utilisateur ne correspond plus.
    func personCardsChanged(_ card: CardModel) -> Bool {
        var cards = card.cardsToRemove
        if card.saveMode == .update, let kept = card.updateTarget { cards.append(kept) }
        return cards.contains { linked in
            guard let current = contacts.snapshot(linked.identifier) else { return true }
            // Empreinte tolérante : la synchronisation Exchange retire étiquettes et dates sans que
            // personne n'ait touché à la fiche.
            return ContactsService.fingerprint(current) != ContactsService.fingerprint(linked.contact)
        }
    }

    /// Supprime les autres fiches, d'office ou si l'utilisateur confirme. Chaque suppression
    /// rejoint l'enregistrement annulable : « Annuler » recrée les fiches.
    func removeOtherCards(_ removals: [Removal], into outcome: inout SaveOutcome) {
        guard settings.duplicateCleanup == .automatic || confirmRemoval(removals) else { return }
        for removal in removals {
            for card in removal.cards {
                let label = L10n.f("%1$@ card of %2$@", contacts.accountName(card.accountID), Self.displayName(of: card.contact, or: removal.name))
                do {
                    outcome.undoEntries.append(try contacts.delete(card, name: removal.name))
                    outcome.removed.append(label)
                } catch {
                    outcome.removalFailures.append("\(label) : \(error.localizedDescription)")
                }
            }
        }
    }

    /// Nom inscrit sur la fiche elle-même (il peut différer de celui de la fiche enregistrée).
    static func displayName(of contact: CNContact, or fallback: String) -> String {
        let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
        return name.isEmpty ? (contact.organizationName.isEmpty ? fallback : contact.organizationName) : name
    }

    /// Lignes ajoutées au message d'enregistrement : fiches supprimées, ou pas.
    func cleanupSummary(_ outcome: SaveOutcome) -> String {
        var lines: [String] = []
        if outcome.removed.count == 1 {
            lines.append(L10n.f("%@ deleted", outcome.removed[0]))
        } else if outcome.removed.count > 1 {
            lines.append(L10n.f("%lld cards deleted in other accounts", outcome.removed.count))
        }
        if !outcome.removalFailures.isEmpty {
            lines.append(L10n.f("Not deleted: %@", outcome.removalFailures.joined(separator: ", ")))
        }
        return lines.map { "\n" + $0 }.joined()
    }

    /// Mode « Demander » : les fiches à supprimer, chacune avec un bouton pour l'ouvrir dans
    /// Contacts. Garder est le choix par défaut (Entrée).
    private func confirmRemoval(_ removals: [Removal]) -> Bool {
        let rows = removals.flatMap { removal in
            removal.cards.map { RemovalRow(card: $0, account: contacts.accountName($0.accountID), name: Self.displayName(of: $0.contact, or: removal.name)) }
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        if rows.count == 1 {
            alert.messageText = L10n.f("Delete the %1$@ card of %2$@?", rows[0].account, rows[0].name)
        } else {
            alert.messageText = L10n.f("Delete %lld cards in other accounts?", rows.count)
        }
        alert.informativeText = rows.count == 1
            ? L10n.t("The contact is saved with the values you kept. This card will be deleted from every device that uses its account. Its note, if it has one, is lost: Recto can't read it. Undo, in Recto's menu, creates it again without its note.")
            : L10n.t("The contact is saved with the values you kept. These cards will be deleted from every device that uses their account. Their notes, if they have any, are lost: Recto can't read them. Undo, in Recto's menu, creates them again without their notes.")
        let list = NSHostingView(rootView: RemovalList(rows: rows))
        list.frame.size = list.fittingSize
        alert.accessoryView = list
        alert.addButton(withTitle: L10n.t("Don't Delete"))
        alert.addButton(withTitle: L10n.t("Delete")).hasDestructiveAction = true
        NSApp.activate()
        return alert.runModal() == .alertSecondButtonReturn
    }
}

/// Une fiche à supprimer, dans la confirmation.
struct RemovalRow: Identifiable {
    let card: LinkedCard
    let account: String
    let name: String
    var id: String { card.identifier }

    /// Premier numéro ou e-mail de la fiche, pour la reconnaître.
    var detail: String {
        let contact = card.contact
        return contact.phoneNumbers.first?.value.stringValue ?? (contact.emailAddresses.first?.value as String?) ?? ""
    }
}

/// Liste des fiches à supprimer, sous le texte de la confirmation.
private struct RemovalList: View {
    let rows: [RemovalRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows) { row in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: "\(row.account) — \(row.name)")
                            .font(.callout.weight(.medium))
                        if !row.detail.isEmpty {
                            Text(verbatim: row.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    Button(L10n.t("Open in Contacts")) {
                        ContactsService.shared.openInContacts(row.card.identifier)
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(.vertical, 4)
        .frame(width: 280, alignment: .leading)
    }
}
