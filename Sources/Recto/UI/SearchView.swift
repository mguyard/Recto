import AppKit
import Contacts
import Observation
import SwiftUI

struct SearchActions {
    var analyzeSelection: () -> Void
    var captureArea: () -> Void
    var scanWithIPhone: () -> Void
    var analyzeClipboard: () -> Void
    var newCard: () -> Void
    var openSettings: () -> Void
    /// Réglages › À propos (annonce d'une nouvelle version).
    var openAbout: () -> Void
    var reopenCard: (UUID) -> Void
    var close: () -> Void
}

/// Panneau de la barre des menus : actions de capture et recherche dans les contacts.
struct SearchView: View {
    @Bindable var model: ContactSearchModel
    let actions: SearchActions
    @ObservedObject var contacts = ContactsService.shared
    @State private var menu: PanelMenu?
    private let background = BackgroundCards.shared
    private let history = SaveHistory.shared
    private let updates = UpdateChecker.shared
    /// Repère du panneau, pour placer le menu « … » sous son bouton.
    /// Constante, lue aussi depuis la mesure de géométrie (hors du fil principal).
    nonisolated static let panelSpace = "searchPanel"

    init(model: ContactSearchModel, actions: SearchActions) {
        self.model = model
        self.actions = actions
    }

    var body: some View {
        VStack(spacing: 0) {
            // Marges plus larges que le reste : les angles arrondis du panneau
            // rapprochent visuellement les boutons des bords.
            captureBar
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

            if !background.sessions.isEmpty {
                BackgroundSection(sessions: background.sessions, reopen: actions.reopenCard)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }

            if let record = history.last {
                LastSaveRow(record: record) { AppController.shared.undoLastSave() }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                SearchField(text: $model.query, placeholder: L10n.t("Search contacts"), onMove: move, onSubmit: openSelected, onEscape: closeMenu)
                    .onChange(of: model.query) { _, _ in model.filter() }
                if model.isLoading { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)

            resultsList
                .frame(height: 300)

            if let release = updates.available {
                Button(action: actions.openAbout) {
                    HStack(spacing: 10) {
                        AppTile(symbol: "arrow.down", colors: TilePalette.indigo, size: 22)
                        Text(L10n.f("Recto %@ is available", release.displayVersion)).font(.callout.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color(rgb: 0x6B5CF6).opacity(0.2), in: .rect(cornerRadius: 12))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 10)
            }

            Divider()
            HStack {
                Text(L10n.t("Drop text, an image or a vCard on the menu bar icon"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(verbatim: "Recto \(UpdateChecker.currentDisplayVersion)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
                Button {
                    actions.openSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.borderless)
                .help(L10n.t("Settings…"))
                .accessibilityLabel(L10n.t("Settings…"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(width: 420)
        .coordinateSpace(.named(Self.panelSpace))
        .overlay {
            if let menu {
                PanelMenuView(menu: menu) { self.menu = nil }
            }
        }
    }

    /// Échap ferme d'abord le menu « … » s'il est ouvert.
    private func closeMenu() -> Bool {
        guard menu != nil else { return false }
        menu = nil
        return true
    }

    private var captureBar: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                CaptureButton(title: L10n.t("Selection"), symbol: "text.cursor", action: actions.analyzeSelection)
                CaptureButton(title: L10n.t("Screen"), symbol: "viewfinder", action: actions.captureArea)
                CaptureButton(title: "iPhone", symbol: "iphone", action: actions.scanWithIPhone)
                CaptureButton(title: L10n.t("Clipboard"), symbol: "doc.on.clipboard", action: actions.analyzeClipboard)
                CaptureButton(title: L10n.t("New"), symbol: "square.and.pencil", action: actions.newCard)
            }
        }
    }

    @ViewBuilder
    private var resultsList: some View {
        if !contacts.isAuthorized && !model.isSample {
            VStack(spacing: 10) {
                Image(systemName: "person.crop.circle.badge.questionmark").font(.largeTitle).foregroundStyle(.secondary).accessibilityHidden(true)
                Text(L10n.t("Recto needs access to your contacts to search them."))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button(L10n.t("Allow access to Contacts…")) {
                    Task {
                        await contacts.requestAccess()
                        model.prepare()
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.results.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: model.query.isEmpty ? "clock" : "person.crop.circle.badge.xmark")
                    .accessibilityHidden(true)
                    .font(.title)
                    .foregroundStyle(.tertiary)
                Text(model.query.isEmpty ? L10n.t("Contacts you save with Recto will appear here.") : L10n.t("No matching contact"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        if model.query.isEmpty {
                            Text(L10n.t("Recently added"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.top, 6)
                        }
                        ForEach(Array(model.results.enumerated()), id: \.element.id) { index, entry in
                            SearchRow(
                                entry: entry,
                                selected: index == model.selectedIndex,
                                select: { model.selectedIndex = index },
                                open: { open(entry) },
                                close: actions.close,
                                showMenu: { menu = $0 }
                            )
                            .id(entry.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .onChange(of: model.selectedIndex) { _, newValue in
                    guard model.results.indices.contains(newValue) else { return }
                    withAnimation { proxy.scrollTo(model.results[newValue].id, anchor: .center) }
                }
            }
        }
    }

    private func move(_ delta: Int) {
        guard !model.results.isEmpty else { return }
        model.selectedIndex = max(0, min(model.results.count - 1, model.selectedIndex + delta))
    }

    private func openSelected() {
        guard model.results.indices.contains(model.selectedIndex) else { return }
        open(model.results[model.selectedIndex])
    }

    private func open(_ entry: SearchEntry) {
        ContactsService.shared.openInContacts(entry.id)
        actions.close()
    }
}

/// Champ de recherche AppKit (NSSearchField). Sur un champ de texte ordinaire, macOS greffe
/// le remplissage automatique (codes à usage unique…), avec sa propre fenêtre affichée par
/// un autre processus. Un champ de recherche n'est jamais concerné.
private struct SearchField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    var onMove: (Int) -> Void
    var onSubmit: () -> Void
    /// Rend true si Échap a été pris en charge (menu « … » fermé).
    var onEscape: () -> Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = placeholder
        field.font = .preferredFont(forTextStyle: .title3)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = context.coordinator
        if let cell = field.cell as? NSSearchFieldCell {
            // La loupe est déjà dessinée à côté ; pas de bouton d'effacement à synchroniser.
            cell.searchButtonCell = nil
            cell.cancelButtonCell = nil
        }
        // Focus dès l'ouverture du panneau, une fois le champ dans sa fenêtre.
        DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: SearchField

        init(_ parent: SearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)): parent.onMove(1)
            case #selector(NSResponder.moveUp(_:)): parent.onMove(-1)
            case #selector(NSResponder.insertNewline(_:)): parent.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)) where parent.onEscape(): break
            case #selector(NSResponder.cancelOperation(_:)) where !parent.text.isEmpty:
                // Échap efface d'abord la recherche ; une seconde fois, il ferme le panneau.
                parent.text = ""
                (control as? NSTextField)?.stringValue = ""
            default: return false
            }
            return true
        }
    }
}

/// Dernier enregistrement, annulable jusqu'au suivant ou à la fermeture de Recto.
private struct LastSaveRow: View {
    let record: SaveRecord
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.t("Last saved")).font(.caption).foregroundStyle(.secondary)
                Text(record.title).font(.callout.weight(.medium)).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button(L10n.t("Undo"), action: undo)
                .buttonStyle(.glass)
                .controlSize(.small)
                .help(L10n.t("Deletes the created contacts and restores updated cards as they were"))
        }
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Fiches mises en arrière-plan : état de l'analyse, clic pour rouvrir.
private struct BackgroundSection: View {
    let sessions: [CaptureSession]
    let reopen: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.t("In the background"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.bottom, 2)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(sessions) { session in
                        BackgroundRow(session: session) { reopen(session.id) }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 150)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(6)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct BackgroundRow: View {
    let session: CaptureSession
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            statusIcon
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.title).font(.callout.weight(.medium)).lineLimit(1)
                Text(statusText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if case .failed = session.aiState {
                ActionIcon(symbol: "arrow.clockwise", help: L10n.t("Try Again")) {
                    AppController.shared.retryAI(session.id)
                }
            }
            ActionIcon(symbol: "xmark", help: L10n.t("Discard this card")) {
                AppController.shared.discard(session.id)
            }
            .opacity(hovering ? 1 : 0)
            .allowsHitTesting(hovering)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hovering ? Color.primary.opacity(0.06) : .clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        .help(L10n.t("Open the card"))
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch session.aiState {
        case .running:
            ProgressView().controlSize(.small)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
        default:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
        }
    }

    private var statusText: String {
        switch session.aiState {
        case .running: return L10n.t("Analyzing with Apple Intelligence…")
        case .failed: return L10n.t("Apple Intelligence failed, local analysis kept.")
        default: return L10n.t("Ready to review")
        }
    }
}

private struct CaptureButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium)).accessibilityHidden(true)
                Text(title).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
            }
            // Largeur partagée : les cinq boutons occupent la barre sans en déborder.
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.glass)
    }
}

