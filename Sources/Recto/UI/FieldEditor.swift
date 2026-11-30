import Contacts
import SwiftUI

private let labelWidth: CGFloat = 104

/// Ligne « étiquette | champ | accessoire », alignée comme dans Contacts.
private struct Row<Label: View, Field: View, Accessory: View>: View {
    @ViewBuilder var label: Label
    @ViewBuilder var field: Field
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            label
                .frame(width: labelWidth, alignment: .trailing)
            field
                .frame(maxWidth: .infinity, alignment: .leading)
            accessory
                .frame(width: 22)
        }
    }
}

private struct RowTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

/// Menu d'étiquette (« mobile », « travail »…).
private struct LabelMenu: View {
    @Binding var selection: String
    let options: [String]
    let display: (String) -> String

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button(display(option)) { selection = option }
            }
        } label: {
            Text(display(selection))
                .font(.callout)
                .lineLimit(1)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .fixedSize()
    }
}

private struct RemoveButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill")
                .foregroundStyle(.red.opacity(0.75))
        }
        .buttonStyle(.plain)
        .help(L10n.t("Remove"))
        .accessibilityLabel(L10n.t("Remove"))
    }
}

private struct AddEntryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: labelWidth, height: 1)
            Button(action: action) {
                Label(title, systemImage: "plus.circle")
                    .font(.callout)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.tint)
            Spacer()
        }
    }
}

// MARK: - Éditeur d'un champ

struct FieldEditor: View {
    let kind: FieldKind
    @Bindable var card: CardModel
    @Bindable var draft: ContactDraft
    let analyzing: Bool

    var body: some View {
        switch kind {
        case .phones: phones
        case .emails: labeledList(\.emails, kind: .emails, options: Labels.email, placeholder: L10n.t("name@company.com"))
        case .urls: labeledList(\.urls, kind: .urls, options: Labels.url, placeholder: "www.example.com")
        case .relations: labeledList(\.relations, kind: .relations, options: Labels.relation, placeholder: L10n.t("Name"))
        case .addresses: addresses
        case .socialProfiles: socialProfiles
        case .instantMessages: messaging
        case .dates: dates
        case .birthday: birthday
        default: textField
        }
    }

    // MARK: Champ texte simple

    private var textField: some View {
        Row {
            RowTitle(text: kind.title)
        } field: {
            StyledField(
                placeholder: kind.title,
                text: Binding(
                    get: { draft.value(kind) },
                    set: { draft.text[kind] = $0; card.markEdited(kind) }
                ),
                pending: analyzing && card.pending.contains(kind),
                flash: card.flash.contains(kind)
            )
        } accessory: {
            if draft.addedFields.contains(kind) && !draft.hasValue(kind) && !AppSettings.shared.template.contains(kind) {
                RemoveButton { draft.addedFields.remove(kind) }
            }
        }
    }

    // MARK: Téléphones

    private var phones: some View {
        VStack(spacing: 7) {
            ForEach(draft.phones) { entry in
                let binding = entryBinding(\.phones, entry.id, kind: .phones)
                Row {
                    LabelMenu(selection: binding.label, options: Labels.phone, display: Labels.display)
                } field: {
                    StyledField(
                        placeholder: "+33 6 12 34 56 78",
                        text: Binding(
                            get: { binding.wrappedValue.value },
                            set: { newValue in
                                var updated = binding.wrappedValue
                                updated.value = newValue
                                updated.original = nil
                                updated.region = nil
                                binding.wrappedValue = updated
                            }
                        ),
                        flash: card.flash.contains(.phones)
                    )
                    .overlay(alignment: .trailing) {
                        if let region = entry.region {
                            Text(CountryResolver.flag(for: region))
                                .help(CountryResolver.localizedName(for: region))
                                .padding(.trailing, 8)
                        }
                    }
                } accessory: {
                    RemoveButton { remove(\.phones, entry.id, kind: .phones) }
                }
            }
            AddEntryButton(title: L10n.t("Add phone")) { add(.phones) }
        }
    }

