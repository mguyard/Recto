import SwiftUI

// Démonstrations animées de la présentation. Toutes les données sont fictives.

enum OnboardingSample {
    static let lines = [
        "Claire Martin",
        "Responsable des achats · Groupe Hexagone",
        "12 rue de l'Exemple, 75011 Paris",
        "Tél. 01 99 00 12 34",
        "claire.martin@groupe-hexagone.example"
    ]
    static let name = "Claire Martin"
    static let subtitle = "Responsable des achats · Groupe Hexagone"
    static let email = "claire.martin@groupe-hexagone.example"
    static let phone = "+33 1 99 00 12 34"
    static let address = "12 rue de l'Exemple, 75011 Paris"

    /// Signature d'essai de la dernière page : autre personne que celle des démonstrations,
    /// pour ne pas tomber sur une fiche déjà existante.
    static let trySignature = [
        "Élise Fontaine",
        "Directrice des partenariats · Atelier Boréal",
        "8 quai de l'Exemple, 69002 Lyon",
        "Tél. 04 99 00 21 43 · Mobile 06 99 00 87 65",
        "elise.fontaine@atelier-boreal.example"
    ].joined(separator: "\n")
}

// MARK: - Lecture d'une analyse

/// Déroulé d'une analyse : sélection du texte, règles locales, puis Apple Intelligence.
@MainActor
@Observable
final class AnalysisPlayback {
    var selectedLines = 0
    var keysPressed = false
    var rulesDone = false
    var aiWorking = false
    var aiDone = false
    var name = ""
    var subtitle = ""

    func play(lineCount: Int, ai: Bool, reduceMotion: Bool) async {
        selectedLines = 0; keysPressed = false; rulesDone = false; aiWorking = false; aiDone = false; name = ""; subtitle = ""
        if reduceMotion {
            selectedLines = lineCount; rulesDone = true; name = OnboardingSample.name
            if ai { subtitle = OnboardingSample.subtitle; aiDone = true }
            return
        }
        do {
            for index in 1...max(lineCount, 1) {
                selectedLines = index
                try await Task.sleep(for: .milliseconds(150))
            }
            try await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.12)) { keysPressed = true }
            try await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeOut(duration: 0.12)) { keysPressed = false }
            try await Task.sleep(for: .milliseconds(150))
            withAnimation(.easeOut(duration: 0.3)) { rulesDone = true }
            guard ai else {
                // Sans IA, le nom vient de l'adresse e-mail ; poste et société restent incertains.
                withAnimation { name = OnboardingSample.name }
                return
            }
            try await Task.sleep(for: .milliseconds(500))
            withAnimation { aiWorking = true }
            try await Task.sleep(for: .milliseconds(400))
            for character in OnboardingSample.name {
                name.append(character)
                try await Task.sleep(for: .milliseconds(45))
            }
            for character in OnboardingSample.subtitle {
                subtitle.append(character)
                try await Task.sleep(for: .milliseconds(22))
            }
            withAnimation(.easeOut(duration: 0.4)) { aiWorking = false; aiDone = true }
        } catch {
            // Page quittée : la tâche est annulée.
        }
    }
}

// MARK: - Texte source

