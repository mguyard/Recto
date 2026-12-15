import AppKit
import ServiceManagement
import SwiftUI

// Présentation de Recto : au premier lancement d'une nouvelle installation, ou depuis
// Réglages › Général. Rien n'en est chargé en dehors de ces deux moments : le contrôleur
// est créé à l'ouverture et libéré à la fermeture de la fenêtre, avec ses vues et son fond animé.

// MARK: - État

@MainActor
@Observable
final class OnboardingModel {
    enum Page: Int, CaseIterable {
        case welcome, capture, permissions, analysis, destination, phones, extras, assistant, ready

        var title: String {
            switch self {
            case .welcome: return L10n.t("Welcome to Recto")
            case .capture: return L10n.t("Start a capture")
            case .permissions: return L10n.t("Permissions")
            case .analysis: return L10n.t("Analysis")
            case .destination: return L10n.t("Saving")
            case .phones: return L10n.t("Phone numbers")
            case .extras: return L10n.t("Cleanup and extras")
            case .assistant: return L10n.t("Assistant")
            case .ready: return L10n.t("All set")
            }
        }
    }

    private(set) var page: Page = .welcome
    private(set) var visited: Set<Page> = [.welcome]
    private(set) var movingForward = true
    /// Rappel affiché une fois quand on quitte la page des autorisations sans les indispensables.
    private(set) var warnedAboutPermissions = false

    private(set) var accessibility = Permissions.accessibilityGranted
    private(set) var screenRecording = Permissions.screenRecordingGranted
    private(set) var contactsAutomation = Permissions.contactsAutomationGranted
    private(set) var aiAvailability = AIExtractor.availability
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    @ObservationIgnored var onFinish: () -> Void = {}
    @ObservationIgnored var onPageChange: (Page) -> Void = { _ in }

    /// Autorisations accordées, sur quatre.
    var grantedCount: Int {
        [accessibility, ContactsService.shared.isAuthorized, screenRecording, contactsAutomation == true].filter { $0 }.count
    }

    /// Noms des autorisations indispensables qui manquent, ou `nil`.
    var missingPermissionNames: String? {
        var names: [String] = []
        if !accessibility { names.append(L10n.t("Accessibility")) }
        if !ContactsService.shared.isAuthorized { names.append(L10n.t("Contacts")) }
        return names.isEmpty ? nil : ListFormatter.localizedString(byJoining: names)
    }

