import AppKit
import Contacts
import SwiftUI

/// Panneau flottant qui accepte le clavier (édition des champs).
final class CardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Réduire (bouton jaune, ⌘M) : remplacé par cette action quand elle est fournie.
    var onMiniaturize: (() -> Void)?

    override func miniaturize(_ sender: Any?) {
        if let onMiniaturize {
            onMiniaturize()
        } else {
            super.miniaturize(sender)
        }
    }
}

// MARK: - Fenêtre d'une capture

@MainActor
final class SessionWindowController: NSObject, NSWindowDelegate {
    /// Pourquoi la fenêtre se ferme.
    enum CloseReason {
        /// Mise en attente (bouton jaune, ⌘M) : la fiche reste dans la file.
        case parked
        /// Enregistrée, annulée ou fermée (bouton rouge, ⌘W) : elle quitte la file.
        case closed
    }

    let session: CaptureSession
    let engine: AnalysisEngine
    private let panel: CardPanel
    private let onClose: (UUID, CloseReason) -> Void
    private var isParking = false
    private var clipboardTimer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var dismissedLinks = Set<String>()

    init(session: CaptureSession, engine: AnalysisEngine, onClose: @escaping (UUID, CloseReason) -> Void) {
        self.session = session
        self.engine = engine
        self.onClose = onClose
        panel = CardPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        super.init()

        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.minSize = NSSize(width: 420, height: 520)
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        // Bouton jaune et ⌘M : la fiche est mise en attente (l'app n'a pas de Dock où réduire).
        panel.onMiniaturize = { [weak self] in
            guard let self, !self.session.didSave else { return }
            AppController.shared.sendToBackground(self.session)
        }
        panel.standardWindowButton(.miniaturizeButton)?.toolTip = L10n.t("Keeps this card for later, even if Recto quits. Find it in the menu bar panel; a notification tells you when its analysis is done.")
        panel.delegate = self
        panel.title = L10n.t("New Contact")

        // Hauteur de la barre de titre (transparente) : la fiche lui réserve une bande en haut.
        let titleBarHeight = max(panel.frame.height - panel.contentLayoutRect.height, 0)
        let root = CardWindowView(session: session, titleBarHeight: titleBarHeight, actions: CardActions(
            save: { [weak self] openAfter in
                guard let self else { return }
                AppController.shared.save(self.session, openAfter: openAfter)
            },
            cancel: { [weak self] in self?.close() },
            retryAI: { [weak self] in self?.engine.retryAI() },
            searchLinkedIn: { [weak self] card in self?.searchLinkedIn(for: card) },
            acceptLinkedIn: { [weak self] in self?.acceptLinkedInSuggestion() },
            dismissLinkedIn: { [weak self] in self?.dismissLinkedInSuggestion() },
            recheckDuplicate: { [weak self] card in self?.engine.refreshDuplicate(card) }
        ))
        panel.contentView = NSHostingView(rootView: root)
        startClipboardWatch()
    }

