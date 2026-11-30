import Contacts
import SwiftUI

// Barre du bas de la fiche : compte, groupe et enregistrement. Extrait de CardWindowView.swift.

// MARK: - Barre du bas : destination et enregistrement

struct FooterBar: View {
    let session: CaptureSession
    let actions: CardActions
    @ObservedObject var contacts = ContactsService.shared
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        VStack(spacing: 10) {
            if let error = session.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let card = session.selectedCard {
                if card.saveMode == .update && card.duplicate != nil && session.cards.count == 1 {
                    Label(L10n.t("The existing card will be updated in its own account."), systemImage: "arrow.triangle.merge")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    DestinationPicker(session: session, card: card)
                }
            }
            HStack {
                Spacer()
                Button(L10n.t("Cancel"), action: actions.cancel)
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.glass)
                Button {
                    actions.save(true)
                } label: {
                    Image(systemName: "arrow.up.forward.app")
                }
                .buttonStyle(.glass)
                .help(L10n.t("Save and open in Contacts (⌘↩)"))
                .accessibilityLabel(L10n.t("Save and open in Contacts"))
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!canSave)
                Button {
                    actions.save(false)
                } label: {
                    if session.isSaving {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(saveTitle)
                    }
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut("s", modifiers: .command)
                .help(session.isAnalyzing ? L10n.t("Apple Intelligence is still analyzing: some fields may still change.") : "")
                .disabled(!canSave)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var canSave: Bool {
        !session.isSaving && !session.didSave && !session.includedCards.isEmpty
    }

    private var saveTitle: String {
        let count = session.includedCards.count
        let isUpdate = session.selectedCard?.saveMode == .update && session.selectedCard?.duplicate != nil
        // Pendant l'analyse, l'enregistrement reste possible (les valeurs affichées sont
        // déjà vérifiées), mais le titre rappelle que des champs peuvent encore changer.
        if session.isAnalyzing {
            if count > 1 { return L10n.f("Save %lld contacts now", count) }
            return isUpdate ? L10n.t("Update Now") : L10n.t("Save Now")
        }
        if count > 1 { return L10n.f("Save %lld contacts", count) }
        return isUpdate ? L10n.t("Update") : L10n.t("Save")
    }
}

/// Compte et groupe de destination, appliqués à toutes les fiches de la capture.
private struct DestinationPicker: View {
    let session: CaptureSession
    @Bindable var card: CardModel
    @ObservedObject var contacts = ContactsService.shared

    var body: some View {
        let account = contacts.account(withID: card.accountID)
        let groups = contacts.groups(inAccount: card.accountID)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if contacts.isAuthorized {
                    Picker(selection: accountBinding) {
                        ForEach(contacts.accounts) { account in
                            Label { Text(account.name) } icon: { AccountIcon(account: account) }.tag(account.id)
                        }
                    } label: {
                        Label(L10n.t("Account"), systemImage: "tray.full")
                    }
                    // Pas de taille fixe : les menus se partagent la largeur de la fenêtre
                    // au lieu de la faire déborder (pied de fenêtre à plusieurs fiches).

                    Picker(selection: groupBinding) {
                        Text(L10n.t("No group")).tag(String?.none)
                        ForEach(groups) { group in
                            Text(group.name).tag(String?.some(group.id))
                        }
                    } label: {
                        Label(L10n.t("Group"), systemImage: "folder")
                    }
                    .disabled(!(account?.supportsGroups ?? false) || groups.isEmpty)
                } else {
                    Button(L10n.t("Allow access to Contacts…")) {
                        Task { await contacts.requestAccess() }
                    }
                }
                Spacer(minLength: 0)
            }
            .font(.callout)
            if let account, !account.supportsGroups {
                Text(L10n.t("Exchange accounts don't support groups on macOS."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if account != nil && groups.isEmpty {
                Text(L10n.t("No groups in this account. Create them in the Contacts app."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var accountBinding: Binding<String> {
        Binding(
            get: { card.accountID },
            set: { newValue in
                for card in session.cards {
                    card.accountID = newValue
                    card.groupID = AppSettings.shared.defaultGroups[newValue]
                }
            }
        )
    }

    private var groupBinding: Binding<String?> {
        Binding(
            get: { card.groupID },
            set: { newValue in
                for card in session.cards { card.groupID = newValue }
            }
        )
    }
}
