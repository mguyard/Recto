import ServiceManagement
import SwiftUI

// Les neuf pages de la présentation. Chaque réglage modifié ici est enregistré aussitôt,
// comme dans la fenêtre de réglages.

/// Texte et réglages à gauche, démonstration à droite. Toutes les pages ont la même taille.
/// À gauche : l'en-tête en haut, le dernier bloc calé en bas (aligné sur le bas de la
/// démonstration), les autres centrés entre les deux. À droite : les blocs répartis sur la
/// hauteur, avec des écarts plafonnés pour qu'ils restent liés.
struct OnboardingPageLayout<Left: View, Right: View>: View {
    let caption: DemoCaption
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            Group(subviews: left) { blocks in
                VStack(alignment: .leading, spacing: 0) {
                    if let header = blocks.first { header }
                    Spacer(minLength: 16)
                    if blocks.count > 2 {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(blocks[1..<(blocks.count - 1)]) { $0 }
                        }
                        Spacer(minLength: 16)
                    }
                    if blocks.count > 1, let last = blocks.last { last.fixedSize(horizontal: false, vertical: true) }
                }
            }
            .frame(width: 380, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)

            VStack(spacing: 0) {
                caption
                Spacer(minLength: 14)
                Group(subviews: right) { blocks in
                    VStack(spacing: 0) {
                        // Chaque bloc garde sa hauteur naturelle (aucun texte tronqué).
                        ForEach(blocks) { block in
                            block.fixedSize(horizontal: false, vertical: true)
                            if block.id != blocks.last?.id {
                                Spacer(minLength: 16).frame(maxHeight: 44)
                            }
                        }
                    }
                }
                Spacer(minLength: 14)
            }
            .padding(22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassEffect(.regular.tint(.white.opacity(0.08)), in: .rect(cornerRadius: 26))
        }
    }
}

/// Icône, titre et texte d'introduction d'une page. Hauteur fixe pour l'icône et le titre :
/// titre et texte d'introduction sont à la même place sur toutes les pages.
struct PageHeader<Icon: View>: View {
    @ViewBuilder var icon: Icon
    let title: String
    let lead: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                icon
                    .frame(width: 64, height: 64)
                Text(title)
                    .font(.system(size: 25, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(height: 64)
            Text(lead)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Démonstration rejouable : légende et bouton « Rejouer ».
struct DemoCaption: View {
    let title: String
    var trailing: String? = nil
    var replay: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.secondary).tracking(0.6)
            Spacer()
            if let trailing {
                Text(trailing).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            if let replay {
                Button(L10n.t("Replay"), systemImage: "arrow.clockwise", action: replay)
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
            }
        }
    }
}

/// Icône de Recto qui flotte doucement, avec deux étincelles.
struct RectoIcon: View {
    var size: CGFloat = 84
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var twinkle = false
    @State private var floating = false

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .offset(y: floating ? -size * 0.06 : 0)
            .rotationEffect(.degrees(floating ? -2 : 0))
            .shadow(color: .black.opacity(0.22), radius: size * 0.08, y: size * 0.06)
            .overlay(alignment: .topTrailing) { sparkle(size * 0.2).offset(x: size * 0.08, y: -size * 0.06) }
            .overlay(alignment: .bottomLeading) { sparkle(size * 0.13).offset(x: -size * 0.04, y: -size * 0.12) }
            .padding(size * 0.1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.2).repeatForever()) { twinkle = true }
                withAnimation(.easeInOut(duration: 2.5).repeatForever()) { floating = true }
            }
            .accessibilityHidden(true)
    }

    private func sparkle(_ side: CGFloat) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: side, weight: .bold))
            .foregroundStyle(Color(rgb: 0xFFD75E))
            .shadow(color: Color(rgb: 0xFFD75E).opacity(0.8), radius: 4)
            .scaleEffect(twinkle ? 0.6 : 1)
            .rotationEffect(.degrees(twinkle ? 20 : 0))
    }
}

