import AppKit
import Contacts
import SwiftUI
import UniformTypeIdentifiers

/// Point central : déclenche les captures, ouvre les fiches et les fenêtres.
@MainActor
final class AppController {
    static let shared = AppController()

    private let settings = AppSettings.shared
    private let contacts = ContactsService.shared
    private var sessionWindows: [UUID: SessionWindowController] = [:]
    private var settingsWindow: SettingsWindowController?
    private var scanWindow: ScanWindowController?

    private init() {}

    func perform(_ action: HotKeyAction) {
        switch action {
        case .analyzeSelection: analyzeSelection()
        case .captureArea: captureArea()
        case .search: StatusItemController.shared?.showSearch()
        }
    }

    // MARK: Captures

    /// - Parameter previousApp: app à réactiver d'abord (quand on vient du panneau de recherche).
    func analyzeSelection(reactivating previousApp: NSRunningApplication? = nil) {
        guard Permissions.accessibilityGranted else {
            Permissions.requestAccessibility()
            HUD.show(L10n.t("Allow Recto in Accessibility settings to read selections."), symbol: "hand.raised")
            openSettings(tab: .permissions)
            return
        }
        Task {
            if let previousApp {
                _ = previousApp.activate(options: [])
                try? await Task.sleep(for: .milliseconds(250))
            }
            let app = NSWorkspace.shared.frontmostApplication?.localizedName
            guard let text = await SelectionReader.readSelection(),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                HUD.show(L10n.t("No text selected"), symbol: "text.cursor")
                return
            }
            openSession(text: text, origin: .selection(app: app))
        }
    }

    func analyzeClipboard() {
        let pasteboard = NSPasteboard.general
        if let text = pasteboard.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            openSession(text: text, origin: .clipboard)
        } else if let image = NSImage(pasteboard: pasteboard) {
            recognize(image: image, origin: .clipboard)
        } else {
            HUD.show(L10n.t("The clipboard is empty"), symbol: "doc.on.clipboard")
        }
    }

    func captureArea() {
        Task {
            guard let image = await ScreenAreaCapture.capture() else { return }
            await recognize(cgImage: image, origin: .screenCapture)
        }
    }

    func scanWithIPhone() {
        if scanWindow == nil {
            scanWindow = ScanWindowController { [weak self] image in
                self?.scanWindow?.close()
                self?.scanWindow = nil
                self?.recognize(image: image, origin: .camera)
            } onClose: { [weak self] in
                self?.scanWindow = nil
            }
        }
        scanWindow?.show()
    }

    func newEmptyCard() {
        openSession(text: "", origin: .manual)
    }

    func recognize(image: NSImage, origin: CaptureOrigin) {
        guard let cgImage = TextRecognizer.cgImage(from: image) else {
            HUD.show(L10n.t("No text found"), symbol: "text.viewfinder")
            return
        }
        Task { await recognize(cgImage: cgImage, origin: origin) }
    }

    private func recognize(cgImage: CGImage, origin: CaptureOrigin) async {
        HUD.show(L10n.t("Reading text…"), symbol: "text.viewfinder", duration: 1.2)
        let text = (try? await TextRecognizer.text(in: cgImage)) ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HUD.show(L10n.t("No text found"), symbol: "text.viewfinder")
        } else {
            openSession(text: text, origin: origin)
        }
    }

    // MARK: Fichiers et glisser-déposer

    func open(urls: [URL]) {
        for url in urls {
            let type = UTType(filenameExtension: url.pathExtension.lowercased())
            if type?.conforms(to: .vCard) == true {
                importVCard(at: url)
            } else if type?.conforms(to: .pdf) == true {
                if let image = TextRecognizer.cgImage(fromPDF: url) {
                    Task { await recognize(cgImage: image, origin: .file(name: url.lastPathComponent)) }
                }
            } else if type?.conforms(to: .image) == true, let image = NSImage(contentsOf: url) {
                recognize(image: image, origin: .file(name: url.lastPathComponent))
            } else if let text = try? String(contentsOf: url, encoding: .utf8) {
                openSession(text: text, origin: .file(name: url.lastPathComponent))
            } else if let attributed = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
                openSession(text: attributed.string, origin: .file(name: url.lastPathComponent))
            }
        }
    }

    /// Dépôt sur l'icône de la barre des menus.
    func handleDrop(_ pasteboard: NSPasteboard) -> Bool {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            open(urls: urls)
            return true
        }
        if let image = NSImage(pasteboard: pasteboard), pasteboard.string(forType: .string) == nil {
            recognize(image: image, origin: .file(name: L10n.t("Drag and drop")))
            return true
        }
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            openSession(text: text, origin: .file(name: L10n.t("Drag and drop")))
            return true
        }
        return false
    }

    private func importVCard(at url: URL) {
        guard let data = try? Data(contentsOf: url),
              let imported = try? CNContactVCardSerialization.contacts(with: data), !imported.isEmpty else {
            HUD.show(L10n.t("This vCard could not be read"), symbol: "exclamationmark.triangle")
            return
        }
        let session = CaptureSession(sourceText: String(data: data, encoding: .utf8) ?? "", origin: .vCard)
        let engine = AnalysisEngine(session: session)
        engine.startImport(imported)
        present(session, engine: engine)
    }

    // MARK: Fiches

    func openSession(text: String, origin: CaptureOrigin) {
        let session = CaptureSession(sourceText: text, origin: origin)
        let engine = AnalysisEngine(session: session)
        if text.isEmpty {
            let card = CardModel()
            card.accountID = contacts.resolvedDefaultAccountID(preferred: settings.defaultContainerID)
            card.groupID = settings.defaultGroups[card.accountID]
            session.cards = [card]
            session.selectedID = card.id
        } else {
            engine.start()
        }
        present(session, engine: engine)
    }

    private func present(_ session: CaptureSession, engine: AnalysisEngine) {
        let controller = SessionWindowController(session: session, engine: engine) { [weak self] id in
            self?.sessionWindows[id] = nil
            BackgroundCards.shared.remove(id)
            CardNotifications.shared.remove(for: id)
            self?.releaseResourcesIfIdle()
        }
        engine.onAIFinished = { [weak session] in
            guard let session, BackgroundCards.shared.contains(session.id) else { return }
            CardNotifications.shared.notifyFinished(session)
        }
        sessionWindows[session.id] = controller
        controller.show(cascadeIndex: sessionWindows.count - 1)
        if !contacts.isAuthorized && contacts.status == .notDetermined {
            Task { await contacts.requestAccess() }
        }
    }

    // MARK: Arrière-plan

    /// Masque la fiche ; l'analyse continue et la fiche reste dans le panneau de la barre des menus.
    func sendToBackground(_ session: CaptureSession) {
        guard let controller = sessionWindows[session.id] else { return }
        BackgroundCards.shared.add(session)
        CardNotifications.shared.requestAuthorization()
        controller.hide()
        HUD.show(
            session.isAnalyzing ? L10n.t("Analysis continues in the background") : L10n.t("Card kept in the menu bar"),
            symbol: "menubar.arrow.up.rectangle"
        )
    }

    func reopen(_ id: UUID) {
        guard let controller = sessionWindows[id] else { return }
        BackgroundCards.shared.remove(id)
        CardNotifications.shared.remove(for: id)
        controller.reveal()
    }

    /// Abandonne une fiche en arrière-plan, comme « Annuler » dans sa fenêtre.
    func discard(_ id: UUID) {
        sessionWindows[id]?.close()
    }

    func retryAI(_ id: UUID) {
        sessionWindows[id]?.engine.retryAI()
    }

    // MARK: Enregistrement

    func save(_ session: CaptureSession, openAfter: Bool) {
        guard contacts.isAuthorized else {
            Task {
                if await contacts.requestAccess() {
                    save(session, openAfter: openAfter)
                } else {
                    session.errorMessage = L10n.t("Recto needs access to your contacts. Allow it in System Settings › Privacy & Security › Contacts.")
                }
            }
            return
        }
        session.isSaving = true
        session.errorMessage = nil
        let originLabel: String? = settings.addOriginDate
            ? (session.origin.sourceName.map { L10n.f("Added from %@", $0) } ?? L10n.t("Added with Recto"))
            : nil

        var saved: [String] = []
        var failures: [String] = []
        for card in session.includedCards {
            // Numéros saisis à la main : même mise en forme que ceux de l'analyse.
            for index in card.draft.phones.indices where card.draft.phones[index].original == nil {
                card.draft.phones[index].original = card.draft.phones[index].value
            }
            PhoneNormalizer.shared.apply(to: card.draft, international: settings.internationalPhones, fallbackRegion: settings.defaultRegion)

            let target: ContactsService.Target
            if card.saveMode == .update, let duplicate = card.duplicate {
                target = .update(identifier: duplicate.identifier)
            } else {
                let supportsGroups = contacts.account(withID: card.accountID)?.supportsGroups ?? false
                target = .create(accountID: card.accountID, groupID: supportsGroups ? card.groupID : nil)
            }
            var options = ContactsService.SaveOptions()
            options.excludedFields = card.excludedFields
            options.excludedEntries = card.excludedEntries
            if card.saveMode == .update, let duplicate = card.duplicate {
                let changes = MergePlanner.changes(from: card.draft, to: duplicate.contact)
                options.replacements = MergePlanner.replacements(for: changes, choices: card.mergeChoices)
            }
            options.originLabel = card.saveMode == .create ? originLabel : nil
            options.imageData = card.useLogo ? card.logoData : nil
            do {
                let id = try contacts.save(card.draft, to: target, options: options)
                card.savedIdentifier = id
                saved.append(id)
                settings.rememberContact(id)
            } catch {
                failures.append("\(card.title) : \(error.localizedDescription)")
            }
        }
        session.isSaving = false

        if failures.isEmpty {
            session.didSave = true
            if openAfter, let first = saved.first { contacts.openInContacts(first) }
            let message = saved.count > 1 ? L10n.f("%lld contacts saved", saved.count) : L10n.t("Contact saved")
            HUD.show(message, symbol: "checkmark.circle.fill")
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                sessionWindows[session.id]?.close()
            }
        } else {
            session.errorMessage = failures.joined(separator: "\n")
        }
    }

    // MARK: Fenêtres

    func openSettings(tab: SettingsTab = .general) {
        if settingsWindow == nil {
            let controller = SettingsWindowController()
            // La fenêtre et sa vue sont libérées à la fermeture.
            controller.onClose = { [weak self] in
                DispatchQueue.main.async { self?.settingsWindow = nil }
            }
            settingsWindow = controller
        }
        settingsWindow?.show(tab: tab)
    }

    /// Plus aucune fiche ouverte : on libère ce qui n'a servi qu'à l'analyse.
    private func releaseResourcesIfIdle() {
        guard sessionWindows.isEmpty else { return }
        PhoneNormalizer.shared.releaseResources()
        Task { await LogoFetcher.shared.releaseResources() }
    }

    /// Rend la main à l'app précédente quand plus aucune fenêtre n'est ouverte.
    /// Une fenêtre s'ouvre (fiche, réglages, numérisation) : le temps qu'elle reste ouverte,
    /// Recto devient une app ordinaire, visible dans ⌘Tab et le Dock, et passe au premier plan.
    func bringToFront(_ window: NSWindow) {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // macOS peut refuser l'activation (activation coopérative) : la fenêtre passe quand même devant.
        window.orderFrontRegardless()
    }

    func windowDidClose() {
        DispatchQueue.main.async {
            let visible = NSApp.windows.contains { window in
                window.isVisible && window.canBecomeKey
                    && !window.className.contains("StatusBar") && !window.className.contains("Popover")
            }
            if !visible {
                // Plus aucune fenêtre : retour à la seule icône de la barre des menus.
                NSApp.setActivationPolicy(.accessory)
                NSApp.hide(nil)
            }
        }
    }
}
