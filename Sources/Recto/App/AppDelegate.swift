import AppKit
import Combine
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController?
    private var cancellables = Set<AnyCancellable>()
    private let serviceProvider = ServiceProvider()

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()

        // Menu Services : « Créer un contact avec Recto » dans le clic droit des autres apps.
        // Le port vient d'Info.plist (NSPortName) : « Recto », ou « Recto Dev » pour la version
        // Debug. Ainsi, quand les deux tournent, chacune ne reçoit que son propre service.
        let portName = Bundle.main.object(forInfoDictionaryKey: "NSPortName") as? String ?? "Recto"
        NSRegisterServicesProvider(serviceProvider, portName)
        NSUpdateDynamicServices()

        statusItem = StatusItemController()
        CardNotifications.shared.install()

        HotKeyCenter.shared.onPress = { action in
            AppController.shared.perform(action)
        }
        registerHotKeys()
        AppSettings.shared.$shortcuts
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.registerHotKeys() }
            .store(in: &cancellables)

        // Nouvelle version ? Au lancement, si la recherche automatique est activée.
        UpdateChecker.shared.checkIfDue()

        let settings = AppSettings.shared
        if !settings.didOnboard {
            settings.didOnboard = true
            // Lancement au démarrage activé par défaut (pas pour la version lancée depuis Xcode,
            // sinon c'est la copie de développement qui s'ouvrirait à chaque session).
            #if !DEBUG
            try? SMAppService.mainApp.register()
            #endif
            AppController.shared.openOnboarding()
        } else if let raw = settings.onboardingResumePage, let page = OnboardingModel.Page(rawValue: raw) {
            // Recto s'est arrêté pendant la présentation (relance demandée par macOS après
            // l'autorisation d'enregistrement de l'écran) : elle reprend à la même page.
            AppController.shared.openOnboarding(at: page)
        }
    }

    func registerHotKeys() {
        var map: [HotKeyAction: Shortcut] = [:]
        for action in HotKeyAction.allCases {
            if let shortcut = AppSettings.shared.shortcut(for: action) { map[action] = shortcut }
        }
        HotKeyCenter.shared.register(map)
    }

    /// Ouverture de fichiers (glisser sur l'icône dans le Finder, « Ouvrir avec »).
    func application(_ application: NSApplication, open urls: [URL]) {
        AppController.shared.open(urls: urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        ContactsService.shared.removeSharedFiles()
    }

    /// Les fiches en arrière-plan ne sont gardées qu'en mémoire : on prévient avant de les perdre.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let count = BackgroundCards.shared.sessions.count
        guard count > 0 else { return .terminateNow }
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = count > 1
            ? L10n.f("%lld cards are still in the background", count)
            : L10n.t("A card is still in the background")
        alert.informativeText = L10n.t("Cards in the background are only kept in memory: quitting Recto discards them.")
        alert.addButton(withTitle: L10n.t("Quit"))
        alert.addButton(withTitle: L10n.t("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    /// Une app sans menu visible a quand même besoin d'un menu Édition
    /// pour que ⌘C, ⌘V, ⌘Z et ⌘A fonctionnent dans les champs.
    private func installMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L10n.t("Settings…"), action: #selector(openSettingsAction), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.t("Quit Recto"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        // Caméra de continuité : l'élément doit vivre dans la barre de menus pour être complété.
        main.addItem(ContinuityCameraMenu.makeMenuBarItem())

        let editItem = NSMenuItem()
        let edit = NSMenu(title: L10n.t("Edit"))
        edit.addItem(withTitle: L10n.t("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: L10n.t("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: L10n.t("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L10n.t("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L10n.t("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L10n.t("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.t("Window"))
        // ⌘M : une fiche passe en arrière-plan (CardPanel) ; grisé pour les fenêtres qu'on ne réduit pas.
        windowMenu.addItem(withTitle: L10n.t("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: L10n.t("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }

    @objc private func openSettingsAction() {
        AppController.shared.openSettings()
    }
}

/// Fournisseur du service « Créer un contact avec Recto » (déclaré dans Info.plist).
final class ServiceProvider: NSObject {
    @objc func createContact(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pasteboard.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        let app = NSWorkspace.shared.frontmostApplication?.localizedName
        Task { @MainActor in
            AppController.shared.openSession(text: text, origin: .service(app: app))
        }
    }
}
