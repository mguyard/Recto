import ServiceManagement
import SwiftUI

// Sections de la fenêtre de réglages (SettingsView). Chaque réglage s'enregistre aussitôt.

/// Tuile des lignes de réglages.
func rowTile(_ symbol: String, _ colors: [Color]) -> AnyView {
    AnyView(AppTile(symbol: symbol, colors: colors, size: 30))
}

/// Texte d'explication sous un groupe.
private struct PaneFootnote: View {
    let text: String
    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.top, -10)
    }
}

/// Titre d'un groupe.
struct PaneSection: View {
    let title: String
    var body: some View {
        Text(title).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.bottom, -12)
    }
}

// MARK: - Général

struct GeneralPane: View {
    var state: SettingsState
    @ObservedObject private var settings = AppSettings.shared
    @State private var languageChanged = false

    var body: some View {
        GlassGroup {
            OnboardingRow(tile: rowTile("power", TilePalette.gray), title: L10n.t("Open at login"),
                          detail: L10n.t("Recto waits in the menu bar, without running anything.")) {
                Toggle("", isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { enabled in
                        if enabled { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                        state.refresh()
                    }
                ))
                .toggleStyle(.switch).labelsHidden()
            }
            OnboardingRow(tile: rowTile("globe", TilePalette.teal), title: L10n.t("Interface language"),
                          detail: L10n.t("The new language applies after relaunching Recto.")) {
                Picker("", selection: Binding(
                    get: { settings.interfaceLanguage },
                    set: { settings.interfaceLanguage = $0; languageChanged = true }
                )) {
                    Text(L10n.t("System")).tag("system")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "Français").tag("fr")
                }
                .labelsHidden().fixedSize()
            }
            OnboardingRow(tile: rowTile("play.rectangle.fill", TilePalette.indigo), title: L10n.t("Welcome tour"),
                          detail: L10n.t("Recto's features and main settings, in eight pages."), divider: false) {
                Button(L10n.t("Show Again")) { AppController.shared.openOnboarding() }.buttonStyle(.glass)
            }
        }
        if languageChanged {
            HStack {
                Text(L10n.t("The new language applies after relaunching Recto.")).font(.callout)
                Spacer()
                Button(L10n.t("Relaunch")) { Self.relaunch() }.buttonStyle(.glassProminent)
            }
            .padding(12)
            .glassEffect(.regular, in: .rect(cornerRadius: 14))
        }
    }

    static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        // Réponse livrée hors du fil principal : la closure ne doit pas hériter de l'isolement
        // de la vue (contrôle à l'exécution du mode Swift 6), d'où le relais vers le fil principal.
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { @Sendable _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

// MARK: - Raccourcis

struct ShortcutsPane: View {
    private let tiles: [HotKeyAction: (String, [Color])] = [
        .analyzeSelection: ("text.cursor", TilePalette.blue),
        .captureArea: ("viewfinder", TilePalette.purple),
        .search: ("magnifyingglass", TilePalette.teal)
    ]

    var body: some View {
        GlassGroup {
            ForEach(HotKeyAction.allCases) { action in
                let tile = tiles[action] ?? ("keyboard", TilePalette.gray)
                OnboardingRow(tile: rowTile(tile.0, tile.1), title: action.title, divider: action != HotKeyAction.allCases.last) {
                    ShortcutRecorder(action: action)
                }
            }
        }
        PaneFootnote(text: L10n.t("Click a shortcut, then type the new combination. You can also right-click a selection › Services › Create Contact with Recto."))
        GlassGroup {
            OnboardingRow(tile: rowTile("contextualmenu.and.cursorarrow", TilePalette.orange), title: L10n.t("Services menu"),
                          detail: L10n.t("If \u{201C}Create Contact with Recto\u{201D} is missing from the Services menu, enable it in Keyboard › Keyboard Shortcuts › Services."),
                          divider: false) {
                Button(L10n.t("Open Settings")) { Permissions.openKeyboardShortcutsSettings() }.buttonStyle(.glass)
            }
        }
    }
}

// MARK: - Analyse

struct AnalysisPane: View {
    var state: SettingsState
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        GlassGroup {
            OnboardingRow(tile: AnyView(AppleIntelligenceTile(size: 30)), title: L10n.t("Use Apple Intelligence"), detail: availability) {
                Toggle("", isOn: $settings.useAI).toggleStyle(.switch).labelsHidden()
            }
            OnboardingRow(tile: rowTile("timer", TilePalette.gray), title: L10n.t("Maximum time"),
                          detail: L10n.t("Beyond that, Recto keeps the local analysis."), divider: false) {
                Picker("", selection: $settings.aiTimeout) {
                    ForEach(AppSettings.aiTimeoutChoices, id: \.self) { seconds in
                        Text(L10n.f("%d s", seconds)).tag(seconds)
                    }
                }
                .labelsHidden().fixedSize()
                .disabled(!settings.useAI)
            }
        }
        PaneFootnote(text: L10n.t("Without Apple Intelligence, Recto uses its local rules: emails, phone numbers and addresses stay reliable, names and job titles are less accurate."))
        if case .unavailable(let reason) = state.aiAvailability {
            OnboardingNotice(symbol: "exclamationmark.triangle.fill", text: reason, tint: .orange)
            Button(L10n.t("Open Settings")) { Permissions.openAppleIntelligenceSettings() }.buttonStyle(.glass)
        }
    }

    private var availability: String {
        switch state.aiAvailability {
        case .available: return L10n.t("Available. Everything stays on this Mac.")
        case .unavailable(let reason): return reason
        }
    }
}