/// Texte d'origine, surligné en jaune ligne par ligne comme une sélection.
struct SourceText: View {
    let lines: [String]
    var selected = 0
    var monospaced = true
    /// Encadré (fond et marges) ; sans cadre dans la fenêtre Mail simulée.
    var framed = true

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(monospaced ? .system(size: 12.5, design: .monospaced) : .system(size: 13))
                    .padding(.horizontal, 3)
                    .background(index < selected ? Color(rgb: 0xF5C542).opacity(0.45) : .clear, in: .rect(cornerRadius: 3))
                    .animation(.easeOut(duration: 0.15), value: selected)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(framed ? 12 : 0)
        .background(framed ? AnyShapeStyle(.background) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Fiche

/// Fiche de démonstration : avatar, nom, poste, champs et pastilles d'origine.
struct DemoCard: View {
    let playback: AnalysisPlayback
    var aiEnabled = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                DemoAvatar(initials: playback.name.count == OnboardingSample.name.count ? "CM" : nil)
                VStack(alignment: .leading, spacing: 4) {
                    if playback.name.isEmpty { PlaceholderBar(width: 140) } else {
                        Text(playback.name)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(playback.aiWorking ? AnyShapeStyle(AppleIntelligenceStyle.text) : AnyShapeStyle(.primary))
                    }
                    if !playback.subtitle.isEmpty {
                        Text(playback.subtitle)
                            .font(.system(size: 12.5))
                            .foregroundStyle(playback.aiWorking ? AnyShapeStyle(AppleIntelligenceStyle.text) : AnyShapeStyle(.secondary))
                    } else if playback.rulesDone && !aiEnabled {
                        Text(L10n.t("Job title and company are less reliable without Apple Intelligence"))
                            .font(.system(size: 12.5)).foregroundStyle(.tertiary)
                    } else {
                        PlaceholderBar(width: 90)
                    }
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                field(L10n.t("email"), OnboardingSample.email)
                field(L10n.t("work"), OnboardingSample.phone)
                field(L10n.t("address"), OnboardingSample.address)
            }
            HStack(spacing: 6) {
                DemoChip(text: L10n.t("Local rules"), symbol: "checkmark", active: playback.rulesDone, tint: .green)
                DemoChip(text: aiEnabled ? L10n.t("Apple Intelligence") : L10n.t("Apple Intelligence off"),
                         ai: true, active: playback.aiDone, working: playback.aiWorking)
                    .opacity(aiEnabled ? 1 : 0.5)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay { if playback.aiWorking { AppleIntelligenceHalo(cornerRadius: 16) } }
        .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
    }

    @ViewBuilder
    private func field(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).font(.system(size: 12.5)).foregroundStyle(.tertiary).gridColumnAlignment(.trailing)
            if playback.rulesDone {
                Text(value).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.primary).lineLimit(1).truncationMode(.middle)
                    .transition(.opacity)
            } else {
                PlaceholderBar(width: 120)
            }
        }
    }
}

struct DemoAvatar: View {
    let initials: String?
    var logo = false

    var body: some View {
        Group {
            if logo {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Color(rgb: 0x19A387), Color(rgb: 0x0D5C4D)], startPoint: .top, endPoint: .bottom))
                    .overlay { Text(verbatim: "N").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(.white) }
            } else {
                Circle()
                    .fill(initials == nil ? AnyShapeStyle(.quaternary)
                                          : AnyShapeStyle(LinearGradient(colors: [Color(rgb: 0x7C8CFF), Color(rgb: 0xA45CF0)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .overlay {
                        Text(initials ?? "?").font(.system(size: 17, weight: .bold)).foregroundStyle(initials == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                    }
            }
        }
        .frame(width: 50, height: 50)
        .animation(.easeOut(duration: 0.3), value: initials)
        .animation(.easeOut(duration: 0.3), value: logo)
        .accessibilityHidden(true)
    }
}

struct PlaceholderBar: View {
    var width: CGFloat
    var body: some View {
        Capsule().fill(.quaternary).frame(width: width, height: 8).accessibilityHidden(true)
    }
}

struct DemoChip: View {
    let text: String
    var symbol: String? = nil
    var ai = false
    var active = false
    var working = false
    var tint: Color = .accentColor
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 5) {
            if ai {
                AppleIntelligenceTile(size: 14).shadow(radius: 0)
                    .scaleEffect(working && pulse ? 0.75 : 1)
                    .animation(working ? .easeInOut(duration: 0.5).repeatForever() : .default, value: pulse)
                    .onAppear { pulse = true }
            } else if let symbol {
                Image(systemName: symbol).font(.caption2.weight(.bold))
            }
            Text(text).font(.system(size: 12.5, weight: .medium))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .foregroundStyle(active && !ai ? tint : (active ? .primary : .secondary))
        .background(active ? (ai ? AnyShapeStyle(AnyShapeStyle(AppleIntelligenceStyle.text).opacity(0.22)) : AnyShapeStyle(tint.opacity(0.15)))
                           : AnyShapeStyle(.quaternary.opacity(0.6)), in: .capsule)
    }
}

// MARK: - Capture

/// Une signature sélectionnée dans Mail, le raccourci, puis la fiche qui s'ouvre.
struct CaptureDemo: View {
    let shortcut: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected = 0
    @State private var pressed = false
    @State private var cardShown = false

    var body: some View {
        // Deux blocs : Mail, raccourci et fiche ; puis le panneau de la barre des menus.
        Group {
            VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    AppTile(symbol: "envelope.fill", colors: TilePalette.blue, size: 20)
                    Text(verbatim: "Re : Commande de fournitures").font(.system(size: 12.5)).foregroundStyle(.secondary)
                }
                .padding(10)
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: "Bonjour, voici le devis demandé. Bien cordialement,").font(.system(size: 12.5)).foregroundStyle(.secondary)
                    SourceText(lines: Array(OnboardingSample.lines.prefix(2) + OnboardingSample.lines.suffix(2)), selected: selected, monospaced: false, framed: false)
                }
                .padding(12)
            }
            .background(.background, in: .rect(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 10, y: 6)

            KeyCaps(display: shortcut, pressed: pressed).frame(height: 26)

            HStack(spacing: 12) {
                DemoAvatar(initials: "CM")
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: OnboardingSample.name).font(.headline)
                    Text(verbatim: OnboardingSample.subtitle).font(.system(size: 12.5)).foregroundStyle(.secondary)
                }
                Spacer()
                DemoChip(text: L10n.t("Ready to review"), symbol: "checkmark", active: true, tint: .green)
            }
            .padding(12)
            .background(.background, in: .rect(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
            .opacity(cardShown ? 1 : 0)
            .offset(y: cardShown ? 0 : 12)

            }
            .task(id: shortcut) { await loop() }

            MenuPanelPreview(highlighted: pressed || cardShown)
        }
    }

    private func loop() async {
        if reduceMotion { selected = 4; pressed = false; cardShown = true; return }
        do {
            while !Task.isCancelled {
                selected = 0; pressed = false
                withAnimation { cardShown = false }
                try await Task.sleep(for: .milliseconds(500))
                for index in 1...4 { selected = index; try await Task.sleep(for: .milliseconds(170)) }
                try await Task.sleep(for: .milliseconds(500))
                withAnimation(.easeOut(duration: 0.12)) { pressed = true }
                try await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeOut(duration: 0.12)) { pressed = false }
                withAnimation(.spring(duration: 0.5, bounce: 0.3)) { cardShown = true }
                try await Task.sleep(for: .seconds(3.5))
            }
        } catch {}
    }
}

