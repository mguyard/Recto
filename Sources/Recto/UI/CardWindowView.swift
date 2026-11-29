import Contacts
import SwiftUI

/// Actions de la fenêtre, fournies par son contrôleur.
struct CardActions {
    var save: (_ openAfter: Bool) -> Void
    var cancel: () -> Void
    var sendToBackground: () -> Void
    var retryAI: () -> Void
    var searchLinkedIn: (CardModel) -> Void
    var acceptLinkedIn: () -> Void
    var dismissLinkedIn: () -> Void
    var recheckDuplicate: (CardModel) -> Void
}

/// Fenêtre d'une capture : une ou plusieurs fiches à vérifier puis enregistrer.
struct CardWindowView: View {
    let session: CaptureSession
    let actions: CardActions

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Bande de la barre de titre, à hauteur des boutons de la fenêtre : la fiche
                // défile en dessous, sans passer sous le bouton « Arrière-plan ».
                HStack {
                    Spacer()
                    if !session.didSave {
                        BackgroundButton(action: actions.sendToBackground)
                    }
                }
                .frame(height: 30)
                .padding(.trailing, 10)

                if session.cards.count > 1 {
                    PeopleStrip(session: session)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let card = session.selectedCard {
                    CardEditor(card: card, draft: card.draft, session: session, actions: actions)
                        .id(card.id)
                }
                Divider()
                FooterBar(session: session, actions: actions)
            }
            .animation(.smooth, value: session.cards.count)

            GlowBorder(active: session.isAnalyzing)
        }
        .frame(minWidth: 420, idealWidth: 480, minHeight: 520, idealHeight: 700)
    }
}

/// Bouton « Arrière-plan ». Dans la barre de titre, la bulle d'aide système ne s'affiche
/// pas : une bulle maison apparaît après un court survol.
private struct BackgroundButton: View {
    let action: () -> Void
    @State private var hovering = false
    @State private var showHint = false

    var body: some View {
        Button {
            showHint = false
            action()
        } label: {
            Label(L10n.t("Background"), systemImage: "menubar.arrow.up.rectangle")
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        .onHover { inside in
            hovering = inside
            guard inside else {
                showHint = false
                return
            }
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                if hovering { showHint = true }
            }
        }
        .popover(isPresented: $showHint, arrowEdge: .bottom) {
            Text(L10n.t("Hides this window while the analysis continues. Find the card in the menu bar panel; a notification tells you when it is ready."))
                .font(.callout)
                .frame(width: 260, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
        }
    }
}

// MARK: - Plusieurs personnes

private struct PeopleStrip: View {
    let session: CaptureSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.f("%lld people found", session.cards.count))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(session.cards) { card in
                        PersonChip(card: card, selected: card.id == session.selectedCard?.id) {
                            session.selectedID = card.id
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
        }
        .padding(.bottom, 6)
    }
}

private struct PersonChip: View {
    @Bindable var card: CardModel
    var selected: Bool
    var select: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: $card.included)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help(L10n.t("Include this contact when saving"))
            AvatarView(initials: card.draft.initials, seed: card.draft.fullName, logo: nil, analyzing: false, size: 24)
            Text(card.title)
                .font(.callout.weight(selected ? .semibold : .regular))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule().fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05))
        )
        .opacity(card.included ? 1 : 0.55)
        .contentShape(Capsule())
        .onTapGesture(perform: select)
    }
}

// MARK: - Éditeur d'une fiche

private struct CardEditor: View {
    @Bindable var card: CardModel
    @Bindable var draft: ContactDraft
    let session: CaptureSession
    let actions: CardActions
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                CardHeader(card: card, session: session, actions: actions)

                if let suggestion = session.linkedInSuggestion {
                    LinkedInBanner(url: suggestion, accept: actions.acceptLinkedIn, dismiss: actions.dismissLinkedIn)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let duplicate = card.duplicate {
                    DuplicateBanner(card: card, duplicate: duplicate)
                }

                if card.saveMode == .update, let duplicate = card.duplicate {
                    ChangesSection(card: card, existing: duplicate.contact)
                }

                ForEach(FieldSection.allCases) { section in
                    let kinds = visibleKinds(in: section)
                    if !kinds.isEmpty {
                        FormSection(title: section.title) {
                            ForEach(kinds) { kind in
                                FieldEditor(kind: kind, card: card, draft: draft, analyzing: session.isAnalyzing)
                            }
                        }
                    }
                }

                AddFieldMenu(card: card, draft: draft, visible: Set(FieldSection.allCases.flatMap(visibleKinds)))

                if !session.sourceText.isEmpty {
                    SourceTextView(text: session.sourceText, origin: session.origin)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, session.cards.count > 1 ? 10 : 8)
            .padding(.bottom, 18)
            .animation(.smooth, value: session.linkedInSuggestion)
        }
        .scrollIndicators(.automatic)
    }

    private func visibleKinds(in section: FieldSection) -> [FieldKind] {
        FieldKind.allCases.filter { kind in
            kind.section == section
                && (settings.template.contains(kind) || draft.hasValue(kind) || draft.addedFields.contains(kind))
        }
    }
}

// MARK: - En-tête

private struct CardHeader: View {
    @Bindable var card: CardModel
    let session: CaptureSession
    let actions: CardActions