    // MARK: Listes étiquetées (e-mails, sites, proches)

    private func labeledList(_ keyPath: ReferenceWritableKeyPath<ContactDraft, [LabeledEntry]>, kind: FieldKind, options: [String], placeholder: String) -> some View {
        VStack(spacing: 7) {
            ForEach(draft[keyPath: keyPath]) { entry in
                let binding = entryBinding(keyPath, entry.id, kind: kind)
                Row {
                    LabelMenu(selection: binding.label, options: options, display: Labels.display)
                } field: {
                    StyledField(placeholder: placeholder, text: binding.value, flash: card.flash.contains(kind))
                } accessory: {
                    RemoveButton { remove(keyPath, entry.id, kind: kind) }
                }
            }
            AddEntryButton(title: addTitle(for: kind)) { add(kind) }
        }
    }

    private func addTitle(for kind: FieldKind) -> String {
        switch kind {
        case .emails: return L10n.t("Add email")
        case .urls: return L10n.t("Add website")
        case .relations: return L10n.t("Add related name")
        default: return L10n.t("Add")
        }
    }

    // MARK: Adresses

    private var addresses: some View {
        VStack(spacing: 10) {
            ForEach(draft.addresses) { entry in
                let binding = entryBinding(\.addresses, entry.id, kind: .addresses)
                Row {
                    LabelMenu(selection: binding.label, options: Labels.address, display: Labels.display)
                } field: {
                    VStack(spacing: 6) {
                        StyledField(placeholder: L10n.t("Street"), text: binding.street, flash: card.flash.contains(.addresses), multiline: true)
                        HStack(spacing: 6) {
                            StyledField(placeholder: L10n.t("Postal code"), text: binding.postalCode, flash: card.flash.contains(.addresses))
                                .frame(width: 104)
                            StyledField(placeholder: L10n.t("City"), text: binding.city, flash: card.flash.contains(.addresses))
                        }
                        HStack(spacing: 6) {
                            StyledField(placeholder: L10n.t("Region"), text: binding.state, flash: card.flash.contains(.addresses))
                                .frame(width: 104)
                            StyledField(
                                placeholder: L10n.t("Country"),
                                text: Binding(
                                    get: { binding.wrappedValue.country },
                                    set: { newValue in
                                        var updated = binding.wrappedValue
                                        updated.country = newValue
                                        updated.isoCountryCode = CountryResolver.isoCode(forCountry: newValue) ?? ""
                                        binding.wrappedValue = updated
                                    }
                                ),
                                flash: card.flash.contains(.addresses)
                            )
                            .overlay(alignment: .trailing) {
                                if !entry.isoCountryCode.isEmpty {
                                    Text(CountryResolver.flag(for: entry.isoCountryCode)).padding(.trailing, 8)
                                }
                            }
                        }
                    }
                } accessory: {
                    RemoveButton { remove(\.addresses, entry.id, kind: .addresses) }
                }
            }
            AddEntryButton(title: L10n.t("Add address")) { add(.addresses) }
        }
    }

    // MARK: Réseaux sociaux et messageries

    private var socialProfiles: some View {
        VStack(spacing: 7) {
            ForEach(draft.socialProfiles) { entry in
                let binding = entryBinding(\.socialProfiles, entry.id, kind: .socialProfiles)
                Row {
                    LabelMenu(selection: binding.service, options: Labels.socialServices, display: Labels.displaySocial)
                } field: {
                    StyledField(placeholder: L10n.t("Profile URL or username"), text: binding.displayValue, flash: card.flash.contains(.socialProfiles))
                } accessory: {
                    RemoveButton { remove(\.socialProfiles, entry.id, kind: .socialProfiles) }
                }
            }
            AddEntryButton(title: L10n.t("Add profile")) { add(.socialProfiles) }
        }
    }

