import ServiceManagement
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, contacts, fields, permissions
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return L10n.t("General")
        case .contacts: return L10n.t("Contacts")
        case .fields: return L10n.t("Fields")
        case .permissions: return L10n.t("Permissions")
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .contacts: return "person.crop.rectangle.stack"
        case .fields: return "list.bullet.rectangle"
        case .permissions: return "lock.shield"
        }
    }
}

/// État de la fenêtre de réglages (onglet affiché, autorisations).
/// @Observable plutôt qu'ObservableObject : le sélecteur d'onglets segmenté écrit sa
/// sélection pendant une mise à jour SwiftUI, ce qu'un @Published signale comme erreur.
@MainActor
@Observable
final class SettingsState {
    var tab: SettingsTab = .general
    var accessibility = Permissions.accessibilityGranted
    var launchAtLogin = SMAppService.mainApp.status == .enabled
    var aiAvailability = AIExtractor.availability
    var screenRecording = Permissions.screenRecordingGranted

    /// Ne publie que les valeurs qui ont changé (voir ContactsService.refreshStatus).
    func refresh() {
        let accessibility = Permissions.accessibilityGranted
        let launchAtLogin = SMAppService.mainApp.status == .enabled
        let aiAvailability = AIExtractor.availability
        let screenRecording = Permissions.screenRecordingGranted
        if self.accessibility != accessibility { self.accessibility = accessibility }
        if self.launchAtLogin != launchAtLogin { self.launchAtLogin = launchAtLogin }
        if self.aiAvailability != aiAvailability { self.aiAvailability = aiAvailability }
        if self.screenRecording != screenRecording { self.screenRecording = screenRecording }
    }
}

struct SettingsView: View {
    @Bindable var state: SettingsState

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $state.tab) {
                ForEach(SettingsTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.symbol).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.top, 34)
            .padding(.bottom, 4)

            Group {
                switch state.tab {
                case .general: GeneralSettings(state: state)
                case .contacts: ContactsSettings()
                case .fields: FieldsSettings()
                case .permissions: PermissionsSettings(state: state)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 640, height: 560)
    }
}

// MARK: - Général

private struct GeneralSettings: View {
    var state: SettingsState
    @ObservedObject var settings = AppSettings.shared
    @State var languageChanged = false