    /// Au retour des Réglages Système : ne publie que ce qui a changé.
    func refresh() {
        ContactsService.shared.refreshStatus()
        let accessibility = Permissions.accessibilityGranted
        let screenRecording = Permissions.screenRecordingGranted
        let contactsAutomation = Permissions.contactsAutomationGranted
        let aiAvailability = AIExtractor.availability
        let launchAtLogin = SMAppService.mainApp.status == .enabled
        if self.accessibility != accessibility { withAnimation { self.accessibility = accessibility } }
        if self.screenRecording != screenRecording { withAnimation { self.screenRecording = screenRecording } }
        if self.contactsAutomation != contactsAutomation { withAnimation { self.contactsAutomation = contactsAutomation } }
        if self.aiAvailability != aiAvailability { self.aiAvailability = aiAvailability }
        if self.launchAtLogin != launchAtLogin { self.launchAtLogin = launchAtLogin }
        if missingPermissionNames == nil { warnedAboutPermissions = false }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if enabled { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var nextTitle: String {
        switch page {
        case .welcome: return L10n.t("Get Started")
        case .ready: return L10n.t("Done")
        case .permissions where warnedAboutPermissions && missingPermissionNames != nil: return L10n.t("Continue Anyway")
        default: return L10n.t("Continue")
        }
    }

    func next() {
        if page == .permissions && missingPermissionNames != nil && !warnedAboutPermissions {
            withAnimation { warnedAboutPermissions = true }
            return
        }
        guard let following = Page(rawValue: page.rawValue + 1) else {
            onFinish()
            return
        }
        go(to: following)
    }

    /// Reprise après une relance : les pages précédentes comptent comme vues.
    func start(at target: Page) {
        page = target
        visited = Set(Page.allCases.filter { $0.rawValue <= target.rawValue })
    }

    func back() {
        if let previous = Page(rawValue: page.rawValue - 1) { go(to: previous) }
    }

    func go(to target: Page) {
        guard target != page else { return }
        movingForward = target.rawValue > page.rawValue
        withAnimation(.smooth(duration: 0.4)) { page = target }
        visited.insert(target)
        onPageChange(target)
    }

    static func openShortcutsApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

// MARK: - Vue

struct OnboardingView: View {
    var model: OnboardingModel

    /// Taille unique pour toutes les pages, barre de titre comprise.
    static let size = CGSize(width: 920, height: 690)
    /// Barre de titre de la fenêtre : le titre de la page et son numéro s'y placent,
    /// à hauteur des boutons de fenêtre.
    static let titleBarHeight: CGFloat = 32
    static let topInset: CGFloat = titleBarHeight + 14
    static let footerHeight: CGFloat = 76

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                currentPage
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .id(model.page)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(x: model.movingForward ? 40 : -40)),
                        removal: .opacity.combined(with: .offset(x: model.movingForward ? -40 : 40))
                    ))
                    .padding(.top, Self.topInset)
                    .padding(.horizontal, 32)
                footer
                    .padding(.horizontal, 28)
                    .frame(height: Self.footerHeight)
            }
            titleBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { OnboardingWallpaper() }
        .clipped()
        // Tout le contenu part du haut de la fenêtre, barre de titre comprise.
        .ignoresSafeArea()
    }

    /// Titre de la page et numéro, dans la barre de titre transparente.
    private var titleBar: some View {
        ZStack {
            Text(model.page.title)
                .font(.headline)
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
            HStack {
                Spacer()
                Text(L10n.f("%lld of %lld", model.page.rawValue + 1, OnboardingModel.Page.allCases.count))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(height: Self.titleBarHeight)
        .padding(.horizontal, 16)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .animation(.smooth, value: model.page)
    }

    @ViewBuilder
    private var currentPage: some View {
        switch model.page {
        case .welcome: WelcomePage()
        case .capture: CapturePage()
        case .permissions: PermissionsPage(model: model)
        case .analysis: AnalysisPage(model: model)
        case .destination: DestinationPage()
        case .phones: PhonesPage()
        case .extras: ExtrasPage()
        case .assistant: AssistantPage()
        case .ready: ReadyPage(model: model)
        }
    }

    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(OnboardingModel.Page.allCases, id: \.self) { page in
                    Capsule()
                        .fill(page == model.page
                              ? AnyShapeStyle(LinearGradient(colors: TilePalette.indigo, startPoint: .leading, endPoint: .trailing))
                              : AnyShapeStyle(model.visited.contains(page) ? .secondary : .quaternary))
                        .frame(width: page == model.page ? 24 : 8, height: 8)
                        .contentShape(.rect)
                        .onTapGesture { model.go(to: page) }
                        .accessibilityElement()
                        .accessibilityLabel(L10n.f("Page %lld of %lld", page.rawValue + 1, OnboardingModel.Page.allCases.count))
                        .accessibilityAddTraits(page == model.page ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { model.go(to: page) }
                }
            }
            .animation(.smooth, value: model.page)

            HStack(spacing: 10) {
                if model.page != .ready {
                    Button(L10n.t("Skip")) { model.go(to: .ready) }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(L10n.t("Back")) { model.back() }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .disabled(model.page == .welcome)
                Button(model.nextTitle) { model.next() }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

// MARK: - Fenêtre

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let model = OnboardingModel()
    var onClose: (() -> Void)?

    init(startPage: OnboardingModel.Page = .welcome) {
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: OnboardingView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        super.init()
        model.start(at: startPage)
        window.title = startPage.title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: OnboardingView(model: model))
        // Taille fixe donnée par la fenêtre, pas par SwiftUI.
        hosting.sizingOptions = []
        window.contentView = hosting
        window.center()
        window.delegate = self
        model.onFinish = { [weak self] in
            AppSettings.shared.onboardingResumePage = nil
            self?.window.close()
        }
        model.onPageChange = { [weak self] page in
            self?.window.title = page.title
            AppSettings.shared.onboardingResumePage = page.rawValue
        }
        // Mémorisée tant que la fenêtre est ouverte : si Recto s'arrête (relance demandée
        // par macOS), la présentation reprend ici. Seule une fermeture par l'utilisateur l'efface.
        AppSettings.shared.onboardingResumePage = startPage.rawValue
    }

    func show() {
        model.refresh()
        AppController.shared.bringToFront(window)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // Au retour des Réglages Système, une autorisation a pu changer.
        DispatchQueue.main.async { [weak self] in self?.model.refresh() }
    }

    /// Fermeture par l'utilisateur (bouton de la fenêtre, ⌘W) : la présentation ne reprendra pas.
    /// Pas dans `windowWillClose`, aussi appelé quand Recto quitte : la page doit alors rester.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        AppSettings.shared.onboardingResumePage = nil
        return true
    }

    func windowWillClose(_ notification: Notification) {
        // Retire les vues tout de suite : le fond animé s'arrête avec elles.
        window.contentView = nil
        onClose?()
        AppController.shared.windowDidClose()
    }
}