private struct SearchRow: View {
    let entry: SearchEntry
    let selected: Bool
    let select: () -> Void
    let open: () -> Void
    let close: () -> Void
    let showMenu: (PanelMenu) -> Void
    @State var hovering = false
    @State private var moreFrame = CGRect.zero
    /// Vue AppKit du bouton « … », point d'ancrage de la feuille de partage.
    @State private var moreAnchor = ViewAnchor()

    var body: some View {
        HStack(spacing: 10) {
            // Clic et double-clic sur la seule partie gauche : posés sur toute la ligne, ils
            // retenaient le premier clic destiné aux boutons (le menu « … » s'ouvrait au second).
            HStack(spacing: 10) {
                avatar
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.name).font(.callout.weight(.medium)).lineLimit(1)
                    if !entry.subtitle.isEmpty {
                        Text(entry.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2, perform: open)
            .onTapGesture(perform: select)
            // Toujours présentes, seulement masquées : le bouton « … » garde son cadre,
            // qui sert à placer le menu sous lui.
            actions
                .opacity(selected || hovering ? 1 : 0)
                .allowsHitTesting(selected || hovering)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.16) : (hovering ? Color.primary.opacity(0.05) : .clear))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: selected || hovering)
    }

    /// Initiales plutôt que photos : rien à charger ni à garder en mémoire.
    private var avatar: some View {
        AvatarView(initials: entry.initials, seed: entry.name, logo: nil, analyzing: false, size: 30)
    }

    private var actions: some View {
        HStack(spacing: 4) {
            if let phone = entry.phones.first {
                ActionIcon(symbol: "phone.fill", help: L10n.t("Call")) { openURL("tel:" + TextTools.digits(phone).withPlus(phone)) }
                ActionIcon(symbol: "message.fill", help: L10n.t("Message")) { openURL("sms:" + TextTools.digits(phone).withPlus(phone)) }
            }
            if let email = entry.emails.first {
                ActionIcon(symbol: "envelope.fill", help: L10n.t("Email")) { openURL("mailto:" + email) }
            }
            Button(action: showMoreMenu) {
                Image(systemName: "ellipsis.circle")
            }
            .buttonStyle(.borderless)
            .fixedSize()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(SearchView.panelSpace)) } action: { moreFrame = $0 }
            .background(AnchorView(anchor: moreAnchor))
            .help(L10n.t("More"))
            .accessibilityLabel(L10n.t("More"))
        }
    }

    private func showMoreMenu() {
        var items: [PanelMenuItem] = [.init(L10n.t("Copy name")) { copy(entry.name) }]
        items += entry.emails.map { email in .init(email) { copy(email) } }
        items += entry.phones.map { phone in .init(phone) { copy(phone) } }
        items.append(.separator)
        items.append(.init(L10n.t("Copy contact details")) { copy(details) })
        items.append(.init(L10n.t("Share…"), action: share))
        items.append(.init(L10n.t("Open in Contacts"), action: open))
        select()
        showMenu(PanelMenu(items: items, anchor: moreFrame))
    }

    private var details: String {
        ([entry.name, entry.subtitle] + entry.emails + entry.phones).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        HUD.show(L10n.t("Copied"), symbol: "doc.on.doc")
        // Copié : on referme le panneau pour coller tout de suite dans l'app d'avant.
        close()
    }

    private func openURL(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }

    /// Feuille de partage de macOS (AirDrop, Messages, Mail…) avec la fiche en vCard.
    private func share() {
        guard let view = moreAnchor.view else { return }
        do {
            let file = try ContactsService.shared.vCardFile(for: entry.id)
            SharePicker.show([file], from: view)
        } catch {
            HUD.show(L10n.t("This contact could not be shared"), symbol: "exclamationmark.triangle")
        }
    }
}

private extension String {
    /// Remet le « + » d'un numéro international après extraction des chiffres.
    func withPlus(_ original: String) -> String {
        original.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" + self : self
    }
}