/// Le panneau de l'icône de la barre des menus : mêmes boutons que le vrai (SearchView).
struct MenuPanelPreview: View {
    var highlighted = false

    private let buttons: [(title: String, symbol: String)] = [
        (L10n.t("Selection"), "text.cursor"), (L10n.t("Screen"), "viewfinder"), ("iPhone", "iphone"),
        (L10n.t("Clipboard"), "doc.on.clipboard"), (L10n.t("New"), "square.and.pencil")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("The same actions from the menu bar icon"))
                .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(Array(buttons.enumerated()), id: \.offset) { index, button in
                    let hot = index == 0 && highlighted
                    VStack(spacing: 3) {
                        Image(systemName: button.symbol).font(.system(size: 13, weight: .medium))
                        Text(button.title).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(hot ? .white : .primary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background {
                        if hot {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(LinearGradient(colors: TilePalette.indigo, startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    }
                    .glassEffect(.regular, in: .rect(cornerRadius: 11))
                    .scaleEffect(hot ? 1.04 : 1)
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.tertiary)
                Text(L10n.t("Search contacts")).foregroundStyle(.tertiary)
            }
            .font(.system(size: 12.5))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 9))
        }
        .padding(10)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .animation(.spring(duration: 0.3), value: highlighted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t("The same actions from the menu bar icon"))
    }
}

// MARK: - Doublon

struct DuplicateDemo: View {
    let accountName: String
    @State private var update = true
    @State private var kept: Set<Int> = [0, 1, 2]

    private let changes: [(label: String, old: String?, new: String)] = [
        (L10n.t("job title"), "Acheteuse", "Responsable des achats"),
        (L10n.t("mobile"), nil, "+33 6 99 00 56 78"),
        (L10n.t("address"), nil, OnboardingSample.address),
        (L10n.t("company"), "Hexagone SA", "Groupe Hexagone")
    ]

