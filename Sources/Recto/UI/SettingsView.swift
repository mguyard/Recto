import ServiceManagement
import SwiftUI

// Fenêtre de réglages : barre latérale façon Réglages Système (tuiles colorées) et contenu en
// groupes de verre, dans le style de la présentation. Les sections sont dans SettingsPanes.swift.

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, shortcuts, analysis, contacts, phones, extras, fields, mcp, permissions, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return L10n.t("General")
        case .shortcuts: return L10n.t("Shortcuts")
        case .analysis: return L10n.t("Analysis")
        case .contacts: return L10n.t("Contacts")
        case .phones: return L10n.t("Phone numbers")
        case .extras: return L10n.t("Cleanup and extras")
        case .fields: return L10n.t("Fields")
        case .mcp: return "MCP"
        case .permissions: return L10n.t("Permissions")
        case .about: return L10n.t("About")
        }
    }

    var subtitle: String {
        switch self {
        case .general: return L10n.t("Startup, language and welcome tour.")
        case .shortcuts: return L10n.t("Available from any app.")
        case .analysis: return L10n.t("Local rules, then Apple Intelligence, on this Mac.")
        case .contacts: return L10n.t("Where new cards go.")
        case .phones: return L10n.t("Format and default country.")
        case .extras: return L10n.t("Applied when you save.")
        case .fields: return L10n.t("Always shown on a new card.")
        case .mcp: return L10n.t("Let an assistant on this Mac send signatures to Recto.")
        case .permissions: return L10n.t("Live status of each macOS permission.")
        case .about: return ""
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .shortcuts: return "keyboard.fill"
        case .analysis: return "apple.intelligence"
        case .contacts: return "person.crop.rectangle.stack.fill"
        case .phones: return "phone.fill"
        case .extras: return "wand.and.stars"
        case .fields: return "list.bullet.rectangle.fill"
        case .mcp: return "point.3.connected.trianglepath.dotted"
        case .permissions: return "lock.shield.fill"
        case .about: return "info.circle.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .general: return TilePalette.gray
        case .shortcuts: return TilePalette.blue
        case .analysis: return TilePalette.purple
        case .contacts: return TilePalette.brown
        case .phones: return TilePalette.green
        case .extras: return TilePalette.pink
        case .fields: return TilePalette.orange
        case .mcp: return TilePalette.teal
        case .permissions: return TilePalette.green
        case .about: return TilePalette.indigo
        }
    }

    @ViewBuilder
    func tile(size: CGFloat) -> some View {
        if self == .analysis {
            AppleIntelligenceTile(size: size)
        } else {
            AppTile(symbol: symbol, colors: colors, size: size)
        }
    }
}

/// État de la fenêtre de réglages (section affichée, autorisations).
/// @Observable plutôt qu'ObservableObject : la sélection change pendant une mise à jour
/// SwiftUI, ce qu'un @Published signale comme erreur.
@MainActor
@Observable
final class SettingsState {
    var tab: SettingsTab = .general
    var accessibility = Permissions.accessibilityGranted
    var launchAtLogin = SMAppService.mainApp.status == .enabled
    var aiAvailability = AIExtractor.availability
    var screenRecording = Permissions.screenRecordingGranted
    var contactsAutomation = Permissions.contactsAutomationGranted

    /// Ne publie que les valeurs qui ont changé (voir ContactsService.refreshStatus).
    func refresh() {
        let accessibility = Permissions.accessibilityGranted
        let launchAtLogin = SMAppService.mainApp.status == .enabled
        let aiAvailability = AIExtractor.availability
        let screenRecording = Permissions.screenRecordingGranted
        let contactsAutomation = Permissions.contactsAutomationGranted
        if self.contactsAutomation != contactsAutomation { self.contactsAutomation = contactsAutomation }
        if self.accessibility != accessibility { self.accessibility = accessibility }
        if self.launchAtLogin != launchAtLogin { self.launchAtLogin = launchAtLogin }
        if self.aiAvailability != aiAvailability { self.aiAvailability = aiAvailability }
        if self.screenRecording != screenRecording { self.screenRecording = screenRecording }
    }
}