    func show(cascadeIndex: Int) {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            let offset = CGFloat(cascadeIndex % 6) * 26
            let origin = NSPoint(x: frame.midX - panel.frame.width / 2 + offset,
                                 y: frame.midY - panel.frame.height / 2 - offset)
            panel.setFrameOrigin(origin)
        }
        AppController.shared.bringToFront(panel)
    }

    func close() {
        panel.close()
    }

    /// Mise en attente : la fenêtre est fermée et libérée, la fiche reste dans la file.
    /// Une analyse en cours n'est pas interrompue : elle continue sans fenêtre.
    func park() {
        isParking = true
        panel.close()
    }

    /// Fiche déjà ouverte : ramenée devant.
    func reveal() {
        AppController.shared.bringToFront(panel)
    }

    func windowWillClose(_ notification: Notification) {
        if !isParking { engine.cancel() }
        clipboardTimer?.invalidate()
        clipboardTimer = nil
        onClose(session.id, isParking ? .parked : .closed)
        AppController.shared.windowDidClose()
    }

    // MARK: LinkedIn

    private func searchLinkedIn(for card: CardModel) {
        let terms = [card.draft.value(.givenName), card.draft.value(.familyName), card.draft.value(.organizationName)]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        var components = URLComponents(string: "https://www.linkedin.com/search/results/people/")!
        components.queryItems = [URLQueryItem(name: "keywords", value: terms)]
        if let url = components.url { NSWorkspace.shared.open(url) }
    }

    /// Surveille le presse-papiers tant que la fiche est ouverte : un lien de profil
    /// LinkedIn copié dans le navigateur est proposé à l'ajout.
    private func startClipboardWatch() {
        let timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkClipboard() }
        }
        // Tolérance : le système peut regrouper ce réveil avec d'autres (économie d'énergie).
        timer.tolerance = 0.4
        clipboardTimer = timer
    }

    private func checkClipboard() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount
        guard let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = Self.linkedInProfileURL(in: text),
              !dismissedLinks.contains(url),
              let card = session.selectedCard,
              !card.draft.socialProfiles.contains(where: { TextTools.normalizedURLKey($0.url) == TextTools.normalizedURLKey(url) })
        else { return }
        session.linkedInSuggestion = url
    }

    static func linkedInProfileURL(in text: String) -> String? {
        guard text.count < 300,
              let regex = try? NSRegularExpression(pattern: #"(?:https?://)?(?:[a-z]{2,3}\.)?linkedin\.com/in/[A-Za-z0-9\-_%]+/?"#, options: [.caseInsensitive])
        else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var url = ns.substring(with: match.range)
        if !url.lowercased().hasPrefix("http") { url = "https://" + url }
        return url
    }

    private func acceptLinkedInSuggestion() {
        guard let url = session.linkedInSuggestion, let card = session.selectedCard else { return }
        card.draft.socialProfiles.removeAll { $0.service == CNSocialProfileServiceLinkedIn && $0.displayValue.isEmpty }
        card.draft.socialProfiles.append(SocialEntry(service: CNSocialProfileServiceLinkedIn, username: "", url: url))
        card.markEdited(.socialProfiles)
        card.flashField(.socialProfiles)
        session.linkedInSuggestion = nil
    }

    private func dismissLinkedInSuggestion() {
        if let url = session.linkedInSuggestion { dismissedLinks.insert(url) }
        session.linkedInSuggestion = nil
    }
}

// MARK: - Réglages

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let state = SettingsState()
    var onClose: (() -> Void)?

    override init() {
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: SettingsView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        super.init()
        window.title = L10n.t("Recto Settings")
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .preference
        window.titleVisibility = .hidden
        let hosting = NSHostingView(rootView: SettingsView(state: state))
        hosting.sizingOptions = []
        window.contentView = hosting
        window.center()
        window.delegate = self
    }

    func show(tab: SettingsTab) {
        state.tab = tab
        ContactsService.shared.refreshStatus()
        state.refresh()
        UpdateChecker.shared.checkIfDue()
        AppController.shared.bringToFront(window)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // Au retour des Réglages Système, l'état des autorisations a pu changer.
        // Reporté au tour suivant : la fenêtre peut devenir active pendant un rendu SwiftUI.
        DispatchQueue.main.async { [weak self] in
            ContactsService.shared.refreshStatus()
            self?.state.refresh()
        }
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
        AppController.shared.windowDidClose()
    }
}

// MARK: - Numérisation avec l'iPhone (Caméra de continuité)

@MainActor
final class ScanWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let onClose: () -> Void

    init(onImage: @escaping (NSImage) -> Void, onClose: @escaping () -> Void) {
        self.onClose = onClose
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 300),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        super.init()
        window.title = L10n.t("Scan with iPhone")
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.contentView = NSHostingView(rootView: ScanView(onImage: onImage))
        window.center()
        window.delegate = self
    }

    func show() {
        AppController.shared.bringToFront(window)
    }

    func close() {
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
        AppController.shared.windowDidClose()
    }
}