/// Petite tuile pour les lignes de réglages.
func smallTile(_ symbol: String, _ colors: [Color], size: CGFloat = 30) -> AnyView {
    AnyView(AppTile(symbol: symbol, colors: colors, size: size))
}

// MARK: - 1. Bienvenue

struct WelcomePage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback = AnalysisPlayback()
    @State private var replay = 0

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("Demo")) { replay += 1 }) {
            PageHeader(icon: { RectoIcon(size: 52) },
                       title: L10n.t("A signature becomes a contact card"),
                       lead: L10n.t("Select a signature, a business card or a list of attendees: Recto fills in the card. You review it, then save."))
            GlassGroup {
                OnboardingRow(tile: smallTile("hand.raised.fill", TilePalette.blue), title: L10n.t("Everything stays on this Mac"),
                              detail: L10n.t("Local rules, then Apple Intelligence on device. No text is sent anywhere.")) { EmptyView() }
                OnboardingRow(tile: smallTile("arrow.uturn.backward", TilePalette.orange), title: L10n.t("Nothing is saved without you"),
                              detail: L10n.t("You review the card, and saving can be undone for a few seconds.")) { EmptyView() }
                OnboardingRow(tile: smallTile("sparkles", TilePalette.purple), title: L10n.t("Two minutes to get started"),
                              detail: L10n.t("You can show this tour again in Settings › General."), divider: false) { EmptyView() }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t("Recto reads"))
                    .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                GridRow {
                    source("signature", TilePalette.blue, L10n.t("Email signatures"))
                    source("person.crop.rectangle.fill", TilePalette.orange, L10n.t("Business cards"))
                }
                GridRow {
                    source("person.3.fill", TilePalette.green, L10n.t("Attendee lists"))
                    source("qrcode", TilePalette.indigo, L10n.t("Contact QR codes"))
                }
                GridRow {
                    source("doc.richtext.fill", TilePalette.pink, L10n.t("Images and PDFs"))
                    source("person.text.rectangle.fill", TilePalette.brown, L10n.t("vCard files"))
                }
                }
            }
        } right: {
            SourceText(lines: OnboardingSample.lines, selected: playback.selectedLines)
            Image(systemName: "arrow.down").font(.body.weight(.bold)).foregroundStyle(.secondary).accessibilityHidden(true)
            DemoCard(playback: playback)
        }
        .task(id: replay) { await playback.play(lineCount: OnboardingSample.lines.count, ai: true, reduceMotion: reduceMotion) }
    }

    private func source(_ symbol: String, _ colors: [Color], _ text: String) -> some View {
        HStack(spacing: 8) {
            AppTile(symbol: symbol, colors: colors, size: 24)
            Text(text).font(.callout)
        }
    }
}

// MARK: - 2. Captures

