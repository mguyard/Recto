import SwiftUI

/// Vue réunie (nettoyage des doublons) : toutes les valeurs des fiches de la personne et du
/// texte analysé, avec leur provenance. La fiche gardée reçoit exactement ce qui est coché ;
/// un champ simple aux valeurs différentes se choisit dans un menu.
struct UnifiedSection: View {
    @Bindable var card: CardModel
    @ObservedObject private var contacts = ContactsService.shared

    var body: some View {
        let sources = card.unifiedSources(accountName: contacts.accountName)
        let fields = UnifiedCard.fields(sources)
        let keptAccount = card.saveMode == .update ? card.updateTarget?.accountID ?? "" : card.accountID
        VStack(alignment: .leading, spacing: 6) {
            FormSection(title: L10n.f("Combined card · what stays in %@", contacts.accountName(keptAccount))) {
                ForEach(fields) { field in
                    UnifiedFieldRow(card: card, field: field)
                }
            }
            footnote
        }
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(L10n.t("What is unchecked disappears with the other cards. Notes can't be carried over: Apple keeps them from apps."),
                  systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(card.cardsToRemove, id: \.identifier) { other in
                Button(L10n.f("Open the %@ card in Contacts", contacts.accountName(other.accountID))) {
                    contacts.openInContacts(other.identifier)
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
        .padding(.horizontal, 6)
    }
}

/// Un champ de la vue réunie : une case par valeur (listes), ou une case et un menu (champ simple).
private struct UnifiedFieldRow: View {
    @Bindable var card: CardModel
    let field: UnifiedCard.Field

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(field.kind.title)
                .font(.caption)
                .foregroundStyle(.secondary)
            if field.kind.isMultiValue {
                ForEach(field.values) { value in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Toggle("", isOn: included(value.id)).toggleStyle(.checkbox).labelsHidden()
                        ValueText(value: value)
                            .opacity(card.unifiedChoices.excluded.contains(value.id) ? 0.5 : 1)
                    }
                }
            } else {
                singleValue
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var singleValue: some View {
        let chosen = UnifiedCard.chosen(field, choices: card.unifiedChoices, preferredSource: CardModel.signatureSource)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Toggle("", isOn: included(field.id)).toggleStyle(.checkbox).labelsHidden()
            Group {
                if field.values.count > 1 {
                    Picker("", selection: pickBinding(default: chosen?.id)) {
                        ForEach(field.values) { value in
                            Text(verbatim: "\(value.text) — \(value.sources.joined(separator: ", "))").tag(value.id)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                } else if let chosen {
                    ValueText(value: chosen)
                }
            }
            .opacity(card.unifiedChoices.excluded.contains(field.id) ? 0.5 : 1)
        }
    }

    private func included(_ key: String) -> Binding<Bool> {
        Binding(
            get: { !card.unifiedChoices.excluded.contains(key) },
            set: { include in
                if include { card.unifiedChoices.excluded.remove(key) } else { card.unifiedChoices.excluded.insert(key) }
                card.recordDuplicateDecision()
            }
        )
    }

    private func pickBinding(default chosen: String?) -> Binding<String> {
        Binding(
            get: { card.unifiedChoices.picked[field.id] ?? chosen ?? "" },
            set: { key in
                card.unifiedChoices.picked[field.id] = key
                card.recordDuplicateDecision()
            }
        )
    }
}

/// Une valeur, son étiquette et ses provenances.
private struct ValueText: View {
    let value: UnifiedCard.Value

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value.text).fixedSize(horizontal: false, vertical: true)
            if let detail = value.detail {
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            ForEach(value.sources, id: \.self) { source in
                Text(source)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: .capsule)
            }
        }
    }
}