    var body: some View {
        Group {
            HStack(spacing: 10) {
                DemoAvatar(initials: "CM").scaleEffect(0.7).frame(width: 32, height: 32)
                Text(L10n.f("%@ is already in Contacts: same email address.", OnboardingSample.name)).font(.callout)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.15), in: .rect(cornerRadius: 14))

            Picker("", selection: $update) {
                Text(L10n.t("Update Card")).tag(true)
                Text(L10n.t("Create New Card")).tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 8) {
                if update {
                    ForEach(Array(changes.enumerated()), id: \.offset) { index, change in
                        Toggle(isOn: Binding(get: { kept.contains(index) }, set: { on in
                            if on { kept.insert(index) } else { kept.remove(index) }
                        })) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(change.label).font(.system(size: 12.5)).foregroundStyle(.tertiary).frame(width: 80, alignment: .leading)
                                if let old = change.old {
                                    Text(verbatim: old).font(.system(size: 12.5)).strikethrough().foregroundStyle(.tertiary)
                                    Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.tertiary)
                                }
                                Text(verbatim: change.new).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.green).lineLimit(1)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                    Text(L10n.t("Values already on the card are kept. Uncheck what you don't want to bring over."))
                        .font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(L10n.f("A new card for %1$@ will be created in %2$@. The existing card stays as it is.", OnboardingSample.name, accountName))
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: .rect(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 12, y: 6)

            OnboardingNotice(symbol: "arrow.uturn.backward", text: L10n.t("After saving, Undo stays available for a few seconds, then in the Recto menu."))
        }
    }
}

// MARK: - Numéros

/// Trois numéros tels qu'écrits, et tels que Recto les enregistre avec les réglages en cours.
struct PhonesDemo: View {
    let international: Bool
    let defaultRegion: String

    private struct Example {
        let written: String
        let candidates: [String]
        let source: String
        let tint: Color
        let reason: String
    }

    var body: some View {
        Group {
            ForEach(Array(examples.enumerated()), id: \.offset) { _, example in
                let result = PhoneNormalizer.shared.normalize(example.written, candidates: example.candidates,
                                                              fallbackRegion: defaultRegion, international: international)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text(verbatim: example.written).font(.system(size: 13, design: .monospaced)).foregroundStyle(.secondary)
                        Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(.tint)
                        if let region = result?.region, international {
                            Text(verbatim: CountryResolver.flag(for: region)).font(.system(size: 16))
                        }
                        Text(verbatim: result?.formatted ?? example.written).font(.system(size: 14.5, weight: .semibold, design: .monospaced))
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 6) {
                        PermissionTag(text: example.source, tint: example.tint)
                        Text(international ? example.reason : L10n.t("Kept as written.")).font(.system(size: 12.5)).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background, in: .rect(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
            }
        }
    }

    private var examples: [Example] {
        let country = CountryResolver.localizedName(for: defaultRegion)
        let sample = PhoneNormalizer.shared.exampleNumber(for: defaultRegion) ?? "06 99 00 12 34"
        return [
            Example(written: "01 99 00 12 34", candidates: ["FR"], source: L10n.t("Address"), tint: .orange,
                    reason: L10n.t("Address in Paris: France.")),
            Example(written: "030 12345678", candidates: ["DE"], source: L10n.t("Domain"), tint: .teal,
                    reason: L10n.t("No address, email ending in .de: Germany.")),
            Example(written: sample, candidates: [], source: L10n.t("Default"), tint: .gray,
                    reason: L10n.f("Neither address nor national domain: default country (%@).", country)),
            Example(written: "+442079460123", candidates: [], source: L10n.t("Country code"), tint: .purple,
                    reason: L10n.t("Already has its country code: only the spacing changes."))
        ]
    }
}

// MARK: - Finitions

struct ExtrasDemo: View {
    let fixCapitals: Bool
    let addDate: Bool
    let logo: Bool

    var body: some View {
        Group {
            SourceText(lines: ["JEAN-PIERRE DUPONT", "Directeur commercial · NORDLICHT STUDIO",
                               "06 99 00 45 67 · jean-pierre.dupont@nordlicht-studio.example"])
            Image(systemName: "arrow.down").font(.body.weight(.bold)).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    DemoAvatar(initials: "JD", logo: logo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: fixCapitals ? "Jean-Pierre Dupont" : "JEAN-PIERRE DUPONT").font(.system(size: 18, weight: .bold))
                            .contentTransition(.interpolate)
                        Text(verbatim: "Directeur commercial · Nordlicht Studio").font(.system(size: 12.5)).foregroundStyle(.secondary)
                    }
                }
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text(L10n.t("email")).font(.system(size: 12.5)).foregroundStyle(.tertiary).gridColumnAlignment(.trailing)
                        Text(verbatim: "jean-pierre.dupont@nordlicht-studio.example").font(.system(size: 12.5, weight: .medium)).foregroundStyle(.primary).lineLimit(1).truncationMode(.middle)
                    }
                    GridRow {
                        Text(L10n.t("mobile")).font(.system(size: 12.5)).foregroundStyle(.tertiary)
                        Text(verbatim: "+33 6 99 00 45 67").font(.system(size: 12.5, weight: .medium)).foregroundStyle(.primary)
                    }
                    if addDate {
                        GridRow {
                            Text(L10n.f("Added from %@", "Mail")).font(.system(size: 12.5)).foregroundStyle(.tertiary)
                            Text(Date.now, format: .dateTime.day().month().year()).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.primary)
                        }
                        .transition(.opacity)
                    }
                }
                Text(logo ? L10n.t("Logo read from nordlicht-studio.example, the website of the email domain.")
                          : L10n.t("Without a logo: initials, as in Contacts."))
                    .font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: .rect(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
            .animation(.easeOut(duration: 0.25), value: addDate)
            .animation(.easeOut(duration: 0.25), value: fixCapitals)
        }
    }
}