struct CapturePage: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("In Mail"))) {
            PageHeader(icon: { AppTile(symbol: "text.cursor", colors: TilePalette.blue) },
                       title: L10n.t("Wherever the text is, one shortcut is enough"),
                       lead: L10n.t("Recto lives in the menu bar. Select text in any app, then press the shortcut."))
            VStack(alignment: .leading, spacing: 8) {
            GlassGroup {
                let tiles: [HotKeyAction: AnyView] = [
                    .analyzeSelection: smallTile("text.cursor", TilePalette.blue),
                    .captureArea: smallTile("viewfinder", TilePalette.purple),
                    .search: smallTile("magnifyingglass", TilePalette.teal)
                ]
                ForEach(HotKeyAction.allCases) { action in
                    OnboardingRow(tile: tiles[action], title: action.title, divider: action != HotKeyAction.allCases.last) {
                        ShortcutRecorder(action: action)
                    }
                }
            }
            Text(L10n.t("Click a shortcut to change it."))
                .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 10) {
                way("iphone", TilePalette.gray, L10n.t("Photograph a business card with your iPhone, from the Recto menu"))
                way("arrow.down.doc.fill", TilePalette.pink, L10n.t("Drop text, an image or a vCard on the menu bar icon"))
                way("contextualmenu.and.cursorarrow", TilePalette.orange, L10n.t("Right-click a selection › Services › Create Contact with Recto"))
                way("qrcode", TilePalette.indigo, L10n.t("Contact QR codes are read too, on screen or in an image"))
                way("minus", TilePalette.yellow, L10n.t("No time to review? The yellow button (⌘M) keeps the card for later, even if you quit Recto."))
            }
        } right: {
            CaptureDemo(shortcut: settings.shortcut(for: .analyzeSelection)?.display ?? "⌃⌘C")
        }
    }

    private func way(_ symbol: String, _ colors: [Color], _ text: String) -> some View {
        HStack(spacing: 10) {
            AppTile(symbol: symbol, colors: colors, size: 24)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 3. Autorisations

struct PermissionsPage: View {
    var model: OnboardingModel
    @ObservedObject private var contacts = ContactsService.shared

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("Live status"),
                                                  trailing: L10n.f("%lld of %lld allowed", model.grantedCount, 4))) {
            PageHeader(icon: { AppTile(symbol: "lock.shield.fill", colors: TilePalette.green) },
                       title: L10n.t("Four permissions, given once"),
                       lead: L10n.t("macOS asks for your consent for each one. The first two are required; the others are only used by some features."))
            ShrinkToFit(height: 150) {
                HaloIllustration(symbol: "checkmark.shield.fill", colors: [Color(rgb: 0x4CD97B), Color(rgb: 0x0E9F9A)], palette: true)
            }
            VStack(spacing: 12) {
                OnboardingNotice(symbol: "hand.raised.fill",
                                 text: L10n.t("Recto only reads the text you select, when you press the shortcut. Nothing runs in the background."))
                if model.warnedAboutPermissions, let missing = model.missingPermissionNames {
                    OnboardingNotice(symbol: "exclamationmark.triangle.fill",
                                     text: L10n.f("Without %@, Recto can't work. You can allow it later in Settings › Permissions.", missing),
                                     tint: .orange)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        } right: {
                OnboardingRow(tile: smallTile("accessibility", TilePalette.blue, size: 38), title: L10n.t("Accessibility"),
                              detail: L10n.t("Reads the text selected in other apps when you press the shortcut."), divider: false, large: true) {
                    status(granted: model.accessibility, need: .required) {
                        Permissions.requestAccessibility()
                        Permissions.openAccessibilitySettings()
                    }
                }
                OnboardingRow(tile: smallTile("person.crop.rectangle.stack.fill", TilePalette.brown, size: 38), title: L10n.t("Contacts"),
                              detail: L10n.t("Saves cards, lists your accounts and groups, finds duplicates."), divider: false, large: true) {
                    status(granted: contacts.isAuthorized, need: .required,
                           title: contacts.status == .notDetermined ? L10n.t("Allow") : L10n.t("Open Settings")) {
                        if contacts.status == .notDetermined {
                            Task { await contacts.requestAccess() }
                        } else {
                            Permissions.openContactsSettings()
                        }
                    }
                }
                OnboardingRow(tile: smallTile("rectangle.dashed.badge.record", TilePalette.purple, size: 38), title: L10n.t("Screen Recording"),
                              detail: L10n.t("Only for screen area capture. After allowing it, quit and reopen Recto."), divider: false, large: true) {
                    status(granted: model.screenRecording, need: .optional) {
                        Permissions.requestScreenRecording()
                        Permissions.openScreenRecordingSettings()
                    }
                }
                OnboardingRow(tile: smallTile("gearshape.2.fill", TilePalette.gray, size: 38), title: L10n.t("Automation › Contacts"),
                              detail: L10n.t("Only to update a card that has a note, such as an Exchange card: macOS doesn't let Recto change it, so the Contacts app does. macOS asks the first time."),
                              divider: false, large: true) {
                    if model.contactsAutomation == true {
                        status(granted: true, need: .optional) {}
                    } else {
                        PermissionTag(text: L10n.t("When needed"), tint: .secondary)
                    }
                }
        }
    }

    private enum Need { case required, optional }

    @ViewBuilder
    private func status(granted: Bool, need: Need, title: String = L10n.t("Open Settings"), action: @escaping () -> Void) -> some View {
        if granted {
            // Même dégradé vert que le bouclier de la page.
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white, LinearGradient(colors: [Color(rgb: 0x4CD97B), Color(rgb: 0x0E9F9A)],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(L10n.t("Allowed"))
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                PermissionTag(text: need == .required ? L10n.t("Required") : L10n.t("Optional"),
                              tint: need == .required ? .orange : .secondary)
                Button(title, action: action).buttonStyle(.glass).controlSize(.small)
            }
        }
    }
}

/// Grand symbole en dégradé entouré de deux halos qui respirent.
struct HaloIllustration: View {
    let symbol: String
    let colors: [Color]
    /// Symbole à deux couches (bouclier et coche) : la seconde en blanc.
    var palette = false
    var size: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        let gradient = LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        ZStack {
            Circle().fill(gradient).opacity(0.12).frame(width: size, height: size).scaleEffect(breathe ? 1.06 : 0.96)
            Circle().fill(gradient).opacity(0.18).frame(width: size * 0.73, height: size * 0.73).scaleEffect(breathe ? 0.97 : 1.03)
            Group {
                if palette {
                    Image(systemName: symbol).symbolRenderingMode(.palette).foregroundStyle(.white, gradient)
                } else {
                    Image(systemName: symbol).foregroundStyle(gradient)
                }
            }
            .font(.system(size: size * 0.43, weight: .semibold))
            .shadow(color: (colors.last ?? .black).opacity(0.4), radius: 10, y: 6)
        }
        .frame(height: size)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever()) { breathe = true }
        }
        .accessibilityHidden(true)
    }
}

