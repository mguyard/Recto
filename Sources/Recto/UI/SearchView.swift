import AppKit
import Contacts
import Observation
import SwiftUI

/// Contact allégé pour la recherche rapide.
struct SearchEntry: Identifiable {
    let id: String
    let name: String
    let organization: String
    let jobTitle: String
    let emails: [String]
    let phones: [String]
    let searchKey: String

    var initials: String {
        let words = name.split(separator: " ")
        return words.prefix(2).compactMap { $0.first.map { String($0).uppercased() } }.joined()
    }

    var subtitle: String {
        [jobTitle, organization].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Charge les contacts en arrière-plan et filtre au fil de la frappe.
@MainActor
@Observable
final class ContactSearchModel {
    var query = ""
    private(set) var results: [SearchEntry] = []
    var selectedIndex = 0
    private(set) var isLoading = false
    /// Données d'exemple (aperçus Xcode) : pas besoin de l'accès à Contacts.
    private(set) var isSample = false
    private var all: [SearchEntry] = []

    /// Charge les contacts à l'ouverture du panneau (quelques dizaines de ms).
    func prepare() {
        selectedIndex = 0
        guard ContactsService.shared.isAuthorized else {
            all = []
            filter()
            return
        }
        isLoading = true
        Task {
            let entries = await Task.detached(priority: .userInitiated) { Self.loadAll() }.value
            self.all = entries
            self.isLoading = false
            self.filter()
        }
    }

    nonisolated private static func loadAll() -> [SearchEntry] {
        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [
            CNContactIdentifierKey, CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey,
            CNContactJobTitleKey, CNContactEmailAddressesKey, CNContactPhoneNumbersKey, CNContactNicknameKey
        ].map { $0 as CNKeyDescriptor } + [CNContactFormatter.descriptorForRequiredKeys(for: .fullName)]
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = .userDefault
        var entries: [SearchEntry] = []
        try? store.enumerateContacts(with: request) { contact, _ in
            let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
            let display = name.isEmpty ? contact.organizationName : name
            guard !display.isEmpty else { return }
            let emails = contact.emailAddresses.map { $0.value as String }
            let phones = contact.phoneNumbers.map { $0.value.stringValue }
            let key = TextTools.normalizeForMatch(
                [display, contact.nickname, contact.organizationName, contact.jobTitle, emails.joined(separator: " ")].joined(separator: " ")
            ) + " " + phones.map(TextTools.digits).joined(separator: " ")
            entries.append(SearchEntry(
                id: contact.identifier, name: display, organization: name.isEmpty ? "" : contact.organizationName,
                jobTitle: contact.jobTitle, emails: emails, phones: phones, searchKey: key
            ))
        }
        return entries
    }

    /// Vide tout à la fermeture du panneau.
    func release() {
        query = ""
        all = []
        results = []
        selectedIndex = 0
    }

    func filter() {
        let tokens = TextTools.normalizeForMatch(query).split(separator: " ").map(String.init)
        if tokens.isEmpty {
            let recent = AppSettings.shared.recentContactIDs
            results = recent.compactMap { id in all.first { $0.id == id } }
        } else {
            let digits = TextTools.digits(query)
            results = Array(all.lazy.filter { entry in
                tokens.allSatisfy { entry.searchKey.contains($0) } || (digits.count >= 4 && entry.searchKey.contains(digits))
            }.prefix(40))
        }
        selectedIndex = min(selectedIndex, max(results.count - 1, 0))
    }
}

#if DEBUG
extension ContactSearchModel {
    /// Remplit la recherche avec des contacts d'exemple (aperçus Xcode uniquement).
    func useSamples(_ samples: [(name: String, job: String, company: String, email: String, phone: String)], query: String) {
        isSample = true
        all = samples.enumerated().map { index, sample in
            SearchEntry(
                id: "sample-\(index)", name: sample.name, organization: sample.company, jobTitle: sample.job,
                emails: [sample.email], phones: [sample.phone],
                searchKey: TextTools.normalizeForMatch([sample.name, sample.company, sample.job, sample.email].joined(separator: " "))
                    + " " + TextTools.digits(sample.phone)
            )
        }
        self.query = query
        filter()
    }
}
#endif

struct SearchActions {
    var analyzeSelection: () -> Void
    var captureArea: () -> Void
    var scanWithIPhone: () -> Void
    var analyzeClipboard: () -> Void
    var newCard: () -> Void
    var openSettings: () -> Void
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
    /// Repère du panneau, pour placer le menu « … » sous son bouton.
    static let panelSpace = "searchPanel"

    init(model: ContactSearchModel, actions: SearchActions) {
        self.model = model
        self.actions = actions
    }

    var body: some View {
        VStack(spacing: 0) {
            captureBar
                .padding(12)

            if !background.sessions.isEmpty {
                BackgroundSection(sessions: background.sessions, reopen: actions.reopenCard)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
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

            Divider()
            HStack {
                Text(L10n.t("Drop text, an image or a vCard on the menu bar icon"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    actions.openSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.borderless)
                .help(L10n.t("Settings…"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(width: 400)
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
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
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
                Image(systemName: "person.crop.circle.badge.questionmark").font(.largeTitle).foregroundStyle(.secondary)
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
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        default:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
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
                Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                Text(title).font(.caption2).lineLimit(1)
            }
            .frame(width: 62, height: 44)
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

/// Référence vers une vue AppKit, remplie par `AnchorView`.
final class ViewAnchor {
    weak var view: NSView?
}

/// Vue vide posée derrière un bouton SwiftUI : donne à AppKit un point d'ancrage.
private struct AnchorView: NSViewRepresentable {
    let anchor: ViewAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}

/// Sélecteur de partage du système. Gardé en vie jusqu'au choix d'un service :
/// le panneau, et la ligne qui l'a ouvert, peuvent se fermer entre-temps.
@MainActor
final class SharePicker: NSObject, @preconcurrency NSSharingServicePickerDelegate {
    private static var current: SharePicker?
    private let picker: NSSharingServicePicker

    private init(items: [Any]) {
        picker = NSSharingServicePicker(items: items)
        super.init()
        picker.delegate = self
    }

    static func show(_ items: [Any], from view: NSView) {
        let share = SharePicker(items: items)
        current = share
        share.picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    /// Service choisi, ou sélecteur refermé sans choix : plus rien à garder.
    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        Self.current = nil
    }
}

/// Entrée du menu « … » d'un contact (nil : séparateur).
struct PanelMenuItem: Identifiable {
    let id = UUID()
    let title: String?
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    private init() {
        title = nil
        action = {}
    }

    static var separator: PanelMenuItem { PanelMenuItem() }
}

/// Menu « … » ouvert au-dessus d'un contact.
struct PanelMenu {
    let items: [PanelMenuItem]
    /// Cadre du bouton « … » dans le panneau.
    let anchor: CGRect
}

/// Menu « … » dessiné dans le panneau, à l'allure d'un menu macOS. Un vrai menu AppKit
/// ouvert au premier clic était refermé aussitôt par macOS : le panneau s'ouvre sans que
/// Recto soit activé (l'icône appartient au Centre de contrôle), et l'activation provoquée
/// par ce clic fermait le menu. Dessiné dans le panneau, il n'est plus concerné.
private struct PanelMenuView: View {
    let menu: PanelMenu
    let dismiss: () -> Void
    @State private var hovered: UUID?
    @State private var size = CGSize.zero

    var body: some View {
        GeometryReader { panel in
            ZStack(alignment: .topLeading) {
                // Un clic à côté referme le menu, sans atteindre ce qui est dessous.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: dismiss)
                card
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                    .offset(origin(in: panel.size))
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(menu.items) { item in
                if let title = item.title {
                    Button {
                        dismiss()
                        item.action()
                    } label: {
                        Text(title)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .foregroundStyle(hovered == item.id ? Color.white : Color.primary)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(hovered == item.id ? Color.accentColor : .clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovered = $0 ? item.id : (hovered == item.id ? nil : hovered) }
                } else {
                    Divider().padding(.horizontal, 10).padding(.vertical, 4)
                }
            }
        }
        .padding(5)
        .frame(minWidth: 180)
        .fixedSize()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
    }

    /// Sous le bouton, aligné sur son bord droit ; au-dessus s'il manque de place en bas.
    private func origin(in panel: CGSize) -> CGSize {
        let x = min(max(menu.anchor.maxX - size.width, 6), panel.width - size.width - 6)
        let below = menu.anchor.maxY + 4
        let y = below + size.height <= panel.height - 6 ? below : max(menu.anchor.minY - 4 - size.height, 6)
        return CGSize(width: x, height: y)
    }
}

private struct ActionIcon: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.borderless)
        .background(Circle().fill(Color.primary.opacity(0.07)))
        .help(help)
    }
}

private extension String {
    /// Remet le « + » d'un numéro international après extraction des chiffres.
    func withPlus(_ original: String) -> String {
        original.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" + self : self
    }
}
