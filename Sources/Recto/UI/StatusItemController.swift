import AppKit
import SwiftUI

/// Icône de la barre des menus : clic = recherche, clic droit = menu, dépôt = analyse.
@MainActor
final class StatusItemController: NSObject, NSWindowDelegate, NSDraggingDestination, NSPopoverDelegate {
    private(set) static weak var shared: StatusItemController?

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let searchModel = ContactSearchModel()
    /// App au premier plan avant l'ouverture du panneau (pour « Analyser la sélection »).
    private var previousApp: NSRunningApplication?

    override init() {
        super.init()
        Self.shared = self

        if let button = item.button {
            button.image = Self.menuBarImage()
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = Self.appName
            // Le dépôt se fait sur la fenêtre du bouton, qui transmet à son délégué.
            button.window?.registerForDraggedTypes([.string, .fileURL, .tiff, .png, NSPasteboard.PasteboardType("public.jpeg")])
            button.window?.delegate = self
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    /// Logo de l'app en silhouette (Packaging/MenuBarIcon) : en image « modèle »,
    /// macOS le teinte selon la barre des menus, claire ou sombre.
    private static func menuBarImage() -> NSImage? {
        let image = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "svg").flatMap(NSImage.init(contentsOf:))
            ?? NSImage(systemSymbolName: "person.text.rectangle", accessibilityDescription: nil)
        image?.size = NSSize(width: 18, height: 18)
        #if DEBUG
        let result = image.map(withDevBadge) ?? image
        #else
        let result = image
        #endif
        result?.isTemplate = true
        result?.accessibilityDescription = appName
        return result
    }

    /// « Recto », ou « Recto Dev » pour la version lancée depuis Xcode (Info.plist).
    static let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Recto"

    #if DEBUG
    /// Recto Dev : un petit marteau en bas à droite, pour la distinguer de la version
    /// installée quand les deux icônes sont côte à côte dans la barre des menus.
    private static func withDevBadge(_ base: NSImage) -> NSImage {
        let badgeSize: CGFloat = 9
        let size = NSSize(width: base.size.width + badgeSize / 2, height: base.size.height)
        return NSImage(size: size, flipped: false) { rect in
            base.draw(in: NSRect(origin: .zero, size: base.size))
            let config = NSImage.SymbolConfiguration(pointSize: badgeSize, weight: .bold)
            if let badge = NSImage(systemSymbolName: "hammer.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                let origin = NSPoint(x: rect.maxX - badge.size.width, y: 0)
                badge.draw(in: NSRect(origin: origin, size: badge.size))
            }
            return true
        }
    }
    #endif

    /// Le contenu SwiftUI du panneau n'existe que pendant son affichage :
    /// au repos, l'app ne garde en mémoire que l'icône de la barre des menus.
    private func makePopoverContent() -> NSViewController {
        let controller = NSHostingController(rootView: SearchView(model: searchModel, actions: SearchActions(
            analyzeSelection: { [weak self] in self?.runFromPopover { AppController.shared.analyzeSelection(reactivating: $0) } },
            captureArea: { [weak self] in self?.runFromPopover { _ in AppController.shared.captureArea() } },
            scanWithIPhone: { [weak self] in self?.runFromPopover { _ in AppController.shared.scanWithIPhone() } },
            analyzeClipboard: { [weak self] in self?.runFromPopover { _ in AppController.shared.analyzeClipboard() } },
            newCard: { [weak self] in self?.runFromPopover { _ in AppController.shared.newEmptyCard() } },
            openSettings: { [weak self] in self?.runFromPopover { _ in AppController.shared.openSettings() } },
            openAbout: { [weak self] in self?.runFromPopover { _ in AppController.shared.openSettings(tab: .about) } },
            reopenCard: { [weak self] id in self?.runFromPopover { _ in AppController.shared.reopen(id) } },
            showPendingCards: { [weak self] in self?.runFromPopover { _ in AppController.shared.openPendingCards() } },
            close: { [weak self] in self?.popover.performClose(nil) }
        )))
        // Taille du panneau donnée par SwiftUI avant l'affichage : sinon le popover
        // s'ouvre à une taille provisoire puis grandit vers le haut, hors de l'écran.
        controller.sizingOptions = [.preferredContentSize]
        return controller
    }

    // MARK: Clics

    @objc private func clicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showSearch()
        }
    }

    func showSearch() {
        guard let button = item.button else { return }
        if popover.isShown { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        if previousApp?.bundleIdentifier == Bundle.main.bundleIdentifier { previousApp = nil }
        searchModel.prepare()
        UpdateChecker.shared.checkIfDue()
        if popover.contentViewController == nil {
            popover.contentViewController = makePopoverContent()
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }

    private func runFromPopover(_ action: @escaping (NSRunningApplication?) -> Void) {
        let app = previousApp
        popover.performClose(nil)
        DispatchQueue.main.async { action(app) }
    }

    private func showMenu() {
        let menu = NSMenu()
        let settings = AppSettings.shared
        func add(_ title: String, _ symbol: String, _ shortcut: Shortcut?, _ action: Selector) {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            let keyPart = shortcut?.display.filter { !"⌃⌥⇧⌘".contains($0) } ?? ""
            if let shortcut, keyPart.count == 1, let key = keyPart.first, key.isLetter || key.isNumber {
                entry.keyEquivalent = String(key).lowercased()
                entry.keyEquivalentModifierMask = Self.modifierFlags(fromCarbon: shortcut.modifiers)
            }
            menu.addItem(entry)
        }
        add(L10n.t("Analyze selection"), "text.cursor", settings.shortcut(for: .analyzeSelection), #selector(menuAnalyzeSelection))
        add(L10n.t("Capture screen area"), "viewfinder", settings.shortcut(for: .captureArea), #selector(menuCaptureArea))
        add(L10n.t("Scan with iPhone…"), "iphone", nil, #selector(menuScan))
        add(L10n.t("Analyze clipboard"), "doc.on.clipboard", nil, #selector(menuClipboard))
        add(L10n.t("New empty card"), "square.and.pencil", nil, #selector(menuNewCard))
        menu.addItem(.separator())
        add(L10n.t("Search contacts"), "magnifyingglass", settings.shortcut(for: .search), #selector(menuSearch))
        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: L10n.t("Settings…"), action: #selector(menuSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(NSMenuItem(title: L10n.t("Quit Recto"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    private static func modifierFlags(fromCarbon mods: UInt32) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if mods & UInt32(1 << 8) != 0 { flags.insert(.command) }   // cmdKey
        if mods & UInt32(1 << 9) != 0 { flags.insert(.shift) }     // shiftKey
        if mods & UInt32(1 << 11) != 0 { flags.insert(.option) }   // optionKey
        if mods & UInt32(1 << 12) != 0 { flags.insert(.control) }  // controlKey
        return flags
    }

    @objc private func menuAnalyzeSelection() { AppController.shared.analyzeSelection() }
    @objc private func menuCaptureArea() { AppController.shared.captureArea() }
    @objc private func menuScan() { AppController.shared.scanWithIPhone() }
    @objc private func menuClipboard() { AppController.shared.analyzeClipboard() }
    @objc private func menuNewCard() { AppController.shared.newEmptyCard() }
    @objc private func menuSearch() { showSearch() }
    @objc private func menuSettings() { AppController.shared.openSettings() }

    func popoverDidClose(_ notification: Notification) {
        // On libère la vue et la liste des contacts : rien ne reste en mémoire au repos.
        popover.contentViewController = nil
        searchModel.release()
        // Sans autre fenêtre ouverte, Recto s'efface : l'app d'avant reprend la main (⌘V après une copie).
        AppController.shared.windowDidClose()
    }

    // MARK: Glisser-déposer sur l'icône

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        item.button?.highlight(true)
        return .copy
    }

    func draggingExited(_ sender: NSDraggingInfo?) {
        item.button?.highlight(false)
    }

    func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        item.button?.highlight(false)
        return AppController.shared.handleDrop(sender.draggingPasteboard)
    }

    func draggingEnded(_ sender: NSDraggingInfo) {
        item.button?.highlight(false)
    }
}