    private var messaging: some View {
        VStack(spacing: 7) {
            ForEach(draft.instantMessages) { entry in
                let binding = entryBinding(\.instantMessages, entry.id, kind: .instantMessages)
                Row {
                    LabelMenu(selection: binding.service, options: Labels.messagingServices, display: Labels.displayMessaging)
                } field: {
                    StyledField(placeholder: L10n.t("Username"), text: binding.username)
                } accessory: {
                    RemoveButton { remove(\.instantMessages, entry.id, kind: .instantMessages) }
                }
            }
            AddEntryButton(title: L10n.t("Add messaging account")) { add(.instantMessages) }
        }
    }

    // MARK: Dates

    private var dates: some View {
        VStack(spacing: 7) {
            ForEach(draft.dates) { entry in
                let binding = entryBinding(\.dates, entry.id, kind: .dates)
                Row {
                    LabelMenu(selection: binding.label, options: Labels.date, display: Labels.display)
                } field: {
                    DatePicker("", selection: binding.date, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.field)
                } accessory: {
                    RemoveButton { remove(\.dates, entry.id, kind: .dates) }
                }
            }
            AddEntryButton(title: L10n.t("Add date")) { add(.dates) }
        }
    }

    private var birthday: some View {
        Row {
            RowTitle(text: FieldKind.birthday.title)
        } field: {
            if draft.birthday == nil {
                Button(L10n.t("Set birthday")) {
                    draft.birthday = Calendar.current.date(from: DateComponents(year: 1980, month: 1, day: 1))
                    card.markEdited(.birthday)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
            } else {
                DatePicker("", selection: Binding(
                    get: { draft.birthday ?? Date() },
                    set: { draft.birthday = $0; card.markEdited(.birthday) }
                ), displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.field)
            }
        } accessory: {
            if draft.birthday != nil {
                RemoveButton { draft.birthday = nil }
            }
        }
    }

    // MARK: Outils

    /// Liaison vers une entrée d'une liste ; toute modification marque le champ comme
    /// retouché, pour que l'analyse ne l'écrase plus.
    private func entryBinding<T: Identifiable>(
        _ keyPath: ReferenceWritableKeyPath<ContactDraft, [T]>, _ id: T.ID, kind: FieldKind
    ) -> Binding<T> where T.ID == UUID {
        let draft = self.draft
        let card = self.card
        let fallback = draft[keyPath: keyPath].first(where: { $0.id == id })!
        return Binding(
            get: { draft[keyPath: keyPath].first { $0.id == id } ?? fallback },
            set: { newValue in
                guard let index = draft[keyPath: keyPath].firstIndex(where: { $0.id == id }) else { return }
                draft[keyPath: keyPath][index] = newValue
                card.markEdited(kind)
            }
        )
    }

    private func remove<T: Identifiable>(_ keyPath: ReferenceWritableKeyPath<ContactDraft, [T]>, _ id: T.ID, kind: FieldKind) where T.ID == UUID {
        withAnimation(.smooth) {
            draft[keyPath: keyPath].removeAll { $0.id == id }
        }
        card.markEdited(kind)
    }

    private func add(_ kind: FieldKind) {
        withAnimation(.smooth) {
            draft.addEntry(for: kind)
        }
        card.markEdited(kind)
    }
}

// MARK: - Ajout d'un champ

struct AddFieldMenu: View {
    @Bindable var card: CardModel
    @Bindable var draft: ContactDraft
    let visible: Set<FieldKind>

    var body: some View {
        Menu {
            ForEach(FieldSection.allCases) { section in
                let kinds = FieldKind.allCases.filter { $0.section == section && ($0.isMultiValue || !visible.contains($0)) }
                if !kinds.isEmpty {
                    Section(section.title) {
                        ForEach(kinds) { kind in
                            Button(kind.title) {
                                withAnimation(.smooth) {
                                    if kind == .birthday {
                                        draft.addedFields.insert(.birthday)
                                    } else {
                                        draft.addEntry(for: kind)
                                    }
                                }
                                if kind.isMultiValue { card.markEdited(kind) }
                            }
                        }
                    }
                }
            }
        } label: {
            Label(L10n.t("Add Field"), systemImage: "plus.circle")
        }
        .menuStyle(.button)
        .buttonStyle(.glass)
        .fixedSize()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