struct PermissionTag: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(tint.opacity(0.15), in: .capsule)
            .fixedSize()
    }
}

// MARK: - 4. Analyse

struct AnalysisPage: View {
    var model: OnboardingModel
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback = AnalysisPlayback()
    @State private var replay = 0

    private var aiAvailable: Bool { model.aiAvailability == .available }

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("Card being analyzed")) { replay += 1 }) {
            PageHeader(icon: { AppleIntelligenceTile() },
                       title: L10n.t("Local rules, then Apple Intelligence"),
                       lead: L10n.t("Two passes, both on this Mac: rules first, then Apple Intelligence."))
            GlassGroup {
                OnboardingRow(tile: smallTile("checkmark", TilePalette.green), title: L10n.t("Local rules"),
                              detail: L10n.t("Emails, phone numbers, addresses and websites. Instant, always available.")) { EmptyView() }
                OnboardingRow(tile: AnyView(AppleIntelligenceTile(size: 28)), title: L10n.t("Apple Intelligence"),
                              detail: L10n.t("Names, job titles and companies. A few seconds, without sending anything."), divider: false) { EmptyView() }
            }
            GlassGroup {
                OnboardingRow(tile: smallTile("power", TilePalette.indigo), title: L10n.t("Use Apple Intelligence"), detail: availabilityText) {
                    Toggle("", isOn: $settings.useAI).toggleStyle(.switch).labelsHidden()
                }
                OnboardingRow(tile: smallTile("timer", TilePalette.gray), title: L10n.t("Maximum time"),
                              detail: L10n.t("Beyond that, Recto keeps the local analysis."), divider: false) {
                    Picker("", selection: $settings.aiTimeout) {
                        ForEach(AppSettings.aiTimeoutChoices, id: \.self) { seconds in
                            Text(L10n.f("%d s", seconds)).tag(seconds)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .disabled(!settings.useAI)
                }
            }
            OnboardingNotice(symbol: "checkmark.shield.fill",
                             text: L10n.t("The AI invents nothing: every value it suggests must appear in the original text, otherwise Recto drops it."))
        } right: {
            SourceText(lines: ["CLAIRE MARTIN | Responsable des achats",
                               "Groupe Hexagone — 12 rue de l'Exemple, 75011 Paris",
                               "T 01 99 00 12 34 · claire.martin@groupe-hexagone.example"],
                       selected: playback.selectedLines)
            KeyCaps(display: settings.shortcut(for: .analyzeSelection)?.display ?? "⌃⌘C", pressed: playback.keysPressed)
                .frame(height: 26)
            DemoCard(playback: playback, aiEnabled: settings.useAI && aiAvailable)
        }
        .task(id: "\(replay)-\(settings.useAI)") {
            await playback.play(lineCount: 3, ai: settings.useAI && aiAvailable, reduceMotion: reduceMotion)
        }
    }

    private var availabilityText: String {
        switch model.aiAvailability {
        case .available: return L10n.t("Available. Everything stays on this Mac.")
        case .unavailable(let reason): return reason
        }
    }
}