struct SettingsView: View {
    @Bindable var state: SettingsState

    static let size = CGSize(width: 860, height: 600)

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(state: state)
                .frame(width: 260)
            Divider().opacity(0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if state.tab != .about {
                        HStack(spacing: 14) {
                            state.tab.tile(size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(state.tab.title).font(.system(size: 22, weight: .bold))
                                    .accessibilityAddTraits(.isHeader)
                                Text(state.tab.subtitle).font(.callout).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.bottom, 4)
                    }
                    pane
                }
                // Pas besoin d'occuper toute la largeur : les réglages restent groupés.
                .frame(maxWidth: 520, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.top, 44)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(state.tab)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background { OnboardingWallpaper(animated: false) }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var pane: some View {
        switch state.tab {
        case .general: GeneralPane(state: state)
        case .shortcuts: ShortcutsPane()
        case .analysis: AnalysisPane(state: state)
        case .contacts: ContactsPane()
        case .phones: PhonesPane()
        case .extras: ExtrasPane()
        case .fields: FieldsPane()
        case .mcp: MCPPane()
        case .permissions: PermissionsPane(state: state)
        case .about: AboutPane()
        }
    }
}

// MARK: - Barre latérale

private struct SettingsSidebar: View {
    @Bindable var state: SettingsState
    private var updates = UpdateChecker.shared

    init(state: SettingsState) { self.state = state }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: "Recto").font(.headline)
                    Text(L10n.f("Version %@", UpdateChecker.currentDisplayVersion)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 14)

            ForEach(SettingsTab.allCases) { tab in
                if tab == .about { Spacer().frame(height: 12) }
                item(tab)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 48)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.ultraThinMaterial.opacity(0.6))
    }

    private func item(_ tab: SettingsTab) -> some View {
        let selected = state.tab == tab
        return Button {
            state.tab = tab
        } label: {
            HStack(spacing: 10) {
                tab.tile(size: 24)
                Text(tab.title).font(.system(size: 13.5)).foregroundStyle(selected ? .white : .primary)
                Spacer(minLength: 4)
                if tab == .about, updates.available != nil {
                    Text(verbatim: "1")
                        .font(.caption2.weight(.bold)).foregroundStyle(.white)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(.red, in: .circle)
                        .accessibilityLabel(L10n.t("Update available"))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background {
                if selected { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.accentColor) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Enregistrement d'un raccourci

struct ShortcutRecorder: View {
    let action: HotKeyAction
    @ObservedObject var settings = AppSettings.shared
    @State var recording = false
    @State var monitor: Any? = nil

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? L10n.t("Type the shortcut…") : (settings.shortcut(for: action)?.display ?? L10n.t("None")))
                    .font(.system(.body, design: .rounded).weight(.medium))
                    .frame(minWidth: 110)
            }
            .buttonStyle(.glass)
            if !recording && settings.shortcut(for: action) != action.defaultShortcut {
                Button {
                    settings.shortcuts[action.rawValue] = action.defaultShortcut
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .help(L10n.t("Restore default"))
                .accessibilityLabel(L10n.t("Restore default"))
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        HotKeyCenter.shared.unregisterAll()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Échap
                stop()
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard !flags.intersection([.command, .control, .option]).isEmpty else {
                NSSound.beep()
                return nil
            }
            settings.shortcuts[action.rawValue] = Shortcut(
                keyCode: UInt32(event.keyCode),
                modifiers: HotKeyCenter.carbonModifiers(from: flags),
                display: HotKeyCenter.display(for: event)
            )
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            // Réactive tous les raccourcis (y compris si rien n'a changé).
            (NSApp.delegate as? AppDelegate)?.registerHotKeys()
        }
    }
}