// MARK: - Logo

/// Récupération du logo : il se forme en passant du flou au net, puis recommence.
/// Grisé quand l'option est désactivée.
struct LogoFetchAnimation: View {
    let enabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Cycle de 5,5 s : flou 0,5 s, mise au point 1,8 s, net 2,8 s, retour au flou 0,4 s.
    /// Calculé à partir de l'heure : rien ne survit à la page quand on la quitte.
    private static func sharpness(at time: TimeInterval) -> Double {
        let t = time.truncatingRemainder(dividingBy: 5.5)
        switch t {
        case ..<0.5: return 0
        case ..<2.3: let x = (t - 0.5) / 1.8; return 1 - pow(1 - x, 3)
        case ..<5.1: return 1
        default: return 1 - (t - 5.1) / 0.4
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let sharp = reduceMotion ? 1 : Self.sharpness(at: context.date.timeIntervalSinceReferenceDate)
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Color(rgb: 0x19A387), Color(rgb: 0x0D5C4D)], startPoint: .top, endPoint: .bottom))
                    // Aurore boréale stylisée, comme sur un vrai logo de « Nordlicht Studio ».
                    Capsule()
                        .fill(LinearGradient(colors: [Color(rgb: 0x7CF5C8), Color(rgb: 0x5EC8FF), Color(rgb: 0xB28CFF)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 58, height: 10)
                        .rotationEffect(.degrees(-18))
                        .offset(y: -18)
                        .blur(radius: 1.5)
                    Text(verbatim: "N")
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .offset(y: 6)
                }
                .frame(width: 84, height: 84)
                .blur(radius: 14 * (1 - sharp))
                .scaleEffect(0.9 + 0.1 * sharp)
                .opacity(0.55 + 0.45 * sharp)
                .saturation(enabled ? 1 : 0)
                .shadow(color: .black.opacity(0.25 * sharp), radius: 10, y: 6)
                // Le flou reste dans le cadre de l'illustration.
                .frame(width: 120, height: 110)
                .clipped()

                HStack(spacing: 6) {
                    Image(systemName: sharp > 0.98 ? "checkmark.circle.fill" : "arrow.down.circle")
                        .foregroundStyle(sharp > 0.98 && enabled ? .green : .secondary)
                    Text(verbatim: "nordlicht-studio.example")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 13))
            }
            .opacity(enabled ? 1 : 0.55)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Signature d'essai

/// Signature à sélectionner pour essayer les raccourcis pour de vrai. Un texte AppKit en
/// lecture seule : la sélection y est un vrai texte sélectionné, que le raccourci lit
/// (AppController.selectionInRectoWindow).
@MainActor
final class SampleSignatureField {
    fileprivate weak var textView: NSTextView?

    func selectAll() {
        guard let textView, let window = textView.window else { return }
        window.makeFirstResponder(textView)
        textView.selectAll(nil)
    }
}

struct SampleSignature: NSViewRepresentable {
    let text: String
    let controller: SampleSignatureField

    func makeNSView(context: Context) -> NSTextView {
        let view = NSTextView()
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        view.textColor = .labelColor
        view.string = text
        view.setAccessibilityLabel(L10n.t("Sample signature"))
        controller.textView = view
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        if view.string != text { view.string = text }
        controller.textView = view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 360
        guard let container = nsView.textContainer, let layout = nsView.layoutManager else { return nil }
        container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: ceil(layout.usedRect(for: container).height))
    }
}
