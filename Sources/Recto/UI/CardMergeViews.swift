import Contacts
import SwiftUI

// Bandeaux de la fiche (LinkedIn, doublon) et liste des modifications à appliquer
// à une fiche existante. Extrait de CardWindowView.swift.

// MARK: - Bandeaux

struct LinkedInBanner: View {
    let url: String
    let accept: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "link.badge.plus")
                .accessibilityHidden(true)
                .font(.title3)
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("LinkedIn profile copied"))
                    .font(.callout.weight(.semibold))
                Text(TextTools.normalizedURLKey(url))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button(L10n.t("Ignore"), action: dismiss)
                .buttonStyle(.borderless)
            Button(L10n.t("Add"), action: accept)
                .buttonStyle(.glassProminent)
        }
        .padding(12)
        .background(Color.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct DuplicateBanner: View {
    @Bindable var card: CardModel
    let duplicate: DuplicateMatch

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "person.2.fill")
                    .accessibilityHidden(true)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Already in your contacts"))
                        .font(.callout.weight(.semibold))
                    Text(verbatim: "\(duplicate.displayName) — \(duplicate.detail)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if duplicate.isLinked {
                        Text(L10n.f("Linked cards in %@", linkedAccounts))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(L10n.t("Show")) {
                    ContactsService.shared.openInContacts(duplicate.identifier)
                }
                .buttonStyle(.borderless)
            }
            Picker("", selection: Binding(
                get: { card.saveMode },
                set: { mode in
                    card.saveMode = mode
                    // « Créer une nouvelle fiche » choisi ici : une autre personne, rien à nettoyer.
                    card.movesPerson = false
                    card.recordDuplicateDecision()
                }
            )) {
                Text(L10n.t("Update existing card")).tag(SaveMode.update)
                Text(L10n.t("Create a new card")).tag(SaveMode.create)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if !card.cardsToRemove.isEmpty {
                Divider()
                Label(cleanupText, systemImage: "trash")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// Nettoyage des doublons : ce qui arrivera aux autres fiches après l'enregistrement.
    private var cleanupText: String {
        var accounts: [String] = []
        for other in card.cardsToRemove {
            let name = ContactsService.shared.accountName(other.accountID)
            if !accounts.contains(name) { accounts.append(name) }
        }
        let list = ListFormatter.localizedString(byJoining: accounts)
        let single = card.cardsToRemove.count == 1
        if AppSettings.shared.duplicateCleanup == .automatic {
            return single ? L10n.f("After saving, Recto deletes the card in %@.", list)
                : L10n.f("After saving, Recto deletes the cards in %@.", list)
        }
        return single ? L10n.f("After saving, Recto offers to delete the card in %@.", list)
            : L10n.f("After saving, Recto offers to delete the cards in %@.", list)
    }

    /// Comptes des fiches liées : « iCloud et Exchange ».
    private var linkedAccounts: String {
        var names: [String] = []
        for card in duplicate.cards {
            let name = ContactsService.shared.account(withID: card.accountID)?.name ?? L10n.t("Contacts")
            if !names.contains(name) { names.append(name) }
        }
        return ListFormatter.localizedString(byJoining: names)
    }
}

/// Fusion détaillée : chaque modification de la fiche existante peut être décochée.
struct ChangesSection: View {
    @Bindable var card: CardModel
    let existing: CNContact

    var body: some View {
        let changes = MergePlanner.changes(from: card.draft, to: existing)
        // Le logo remplit une fiche sans photo ; une photo existante n'est remplacée que sur demande.
        let photoLogo = card.existingPhoto == nil || card.replacePhoto ? card.logoData : nil
        FormSection(title: L10n.t("Changes to apply")) {
            if changes.isEmpty && photoLogo == nil {
                Text(L10n.t("Nothing new compared to the existing card."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(changes) { change in
                    let included = binding(for: change)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        // Case à part : le libellé contient des contrôles (Ajouter/Remplacer).
                        Toggle("", isOn: included)
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                        VStack(alignment: .leading, spacing: 4) {
                            Text(change.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let old = change.oldValue {
                                ReplacementRows(newValue: change.newValue) {
                                    RemovedText(text: old)
                                }
                            } else if let entryID = change.entryID, !change.existing.isEmpty {
                                EntryMergeChoice(card: card, change: change, entryID: entryID)
                                    .disabled(!included.wrappedValue)
                            } else {
                                AddedValue(text: change.newValue)
                            }
                        }
                        .opacity(included.wrappedValue ? 1 : 0.5)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let photoLogo {
                    PhotoChangeRow(card: card, logo: photoLogo)
                }
            }
        }
    }

    private func binding(for change: ChangeItem) -> Binding<Bool> {
        Binding(
            get: {
                switch change.target {
                case .field(let kind): return !card.excludedFields.contains(kind)
                case .entry(let id): return !card.excludedEntries.contains(id)
                }
            },
            set: { include in
                switch change.target {
                case .field(let kind):
                    if include { card.excludedFields.remove(kind) } else { card.excludedFields.insert(kind) }
                case .entry(let id):
                    if include { card.excludedEntries.remove(id) } else { card.excludedEntries.insert(id) }
                }
                card.recordDuplicateDecision()
            }
        )
    }
}

/// Logo de l'entreprise comme photo de la fiche existante : ajouté si elle n'en a pas,
/// sinon à la place de sa photo (décocher la case rétablit la photo d'origine).
private struct PhotoChangeRow: View {
    @Bindable var card: CardModel
    let logo: Data

    var body: some View {
        let existing = card.existingPhoto
        let included = existing == nil ? $card.useLogo : $card.replacePhoto
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Toggle("", isOn: included)
                .toggleStyle(.checkbox)
                .labelsHidden()
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t("Photo"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    if let existing {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                            .accessibilityLabel(L10n.t("Replaced value"))
                        PhotoThumbnail(data: existing)
                            .opacity(0.75)
                            .accessibilityLabel(L10n.t("Current photo"))
                        Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                        .accessibilityLabel(L10n.t("New value"))
                    PhotoThumbnail(data: logo)
                        .accessibilityLabel(L10n.t("Company logo"))
                    VStack(alignment: .leading, spacing: 1) {
                        if existing == nil {
                            Text(L10n.t("Company logo")).fontWeight(.medium)
                        }
                        if let domain = card.logoDomain {
                            Text(L10n.f("Found on %@", domain))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .opacity(included.wrappedValue ? 1 : 0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Vignette ronde d'une photo de contact.
private struct PhotoThumbnail: View {
    let data: Data

    var body: some View {
        Group {
            if let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(Circle())
    }
}

/// Nouvelle valeur ajoutée à la fiche existante.
private struct AddedValue: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                .accessibilityLabel(L10n.t("New value"))
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Valeur remplacée au-dessus, nouvelle valeur en dessous : chacune sur toute la largeur
/// et renvoyée à la ligne si besoin (une adresse tient rarement sur une demi-ligne).
private struct ReplacementRows<Old: View>: View {
    let newValue: String
    @ViewBuilder var old: Old

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                    .accessibilityLabel(L10n.t("Replaced value"))
                old
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                    .accessibilityLabel(L10n.t("New value"))
                Text(newValue)
                    .fontWeight(.medium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Valeur supprimée, barrée en rouge, renvoyée à la ligne si elle dépasse.
private struct RemovedText: View {
    let text: String

    var body: some View {
        Text(text)
            .strikethrough()
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// La fiche a déjà des valeurs de ce type : la nouvelle s'ajoute ou en remplace une.
/// Le résultat est toujours écrit en clair pour qu'il n'y ait pas d'ambiguïté.
private struct EntryMergeChoice: View {
    @Bindable var card: CardModel
    let change: ChangeItem
    let entryID: UUID

    var body: some View {
        let choice = change.choice(in: card.mergeChoices)
        VStack(alignment: .leading, spacing: 6) {
            Picker("", selection: replaceBinding) {
                Text(L10n.t("Add")).tag(false)
                Text(L10n.t("Replace")).tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            if case .replace(let targetID) = choice, let target = change.existing.first(where: { $0.id == targetID }) {
                ReplacementRows(newValue: change.newValue) {
                    replacedValue(target)
                }
            } else {
                AddedValue(text: change.newValue)
                Text(L10n.f("Kept on the card: %@", change.existing.map(\.text).joined(separator: " · ")))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Valeur supprimée ; s'il y en a plusieurs, un petit menu à côté permet d'en choisir une autre.
    /// Le texte reste hors du menu : un libellé de menu ne passe jamais à la ligne, et
    /// une adresse longue élargissait alors toute la fiche au-delà de la fenêtre.
    private func replacedValue(_ target: ExistingValue) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            RemovedText(text: target.text)
            if change.existing.count > 1 {
                Menu {
                    ForEach(change.existing) { value in
                        Button("\(value.title) · \(value.text)") {
                            card.mergeChoices[entryID] = .replace(value.id)
                            card.recordDuplicateDecision()
                        }
                    }
                } label: {
                    Image(systemName: "chevron.up.chevron.down")
                        .accessibilityLabel(L10n.t("Choose the value to replace"))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L10n.t("Choose the value to replace"))
            }
        }
    }

    private var replaceBinding: Binding<Bool> {
        Binding(
            get: {
                if case .replace = change.choice(in: card.mergeChoices) { return true }
                return false
            },
            set: { replace in
                card.mergeChoices[entryID] = replace
                    ? .replace(change.defaultReplacement ?? change.existing[0].id)
                    : .add
                card.recordDuplicateDecision()
            }
        )
    }
}