    var body: some View {
        VStack(spacing: 8) {
            AvatarView(
                initials: card.draft.initials,
                seed: card.draft.fullName,
                logo: card.useLogo ? card.logoData : nil,
                analyzing: session.isAnalyzing
            )

            Group {
                if card.draft.fullName.isEmpty && session.isAnalyzing {
                    ShimmerBar(widthFraction: 1).frame(width: 170, height: 22)
                } else {
                    Text(card.draft.fullName.isEmpty ? card.title : card.draft.fullName)
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)
                }
            }
            .animation(.smooth, value: card.draft.fullName)

            let subtitle = [card.draft.value(.jobTitle), card.draft.value(.organizationName)]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }

            StatusPill(state: session.aiState, origin: session.origin, retry: actions.retryAI)
                .padding(.top, 2)

            HStack(spacing: 8) {
                Button {
                    actions.searchLinkedIn(card)
                } label: {
                    Label(L10n.t("Search on LinkedIn"), systemImage: "magnifyingglass")
                }
                .help(L10n.t("Opens a LinkedIn search. Copy the profile address (⌘L then ⌘C) and Recto will offer to add it."))
                .disabled(card.draft.fullName.isEmpty)

                if card.logoState == .loading {
                    ProgressView().controlSize(.small)
                } else if card.logoState == .found {
                    Toggle(L10n.t("Company logo as photo"), isOn: $card.useLogo)
                        .toggleStyle(.button)
                }
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StatusPill: View {
    let state: AIState
    let origin: CaptureOrigin
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: state == .running)
                Text(text)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassEffect(.regular.tint(tint.opacity(0.25)), in: .capsule)

            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if case .failed = state {
                Button(action: retry) {
                    Label(L10n.t("Try Again"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(.glass)
                .controlSize(.small)
                .help(L10n.t("Runs Apple Intelligence again. Fields you edited are kept."))
            }
        }
        .animation(.smooth, value: state)
    }

    private var symbol: String {
        switch state {
        case .running: return "sparkles"
        case .done: return "checkmark.seal.fill"
        case .unavailable, .disabled: return "bolt.horizontal"
        case .failed: return "exclamationmark.triangle"
        case .imported: return "person.crop.rectangle.stack"
        case .idle: return origin.symbol
        }
    }

    private var text: String {
        switch state {
        case .running: return L10n.t("Analyzing with Apple Intelligence…")
        case .done(let seconds): return L10n.f("Analyzed in %.1f s", seconds)
        case .unavailable, .disabled, .failed: return L10n.t("Local analysis")
        case .imported: return L10n.t("Imported from vCard")
        case .idle: return L10n.t("Manual entry")
        }
    }

    private var detail: String? {
        switch state {
        case .unavailable(let reason): return reason
        case .failed(let reason): return reason
        default: return nil
        }
    }

    private var tint: Color {
        switch state {
        case .running: return .purple
        case .done: return .green
        case .failed: return .orange
        default: return .gray
        }
    }
}

// MARK: - Bandeaux

private struct LinkedInBanner: View {
    let url: String
    let accept: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "link.badge.plus")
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

private struct DuplicateBanner: View {
    @Bindable var card: CardModel
    let duplicate: DuplicateMatch

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "person.2.fill")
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
private struct ChangesSection: View {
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
                                HStack(spacing: 6) {
                                    Text(old).strikethrough().foregroundStyle(.secondary)
                                    Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.tertiary)
                                    Text(change.newValue)
                                }
                                .lineLimit(2)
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
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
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
                // Ancienne valeur au-dessus, nouvelle en dessous : chacune sur toute la largeur,
                // sans être coupée (une adresse tient rarement sur une demi-ligne).
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                        replacedValue(target)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                        Text(change.newValue)
                            .fontWeight(.medium)
                            .fixedSize(horizontal: false, vertical: true)
                    }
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

    /// Valeur supprimée, barrée en rouge ; un menu permet d'en choisir une autre s'il y en a plusieurs.
    @ViewBuilder
    private func replacedValue(_ target: ExistingValue) -> some View {
        let label = Text(target.text)
            .strikethrough()
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
        if change.existing.count > 1 {
            Menu {
                ForEach(change.existing) { value in
                    Button("\(value.title) · \(value.text)") {
                        card.mergeChoices[entryID] = .replace(value.id)
                    }
                }
            } label: {
                label
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(L10n.t("Choose the value to replace"))
        } else {
            label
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

// MARK: - Sections et texte source

struct FormSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
                .padding(.leading, 4)
            VStack(spacing: 7) {
                content
            }
            .padding(12)
            .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        }
    }
}

private struct SourceTextView: View {
    let text: String
    let origin: CaptureOrigin
    @State var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            Text(text)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        } label: {
            Label {
                if let source = origin.sourceName {
                    Text(L10n.f("Analyzed text · %@", source))
                } else {
                    Text(L10n.t("Analyzed text"))
                }
            } icon: {
                Image(systemName: origin.symbol)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Barre du bas : destination et enregistrement

private struct FooterBar: View {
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
        if count > 1 { return L10n.f("Save %lld contacts", count) }
        if session.selectedCard?.saveMode == .update && session.selectedCard?.duplicate != nil { return L10n.t("Update") }
        return L10n.t("Save")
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