// MARK: - Contacts

struct ContactsPane: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var contacts = ContactsService.shared

    var body: some View {
        if contacts.isAuthorized {
            GlassGroup {
                OnboardingRow(tile: rowTile("tray.full.fill", TilePalette.brown), title: L10n.t("Default account"),
                              detail: L10n.t("Only accounts already set up in Contacts are listed. You can change the account on each card before saving."),
                              divider: false) {
                    Picker("", selection: $settings.defaultContainerID) {
                        Text(L10n.t("Same as Contacts")).tag("")
                        ForEach(contacts.accounts) { account in
                            Label { Text(account.name) } icon: { AccountIcon(account: account) }.tag(account.id)
                        }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            PaneSection(title: L10n.t("Duplicates in other accounts"))
            GlassGroup {
                OnboardingRow(tile: rowTile("trash.fill", TilePalette.orange),
                              title: L10n.t("Cards of the same person in other accounts"),
                              detail: L10n.t("When you save a person who also has a card in another account (iCloud, Google…), Recto can delete those other cards and keep only one. What you check in the combined card is carried over first; notes can't be. Never for the assistant's cards or Approve All."),
                              divider: false) {
                    Picker("", selection: $settings.duplicateCleanup) {
                        ForEach(DuplicateCleanup.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            PaneSection(title: L10n.t("Default group per account"))
            GlassGroup {
                ForEach(contacts.accounts) { account in
                    groupRow(account, last: account.id == contacts.accounts.last?.id)
                }
            }
        } else {
            GlassGroup {
                OnboardingRow(tile: rowTile("person.crop.rectangle.stack.fill", TilePalette.brown), title: L10n.t("Contacts"),
                              detail: L10n.t("Allow access to Contacts to choose the account and group."), divider: false) {
                    Button(L10n.t("Allow")) { Task { await contacts.requestAccess() } }.buttonStyle(.glass)
                }
            }
        }
    }

    private func groupRow(_ account: AccountInfo, last: Bool) -> some View {
        let groups = contacts.groups(inAccount: account.id)
        let detail: String? = !account.supportsGroups
            ? L10n.t("Exchange accounts don't support groups on macOS.")
            : (groups.isEmpty ? L10n.t("No groups in this account. Create them in the Contacts app.") : nil)
        return OnboardingRow(tile: AnyView(AccountIcon(account: account).font(.title3).frame(width: 30, height: 30)),
                             title: account.name, detail: detail, divider: !last) {
            if account.supportsGroups && !groups.isEmpty {
                Picker("", selection: Binding(
                    get: { settings.defaultGroups[account.id] },
                    set: { settings.defaultGroups[account.id] = $0 }
                )) {
                    Text(L10n.t("No group")).tag(String?.none)
                    ForEach(groups) { group in Text(group.name).tag(String?.some(group.id)) }
                }
                .labelsHidden().fixedSize()
            }
        }
    }
}

// MARK: - Numéros

struct PhonesPane: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        GlassGroup {
            OnboardingRow(tile: rowTile("globe", TilePalette.teal), title: L10n.t("Convert to international format"),
                          detail: L10n.t("E.164 standard: +33 6 …")) {
                Toggle("", isOn: $settings.internationalPhones).toggleStyle(.switch).labelsHidden()
            }
            OnboardingRow(tile: rowTile("flag.fill", TilePalette.orange), title: L10n.t("Default country"),
                          detail: L10n.t("When nothing else gives it away."), divider: false) {
                Picker("", selection: $settings.defaultRegion) {
                    ForEach(CountryResolver.allRegionCodes, id: \.self) { code in
                        Text(verbatim: "\(CountryResolver.flag(for: code))  \(CountryResolver.localizedName(for: code))").tag(code)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)
            }
        }
        PaneFootnote(text: L10n.t("When a number has no country code, Recto uses the country of the address, then the email or website domain (.fr, .de…), then this default country."))
    }
}

// MARK: - Nettoyage et compléments

struct ExtrasPane: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        GlassGroup {
            OnboardingRow(tile: rowTile("textformat", TilePalette.purple), title: L10n.t("Fix names written in capitals"),
                          detail: L10n.t("DUPONT → Dupont")) {
                Toggle("", isOn: $settings.fixCapitals).toggleStyle(.switch).labelsHidden()
            }
            OnboardingRow(tile: rowTile("calendar", TilePalette.orange), title: L10n.t("Add an \u{201C}Added from…\u{201D} date"),
                          detail: L10n.t("Keeps track of the app the card came from.")) {
                Toggle("", isOn: $settings.addOriginDate).toggleStyle(.switch).labelsHidden()
            }
            OnboardingRow(tile: rowTile("photo.fill", TilePalette.teal), title: L10n.t("Use the company logo as contact photo"),
                          detail: L10n.t("Off by default: the only option that uses the network."), divider: false) {
                Toggle("", isOn: $settings.fetchLogos).toggleStyle(.switch).labelsHidden()
            }
        }
        PaneFootnote(text: L10n.t("The logo is downloaded only from the company's own website (the email domain, or the site it redirects to). Personal domains such as gmail.com are ignored. An existing photo is never replaced."))
    }
}

// MARK: - Champs

struct FieldsPane: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        Text(L10n.t("Choose the fields always shown on a new card. Fields filled by the analysis always appear, and \u{201C}Add Field\u{201D} adds any other one."))
            .font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        ForEach(FieldSection.allCases) { section in
            let kinds = FieldKind.allCases.filter { $0.section == section }
            PaneSection(title: section.title)
            GlassGroup {
                ForEach(kinds) { kind in
                    OnboardingRow(title: kind.title, divider: kind != kinds.last) {
                        Toggle("", isOn: Binding(
                            get: { settings.template.contains(kind) },
                            set: { on in
                                if on { settings.template.insert(kind) } else { settings.template.remove(kind) }
                            }
                        ))
                        .toggleStyle(.switch).controlSize(.small).labelsHidden()
                    }
                }
            }
        }
        Button(L10n.t("Restore default fields")) { settings.template = FieldKind.defaultTemplate }
            .buttonStyle(.glass)
    }
}

// MARK: - Autorisations

struct PermissionsPane: View {
    var state: SettingsState
    @ObservedObject private var contacts = ContactsService.shared

    var body: some View {
        GlassGroup {
            OnboardingRow(tile: rowTile("accessibility", TilePalette.blue), title: L10n.t("Accessibility"),
                          detail: L10n.t("Reads the text selected in other apps when you press the shortcut.")) {
                status(state.accessibility, required: true) {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                }
            }
            OnboardingRow(tile: rowTile("person.crop.rectangle.stack.fill", TilePalette.brown), title: L10n.t("Contacts"),
                          detail: L10n.t("Saves cards, lists your accounts and groups, finds duplicates.")) {
                status(contacts.isAuthorized, required: true,
                       title: contacts.status == .notDetermined ? L10n.t("Allow") : L10n.t("Open Settings")) {
                    if contacts.status == .notDetermined {
                        Task { await contacts.requestAccess() }
                    } else {
                        Permissions.openContactsSettings()
                    }
                }
            }
            OnboardingRow(tile: AnyView(AppleIntelligenceTile(size: 30)), title: L10n.t("Apple Intelligence"),
                          detail: aiDetail) {
                status(state.aiAvailability == .available, required: false) { Permissions.openAppleIntelligenceSettings() }
            }
            OnboardingRow(tile: rowTile("rectangle.dashed.badge.record", TilePalette.purple), title: L10n.t("Screen Recording"),
                          detail: L10n.t("Only for screen area capture. After allowing it, quit and reopen Recto.")) {
                status(state.screenRecording, required: false) {
                    Permissions.requestScreenRecording()
                    Permissions.openScreenRecordingSettings()
                }
            }
            // État lisible seulement quand l'app Contacts est ouverte : macOS le demande au premier usage.
            OnboardingRow(tile: rowTile("gearshape.2.fill", TilePalette.gray), title: L10n.t("Automation › Contacts"),
                          detail: L10n.t("Only to update a card that has a note, such as an Exchange card: macOS doesn't let Recto change it, so the Contacts app does. macOS asks the first time."),
                          divider: false) {
                if state.contactsAutomation == true {
                    status(true, required: false) {}
                } else {
                    Button(L10n.t("Open Settings")) { Permissions.openAutomationSettings() }.buttonStyle(.glass)
                }
            }
        }
        PaneFootnote(text: L10n.t("After rebuilding the app, macOS may ask for Accessibility again: remove Recto from the list and add it back."))
    }

    private var aiDetail: String {
        switch state.aiAvailability {
        case .available: return L10n.t("Analyzes names, job titles and companies on this Mac, without sending anything.")
        case .unavailable(let reason): return reason
        }
    }

    @ViewBuilder
    private func status(_ granted: Bool, required: Bool, title: String = L10n.t("Open Settings"), action: @escaping () -> Void) -> some View {
        if granted {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white, LinearGradient(colors: [Color(rgb: 0x4CD97B), Color(rgb: 0x0E9F9A)],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                .accessibilityLabel(L10n.t("Allowed"))
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                PermissionTag(text: required ? L10n.t("Required") : L10n.t("Optional"), tint: required ? .orange : .secondary)
                Button(title, action: action).buttonStyle(.glass).controlSize(.small)
            }
        }
    }
}

// MARK: - À propos

struct AboutPane: View {
    @ObservedObject private var settings = AppSettings.shared
    private var updates = UpdateChecker.shared

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                .shadow(color: .black.opacity(0.22), radius: 10, y: 8)
                .accessibilityHidden(true)
            Text(verbatim: "Recto").font(.system(size: 26, weight: .heavy))
            Text(L10n.f("Version %@", UpdateChecker.currentDisplayVersion)).foregroundStyle(.secondary).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)

        updateCard

        GlassGroup {
            OnboardingRow(tile: rowTile("arrow.down.circle.fill", TilePalette.blue), title: L10n.t("Check for updates automatically"),
                          detail: L10n.t("At launch, then at most once a day. Only the public list of releases is read on GitHub.")) {
                Toggle("", isOn: $settings.autoCheckUpdates).toggleStyle(.switch).labelsHidden()
            }
            OnboardingRow(tile: rowTile("testtube.2", TilePalette.indigo), title: L10n.t("Receive beta versions"),
                          detail: UpdateChecker.isRunningBeta
                              ? L10n.t("You are using a beta version: the next betas and the stable version are offered.")
                              : L10n.t("Try new features before everyone else. A beta may contain bugs: your feedback helps fix them."),
                          divider: false) {
                Toggle("", isOn: $settings.receiveBetaUpdates).toggleStyle(.switch).labelsHidden()
            }
        }
        .onChange(of: settings.receiveBetaUpdates) { _, _ in updates.betaPreferenceChanged() }

        HStack(spacing: 10) {
            Button(L10n.t("Project on GitHub")) { NSWorkspace.shared.open(URL(string: "https://github.com/mguyard/Recto")!) }
            Button(L10n.t("Report a Problem")) { NSWorkspace.shared.open(URL(string: "https://github.com/mguyard/Recto/issues/new/choose")!) }
            Button(L10n.t("GPL-3.0 License")) { NSWorkspace.shared.open(URL(string: "https://github.com/mguyard/Recto/blob/main/LICENSE")!) }
        }
        .buttonStyle(.glass)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var updateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) { updateSummary }
            // Installation Homebrew : la commande à lancer, sur toute la largeur, à copier.
            if updates.available != nil && UpdateChecker.installedWithHomebrew {
                HomebrewCommand(command: UpdateChecker.homebrewUpgradeCommand)
            }
        }
        .padding(16)
        .glassEffect(.regular.tint(updates.available != nil ? Color(rgb: 0x6B5CF6).opacity(0.25) : .clear),
                     in: .rect(cornerRadius: 18))

        // Nouvelle recherche possible même quand une version est annoncée (elle a pu être retirée).
        if updates.available != nil {
            HStack(spacing: 8) {
                Text(lastCheckText).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if updates.isChecking {
                    ProgressView().controlSize(.small)
                } else {
                    Button(L10n.t("Check Now")) { Task { await updates.check() } }
                        .buttonStyle(.glass).controlSize(.small)
                }
            }
            .padding(.horizontal, 6)
            .padding(.top, -8)
        }
    }

    /// Ligne principale de la carte : version disponible, ou état de la dernière recherche.
    @ViewBuilder
    private var updateSummary: some View {
        if let release = updates.available {
            AppTile(symbol: "arrow.down", colors: TilePalette.indigo, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.f("Recto %@ is available", release.displayVersion)).font(.headline)
                Button(L10n.t("See What's New")) { NSWorkspace.shared.open(release.url) }
                    .buttonStyle(.link).font(.callout)
            }
            Spacer()
            if !UpdateChecker.installedWithHomebrew {
                Button(L10n.t("Download")) { updates.openDownload() }.buttonStyle(.glassProminent)
            }
        } else {
            Image(systemName: updates.failed ? "wifi.exclamationmark" : "checkmark.circle.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white, updates.failed ? AnyShapeStyle(Color.orange)
                                 : AnyShapeStyle(LinearGradient(colors: [Color(rgb: 0x4CD97B), Color(rgb: 0x0E9F9A)],
                                                                startPoint: .topLeading, endPoint: .bottomTrailing)))
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(updates.failed ? L10n.t("Couldn't check for updates") : L10n.t("Recto is up to date")).font(.headline)
                Text(lastCheckText).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if updates.isChecking {
                ProgressView().controlSize(.small)
            } else {
                Button(L10n.t("Check Now")) { Task { await updates.check() } }.buttonStyle(.glass)
            }
        }
    }

    private var lastCheckText: String {
        guard let date = updates.lastCheck else { return L10n.t("Never checked") }
        return L10n.f("Last checked: %@", date.formatted(date: .abbreviated, time: .shortened))
    }
}

/// Commande Homebrew de mise à jour, sélectionnable, avec un bouton qui la copie.
/// L'icône devient une coche pendant 1,5 s pour confirmer la copie.
private struct HomebrewCommand: View {
    let command: String
    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: command)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(action: copy) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .help(copied ? L10n.t("Copied") : L10n.t("Copy the command"))
            .accessibilityLabel(copied ? L10n.t("Copied") : L10n.t("Copy the command"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: .rect(cornerRadius: 8))
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        withAnimation { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { copied = false }
        }
    }
}
