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
                }
                Spacer()
                Button(L10n.t("Show")) {
                    ContactsService.shared.openInContacts(duplicate.identifier)
                }
                .buttonStyle(.borderless)
            }
            Picker("", selection: $card.saveMode) {
                Text(L10n.t("Update existing card")).tag(SaveMode.update)
                Text(L10n.t("Create a new card")).tag(SaveMode.create)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(12)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Fusion détaillée : chaque modification de la fiche existante peut être décochée.
struct ChangesSection: View {
    @Bindable var card: CardModel
    let existing: CNContact

    var body: some View {
        let changes = MergePlanner.changes(from: card.draft, to: existing)
        FormSection(title: L10n.t("Changes to apply")) {
            if changes.isEmpty {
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
            }
        )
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
            }
        )
    }
}