// MARK: - 5. Enregistrement

struct DestinationPage: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var contacts = ContactsService.shared

    private var account: AccountInfo? {
        contacts.account(withID: contacts.resolvedDefaultAccountID(preferred: settings.defaultContainerID))
    }

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("Card with a duplicate"))) {
            PageHeader(icon: { AppTile(symbol: "person.crop.rectangle.stack.fill", colors: TilePalette.brown) },
                       title: L10n.t("The right account, no duplicates"),
                       lead: L10n.t("Choose where new cards go. If the person is already in Contacts, Recto offers to complete their card."))
            GlassGroup {
                if contacts.isAuthorized {
                    OnboardingRow(tile: smallTile("tray.full.fill", TilePalette.blue), title: L10n.t("Default account"),
                                  detail: L10n.t("You can change it on each card.")) {
                        Picker("", selection: $settings.defaultContainerID) {
                            Text(L10n.t("Same as Contacts")).tag("")
                            ForEach(contacts.accounts) { account in
                                Label { Text(account.name) } icon: { AccountIcon(account: account) }.tag(account.id)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    groupRow
                    // Court : la page doit tenir dans la fenêtre de la présentation.
                    OnboardingRow(tile: smallTile("trash.fill", TilePalette.orange), title: L10n.t("Other accounts"),
                                  detail: L10n.t("One card per person"), divider: false) {
                        Picker("", selection: $settings.duplicateCleanup) {
                            ForEach(DuplicateCleanup.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                } else {
                    OnboardingRow(tile: smallTile("person.crop.rectangle.stack.fill", TilePalette.brown), title: L10n.t("Contacts"),
                                  detail: L10n.t("Allow access to Contacts to choose the account and group."), divider: false) {
                        Button(L10n.t("Allow")) { Task { await contacts.requestAccess() } }.buttonStyle(.glass)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("Recto spots a duplicate by"))
                .font(.caption.weight(.bold)).foregroundStyle(.secondary)
            GlassGroup {
                OnboardingRow(tile: smallTile("envelope.fill", TilePalette.blue), title: L10n.t("The same email address")) { EmptyView() }
                OnboardingRow(tile: smallTile("phone.fill", TilePalette.green), title: L10n.t("The same phone number"),
                              detail: L10n.t("Except switchboard, fax and pager numbers, shared by a whole company.")) { EmptyView() }
                OnboardingRow(tile: smallTile("person.fill", TilePalette.orange), title: L10n.t("The same first and last name"), divider: false) { EmptyView() }
            }
            }
        } right: {
            DuplicateDemo(accountName: account?.name ?? "iCloud")
        }
    }

    @ViewBuilder
    private var groupRow: some View {
        if let account {
            let groups = contacts.groups(inAccount: account.id)
            OnboardingRow(tile: smallTile("person.2.fill", TilePalette.teal), title: L10n.t("Default group"),
                          detail: account.supportsGroups
                              ? (groups.isEmpty ? L10n.t("No groups in this account. Create them in the Contacts app.") : account.name)
                              : L10n.t("Exchange accounts don't support groups on macOS.")) {
                if account.supportsGroups && !groups.isEmpty {
                    Picker("", selection: Binding(
                        get: { settings.defaultGroups[account.id] },
                        set: { settings.defaultGroups[account.id] = $0 }
                    )) {
                        Text(L10n.t("No group")).tag(String?.none)
                        ForEach(groups) { group in Text(group.name).tag(String?.some(group.id)) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }
}

// MARK: - 6. Numéros

struct PhonesPage: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("As written → as saved"))) {
            PageHeader(icon: { AppTile(symbol: "phone.fill", colors: TilePalette.green) },
                       title: L10n.t("Numbers you can dial anywhere"),
                       lead: L10n.t("Recto adds the country code, so the numbers can be dialed from anywhere."))
            ShrinkToFit(height: 104) {
                HaloIllustration(symbol: "globe.europe.africa.fill", colors: [Color(rgb: 0x40E0D0), Color(rgb: 0x1F6BFF)], size: 104)
            }
            VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("Where Recto looks for the country, in order"))
                .font(.caption.weight(.bold)).foregroundStyle(.secondary)
            GlassGroup {
                OnboardingRow(tile: AnyView(PermissionTag(text: L10n.t("Address"), tint: .orange).frame(width: 70, alignment: .leading)),
                              title: L10n.t("The country of the address")) { EmptyView() }
                OnboardingRow(tile: AnyView(PermissionTag(text: L10n.t("Domain"), tint: .teal).frame(width: 70, alignment: .leading)),
                              title: L10n.t("The email or website domain (.fr, .de…)")) { EmptyView() }
                OnboardingRow(tile: AnyView(PermissionTag(text: L10n.t("Default"), tint: .gray).frame(width: 70, alignment: .leading)),
                              title: L10n.t("Your default country, set below"), divider: false) { EmptyView() }
            }
            }
            GlassGroup {
                OnboardingRow(tile: smallTile("globe", TilePalette.teal), title: L10n.t("Convert to international format"),
                              detail: L10n.t("E.164 standard: +33 6 …")) {
                    Toggle("", isOn: $settings.internationalPhones).toggleStyle(.switch).labelsHidden()
                }
                OnboardingRow(tile: smallTile("flag.fill", TilePalette.orange), title: L10n.t("Default country"),
                              detail: L10n.t("When nothing else gives it away."), divider: false) {
                    Picker("", selection: $settings.defaultRegion) {
                        ForEach(CountryResolver.allRegionCodes, id: \.self) { code in
                            Text(verbatim: "\(CountryResolver.flag(for: code))  \(CountryResolver.localizedName(for: code))").tag(code)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 170)
                }
            }
        } right: {
            PhonesDemo(international: settings.internationalPhones, defaultRegion: settings.defaultRegion)
        }
    }
}

// MARK: - 7. Finitions

struct ExtrasPage: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("Signature received in Mail"))) {
            PageHeader(icon: { AppTile(symbol: "wand.and.stars", colors: TilePalette.pink) },
                       title: L10n.t("A tidy card from the start"),
                       lead: L10n.t("Applied when you save: names written properly, a trace of where the card came from, and the company logo if you want it."))
            ShrinkToFit(height: 140) {
                LogoFetchAnimation(enabled: settings.fetchLogos)
            }
            GlassGroup {
                OnboardingRow(tile: smallTile("textformat", TilePalette.purple), title: L10n.t("Fix names written in capitals"),
                              detail: L10n.t("DUPONT → Dupont")) {
                    Toggle("", isOn: $settings.fixCapitals).toggleStyle(.switch).labelsHidden()
                }
                OnboardingRow(tile: smallTile("calendar", TilePalette.orange), title: L10n.t("Add an \u{201C}Added from…\u{201D} date"),
                              detail: L10n.t("Keeps track of the app the card came from.")) {
                    Toggle("", isOn: $settings.addOriginDate).toggleStyle(.switch).labelsHidden()
                }
                OnboardingRow(tile: smallTile("photo.fill", TilePalette.teal), title: L10n.t("Use the company logo as contact photo"),
                              detail: L10n.t("Off by default: the only option that uses the network."), divider: false) {
                    Toggle("", isOn: $settings.fetchLogos).toggleStyle(.switch).labelsHidden()
                }
            }
            OnboardingNotice(symbol: "lock.shield.fill",
                             text: L10n.t("The logo is downloaded only from the company's own website (the email domain, or the site it redirects to). Personal domains such as gmail.com are ignored. An existing photo is never replaced."))
        } right: {
            ExtrasDemo(fixCapitals: settings.fixCapitals, addDate: settings.addOriginDate, logo: settings.fetchLogos)
        }
    }
}

// MARK: - 8. Prêt

/// Dernière page : on essaie Recto pour de vrai, avec ses propres raccourcis, sur une
/// signature d'exemple sélectionnable.
struct ReadyPage: View {
    var model: OnboardingModel
    @ObservedObject private var settings = AppSettings.shared
    @State private var signature = SampleSignatureField()

    private func keys(_ action: HotKeyAction) -> String {
        settings.shortcut(for: action)?.display ?? L10n.t("None")
    }

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("Try it for real"))) {
            PageHeader(icon: { RectoIcon(size: 52) },
                       title: L10n.t("Recto is ready"),
                       lead: L10n.t("Your turn: try Recto on the sample signature, with your own shortcuts. Nothing is saved until you click Save."))
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("Your shortcuts"))
                    .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                GlassGroup {
                    let tiles: [HotKeyAction: AnyView] = [
                        .analyzeSelection: smallTile("text.cursor", TilePalette.blue),
                        .captureArea: smallTile("viewfinder", TilePalette.purple),
                        .search: smallTile("magnifyingglass", TilePalette.teal)
                    ]
                    ForEach(HotKeyAction.allCases) { action in
                        OnboardingRow(tile: tiles[action], title: action.title, divider: action != HotKeyAction.allCases.last) {
                            KeyCaps(display: keys(action))
                        }
                    }
                }
            }
            GlassGroup {
                OnboardingRow(tile: smallTile("power", TilePalette.gray), title: L10n.t("Open at login"),
                              detail: L10n.t("Recto waits in the menu bar, without running anything.")) {
                    Toggle("", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                        .toggleStyle(.switch).labelsHidden()
                }
                OnboardingRow(tile: smallTile("square.stack.3d.up.fill", [Color(rgb: 0xFF6B9A), Color(rgb: 0x5E5CE6)]),
                              title: L10n.t("Shortcuts app"),
                              detail: L10n.t("Four Recto actions to automate: a batch of cards after a trade show, meeting attendees…"),
                              divider: false) {
                    Button(L10n.t("Open")) { OnboardingModel.openShortcutsApp() }.buttonStyle(.glass)
                }
            }
        } right: {
            VStack(alignment: .leading, spacing: 12) {
                step(1, L10n.t("Select the signature below."))
                HStack(spacing: 10) {
                    step(2, L10n.t("Press"))
                    KeyCaps(display: keys(.analyzeSelection))
                }
                step(3, L10n.t("The card opens and fills in live. Review it, then save it or close it."))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 10) {
                SampleSignature(text: OnboardingSample.trySignature, controller: signature)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background, in: .rect(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.1), radius: 10, y: 6)
                Button(L10n.t("Select All"), systemImage: "selection.pin.in.out") { signature.selectAll() }
                    .buttonStyle(.glass)
            }

            if model.screenRecording {
                OnboardingNotice(symbol: "viewfinder",
                                 text: L10n.f("You can also capture it with %@: Recto reads the text on screen too.", keys(.captureArea)))
            } else {
                OnboardingNotice(symbol: "rectangle.dashed.badge.record",
                                 text: L10n.f("To capture it with %@, first allow Screen Recording (page 3), then quit and reopen Recto.", keys(.captureArea)),
                                 tint: .orange)
            }
        }
    }

    /// Étape numérotée : l'ordre compte.
    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "\(number)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(LinearGradient(colors: TilePalette.indigo, startPoint: .topLeading, endPoint: .bottomTrailing), in: .circle)
            Text(text).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