    var body: some View {
        Form {
            Section(L10n.t("Keyboard shortcuts")) {
                ForEach(HotKeyAction.allCases) { action in
                    LabeledContent(action.title) {
                        ShortcutRecorder(action: action)
                    }
                }
                Text(L10n.t("Select text anywhere, then press the shortcut. You can also right-click a selection › Services › Create Contact with Recto."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(L10n.t("Analysis")) {
                Toggle(L10n.t("Use Apple Intelligence"), isOn: $settings.useAI)
                Picker(L10n.t("Maximum time"), selection: $settings.aiTimeout) {
                    ForEach(AppSettings.aiTimeoutChoices, id: \.self) { seconds in
                        Text(L10n.f("%d s", seconds)).tag(seconds)
                    }
                }
                .disabled(!settings.useAI)
                switch state.aiAvailability {
                case .available:
                    Label(L10n.t("Available. Everything stays on this Mac."), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                case .unavailable(let reason):
                    Label(reason, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .font(.caption)
                }
                Text(L10n.t("Without Apple Intelligence, Recto uses its local rules: emails, phone numbers and addresses stay reliable, names and job titles are less accurate."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(L10n.t("App")) {
                Toggle(L10n.t("Open at login"), isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { enabled in
                        if enabled { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                        state.refresh()
                    }
                ))
                Picker(L10n.t("Interface language"), selection: Binding(
                    get: { settings.interfaceLanguage },
                    set: { settings.interfaceLanguage = $0; languageChanged = true }
                )) {
                    Text(L10n.t("System")).tag("system")
                    Text("English").tag("en")
                    Text("Français").tag("fr")
                }
                if languageChanged {
                    HStack {
                        Text(L10n.t("The new language applies after relaunching Recto."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.t("Relaunch")) { Self.relaunch() }
                    }
                }
            }
        }
    }

    static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

// MARK: - Contacts

private struct ContactsSettings: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var contacts = ContactsService.shared

    var body: some View {
        Form {
            Section(L10n.t("Destination")) {
                if contacts.isAuthorized {
                    Picker(L10n.t("Default account"), selection: $settings.defaultContainerID) {
                        Text(L10n.t("Same as Contacts")).tag("")
                        ForEach(contacts.accounts) { account in
                            Label { Text(account.name) } icon: { AccountIcon(account: account) }.tag(account.id)
                        }
                    }
                    Text(L10n.t("Only accounts already set up in Contacts are listed. You can change the account on each card before saving."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button(L10n.t("Allow access to Contacts…")) {
                        Task { await contacts.requestAccess() }
                    }
                }
            }

            if contacts.isAuthorized {
                Section(L10n.t("Default group per account")) {
                    ForEach(contacts.accounts) { account in
                        GroupRow(account: account)
                    }
                }
            }

            Section(L10n.t("Phone numbers")) {
                Toggle(L10n.t("Convert to international format"), isOn: $settings.internationalPhones)
                Picker(L10n.t("Default country"), selection: $settings.defaultRegion) {
                    ForEach(CountryResolver.allRegionCodes, id: \.self) { code in
                        Text(verbatim: "\(CountryResolver.flag(for: code))  \(CountryResolver.localizedName(for: code))").tag(code)
                    }
                }
                Text(L10n.t("When a number has no country code, Recto uses the country of the address, then the email or website domain (.fr, .de…), then this default country."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(L10n.t("Cleanup and extras")) {
                Toggle(L10n.t("Fix names written in capitals (DUPONT → Dupont)"), isOn: $settings.fixCapitals)
                Toggle(L10n.t("Add an \u{201C}Added from…\u{201D} date with the source app"), isOn: $settings.addOriginDate)
                Toggle(L10n.t("Use the company logo as contact photo"), isOn: $settings.fetchLogos)
                Text(L10n.t("The logo is downloaded only from the company's own website (the email domain). Personal domains such as gmail.com are ignored. An existing photo is never replaced."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct GroupRow: View {
    let account: AccountInfo
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var contacts = ContactsService.shared

    var body: some View {
        let groups = contacts.groups(inAccount: account.id)
        LabeledContent {
            if account.supportsGroups {
                Picker("", selection: Binding(
                    get: { settings.defaultGroups[account.id] },
                    set: { settings.defaultGroups[account.id] = $0 }
                )) {
                    Text(L10n.t("No group")).tag(String?.none)
                    ForEach(groups) { group in
                        Text(group.name).tag(String?.some(group.id))
                    }
                }
                .labelsHidden()
                .disabled(groups.isEmpty)
                .fixedSize()
            } else {
                Text(L10n.t("Not available"))
                    .foregroundStyle(.secondary)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Label { Text(account.name) } icon: { AccountIcon(account: account) }
                if !account.supportsGroups {
                    Text(L10n.t("Exchange accounts don't support groups on macOS."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if groups.isEmpty {
                    Text(L10n.t("No groups in this account. Create them in the Contacts app."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Champs

private struct FieldsSettings: View {
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        Form {
            Section {
                Text(L10n.t("Choose the fields always shown on a new card. Fields filled by the analysis always appear, and \u{201C}Add Field\u{201D} adds any other one."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(FieldSection.allCases) { section in
                Section(section.title) {
                    ForEach(FieldKind.allCases.filter { $0.section == section }) { kind in
                        Toggle(kind.title, isOn: Binding(
                            get: { settings.template.contains(kind) },
                            set: { on in
                                if on { settings.template.insert(kind) } else { settings.template.remove(kind) }
                            }
                        ))
                    }
                }
            }
            Section {
                Button(L10n.t("Restore default fields")) {
                    settings.template = FieldKind.defaultTemplate
                }
            }
        }
    }
}

// MARK: - Autorisations

private struct PermissionsSettings: View {
    var state: SettingsState
    @ObservedObject var contacts = ContactsService.shared

    var body: some View {
        Form {
            Section {
                PermissionRow(
                    title: L10n.t("Accessibility"),
                    detail: L10n.t("Reads the text selected in other apps when you press the shortcut."),
                    granted: state.accessibility,
                    actionTitle: L10n.t("Open Settings")
                ) {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                }
                PermissionRow(
                    title: L10n.t("Contacts"),
                    detail: L10n.t("Saves cards, lists your accounts and groups, finds duplicates."),
                    granted: contacts.isAuthorized,
                    actionTitle: contacts.status == .notDetermined ? L10n.t("Allow") : L10n.t("Open Settings")
                ) {
                    if contacts.status == .notDetermined {
                        Task { await contacts.requestAccess() }
                    } else {
                        Permissions.openContactsSettings()
                    }
                }
                PermissionRow(
                    title: L10n.t("Apple Intelligence"),
                    detail: availabilityText,
                    granted: state.aiAvailability == .available,
                    actionTitle: L10n.t("Open Settings")
                ) {
                    Permissions.openAppleIntelligenceSettings()
                }
                PermissionRow(
                    title: L10n.t("Screen Recording"),
                    detail: L10n.t("Only for screen area capture. After allowing it, quit and reopen Recto."),
                    granted: state.screenRecording,
                    actionTitle: L10n.t("Open Settings")
                ) {
                    Permissions.requestScreenRecording()
                    Permissions.openScreenRecordingSettings()
                }
            } footer: {
                Text(L10n.t("After rebuilding the app, macOS may ask for Accessibility again: remove Recto from the list and add it back."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(L10n.t("Services menu")) {
                HStack {
                    Text(L10n.t("If \u{201C}Create Contact with Recto\u{201D} is missing from the Services menu, enable it in Keyboard › Keyboard Shortcuts › Services."))
                        .font(.callout)
                    Spacer()
                    Button(L10n.t("Open Settings")) { Permissions.openKeyboardShortcutsSettings() }
                }
            }
        }
    }

    private var availabilityText: String {
        switch state.aiAvailability {
        case .available: return L10n.t("Analyzes names, job titles and companies on this Mac, without sending anything.")
        case .unavailable(let reason): return reason
        }
    }
}

private struct PermissionRow: View {
    let title: String
    let detail: String
    /// `nil` quand l'état ne peut pas être lu.
    let granted: Bool?
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if granted != true {
                Button(actionTitle, action: action)
            }
        }
        .padding(.vertical, 2)
    }

    private var icon: String {
        switch granted {
        case .some(true): return "checkmark.circle.fill"
        case .some(false): return "xmark.circle.fill"
        case .none: return "info.circle"
        }
    }

    private var color: Color {
        switch granted {
        case .some(true): return .green
        case .some(false): return .orange
        case .none: return .secondary
        }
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
