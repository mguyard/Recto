import SwiftUI

// Éléments visuels de la présentation : tuiles colorées façon Réglages Système, palette
// d'Apple Intelligence, fond d'écran animé, groupes en verre, touches de clavier.

extension Color {
    /// Couleur sRGB écrite en hexadécimal (0xRRGGBB).
    init(rgb: UInt32) {
        self.init(.sRGB,
                  red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255)
    }
}

// MARK: - Tuiles

/// Dégradés des tuiles, du haut vers le bas.
enum TilePalette {
    static let blue = [Color(rgb: 0x5AA8FF), Color(rgb: 0x1F6BFF)]
    static let green = [Color(rgb: 0x4CD97B), Color(rgb: 0x17A34A)]
    static let orange = [Color(rgb: 0xFFB340), Color(rgb: 0xF2711C)]
    static let teal = [Color(rgb: 0x40E0D0), Color(rgb: 0x0E9F9A)]
    static let pink = [Color(rgb: 0xFF8AC2), Color(rgb: 0xE0457B)]
    static let purple = [Color(rgb: 0xC08BFF), Color(rgb: 0x7C3AED)]
    static let gray = [Color(rgb: 0xA8B0BF), Color(rgb: 0x6B7385)]
    static let brown = [Color(rgb: 0xD9A066), Color(rgb: 0xA8642C)]
    static let indigo = [Color(rgb: 0x5B8CFF), Color(rgb: 0x8B5CF6)]
    static let yellow = [Color(rgb: 0xFFD84D), Color(rgb: 0xF2A900)]
}

/// Carré arrondi en dégradé avec un symbole blanc, comme les icônes des Réglages Système.
struct AppTile: View {
    let symbol: String
    let colors: [Color]
    var size: CGFloat = 56

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.2), radius: 0.5, y: 0.5)
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 0.5)
            }
            .frame(width: size, height: size)
            .shadow(color: (colors.last ?? .black).opacity(0.35), radius: size * 0.12, y: size * 0.06)
            .accessibilityHidden(true)
    }
}

// MARK: - Apple Intelligence

/// Palette d'Apple Intelligence : seize couleurs relevées au bord du logo officiel, depuis
/// le haut à gauche dans le sens horaire, et un centre gris clair qui s'estompe.
enum AppleIntelligenceStyle {
    static let ring: [Color] = [
        0xF8D076, 0xFBBB49, 0xFF9E25, 0xFF7C3C, 0xFF6062, 0xF65B8B, 0xE26ABF, 0xC478E2,
        0x9E80F3, 0x6B8CFB, 0x40A7FE, 0x6EC4FE, 0xA4D5F5, 0xC3DEE0, 0xE0E5C2, 0xF1DF9C, 0xF8D076
    ].map(Color.init(rgb:))

    static var angular: AngularGradient {
        AngularGradient(colors: ring, center: .center, startAngle: .degrees(-135), endAngle: .degrees(225))
    }

    static func center(radius: CGFloat) -> RadialGradient {
        let gray = Color(rgb: 0xC8C6CC)
        return RadialGradient(stops: [
            .init(color: gray, location: 0),
            .init(color: gray.opacity(0.45), location: 0.3),
            .init(color: gray.opacity(0.12), location: 0.6),
            .init(color: gray.opacity(0), location: 0.8)
        ], center: .center, startRadius: 0, endRadius: radius)
    }

    /// Texte écrit par l'IA pendant l'analyse.
    static let text = LinearGradient(
        colors: [0xFF9E25, 0xFF6062, 0xE26ABF, 0x9E80F3, 0x40A7FE].map(Color.init(rgb:)),
        startPoint: .leading, endPoint: .trailing
    )
}

/// Tuile d'Apple Intelligence : le symbole système en blanc sur la palette officielle.
struct AppleIntelligenceTile: View {
    var size: CGFloat = 56

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        shape
            .fill(AppleIntelligenceStyle.angular)
            .overlay { shape.fill(AppleIntelligenceStyle.center(radius: size / 2)) }
            .overlay {
                Image(systemName: "apple.intelligence")
                    .font(.system(size: size * 0.55, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .shadow(color: Color(rgb: 0xE26ABF).opacity(0.35), radius: size * 0.12, y: size * 0.06)
            .accessibilityHidden(true)
    }
}

/// Halo multicolore qui tourne autour d'une fiche pendant le travail d'Apple Intelligence.
struct AppleIntelligenceHalo: View {
    var cornerRadius: CGFloat
    @State private var angle = 0.0

    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height) * 1.6
            AppleIntelligenceStyle.angular
                .frame(width: side, height: side)
                .rotationEffect(.degrees(angle))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .mask(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(lineWidth: 2.5))
        .shadow(color: Color(rgb: 0xE26ABF).opacity(0.55), radius: 10)
        .shadow(color: Color(rgb: 0x40A7FE).opacity(0.4), radius: 18)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.linear(duration: 3).repeatForever(autoreverses: false)) { angle = 360 }
        }
    }
}

// MARK: - Fond

/// Fond d'écran de la présentation : des taches de couleur qui ondulent lentement. Il ne tourne
/// que tant que la fenêtre est ouverte, et reste fixe si « Réduire les animations » est activé.
/// Fixe dans la fenêtre de réglages (`animated: false`), qui peut rester ouverte longtemps.
///
/// Pas de `MeshGradient` : rendu par Metal, il réservait environ 80 Mo de mémoire graphique dès
/// l'ouverture des réglages ou de la présentation, même fixe (Recto montait à 140 Mo, contre
/// 44 Mo au plus aujourd'hui). Neuf dégradés radiaux, un par couleur, centrés sur les mêmes
/// points que la grille de l'ancien maillage, sur la couleur du centre, donnent un rendu très proche.
/// Celui du centre est dessiné en dernier, pour garder la tache centrale du maillage.
/// 12 images par seconde suffisent : le mouvement est lent.
struct OnboardingWallpaper: View {
    var animated = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = reduceMotion || !animated
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 12, paused: still)) { context in
                let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
                let radius = max(proxy.size.width, proxy.size.height) * 0.5
                let colors = colors
                let points = points(at: t)
                ZStack {
                    colors[4]
                    ForEach(Self.drawingOrder, id: \.self) { index in
                        RadialGradient(colors: [colors[index], colors[index].opacity(0)],
                                       center: UnitPoint(x: CGFloat(points[index].x), y: CGFloat(points[index].y)),
                                       startRadius: 0, endRadius: radius)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Indices de la grille 3 × 3, le centre (4) en dernier.
    private static let drawingOrder = [0, 1, 2, 3, 5, 6, 7, 8, 4]

    private var colors: [Color] {
        let light: [UInt32] = [0xC9D8FF, 0xE4D2FF, 0xFFD3E6, 0xBEE5FF, 0xF6F3FF, 0xE8D6FF, 0xC6F1E6, 0xD9DDFF, 0xFFE2D2]
        let dark: [UInt32] = [0x1E2C66, 0x3B1F6E, 0x5A1D45, 0x123E5C, 0x161827, 0x3A2266, 0x0F4A44, 0x22285C, 0x4A2A22]
        return (scheme == .dark ? dark : light).map(Color.init(rgb:))
    }

    private func points(at t: Double) -> [SIMD2<Float>] {
        func wave(_ phase: Double, _ amplitude: Double) -> Float { Float(sin(t / 6 + phase) * amplitude) }
        return [
            [0, 0], [0.5 + wave(0, 0.15), 0], [1, 0],
            [0, 0.5 + wave(1.3, 0.12)], [0.5 + wave(2.1, 0.12), 0.5 + wave(3.4, 0.12)], [1, 0.5 + wave(4.2, 0.12)],
            [0, 1], [0.5 + wave(5.1, 0.15), 1], [1, 1]
        ]
    }
}

// MARK: - Illustrations

/// Illustration qui rétrécit quand la place manque, sans jamais dépasser sa taille naturelle :
/// la page garde la même hauteur quelle que soit la longueur des textes (traductions).
struct ShrinkToFit<Content: View>: View {
    let height: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geo in
            content
                .scaleEffect(min(1, geo.size.height / height))
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(minHeight: height * 0.45, maxHeight: height)
    }
}

// MARK: - Groupes et lignes

/// Groupe de réglages en verre, lignes séparées par un filet.
struct GlassGroup<Content: View>: View {
    /// Occupe toute la hauteur proposée (deux groupes côte à côte de même hauteur).
    var fillHeight = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 14)
            .frame(maxHeight: fillHeight ? .infinity : nil)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }
}

/// Ligne d'un groupe : tuile, titre, détail, puis le contrôle à droite.
struct OnboardingRow<Trailing: View>: View {
    var tile: AnyView? = nil
    let title: String
    var detail: String? = nil
    var divider = true
    /// Lignes plus grandes, pour une liste qui occupe seule la démonstration.
    var large = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: large ? 14 : 12) {
                if let tile { tile }
                VStack(alignment: .leading, spacing: large ? 3 : 2) {
                    Text(title).font(.system(size: large ? 15 : 13.5, weight: large ? .semibold : .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail {
                        Text(detail).font(.system(size: large ? 12 : 11.5)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                trailing
            }
            .padding(.vertical, large ? 13 : 11)
            if divider { Divider().opacity(0.6) }
        }
    }
}

/// Encart d'information ou d'avertissement.
struct OnboardingNotice: View {
    let symbol: String
    let text: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(tint).font(.body.weight(.semibold)).accessibilityHidden(true)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.13), in: .rect(cornerRadius: 14))
    }
}

// MARK: - Clavier

/// Touches d'un raccourci (« ⌃⌘C » → ⌃, ⌘, C), enfoncées ou non.
struct KeyCaps: View {
    let display: String
    var pressed = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Self.keys(of: display).enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(pressed ? .white : .primary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .frame(minWidth: 24)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(pressed ? AnyShapeStyle(LinearGradient(colors: TilePalette.indigo, startPoint: .topLeading, endPoint: .bottomTrailing))
                                          : AnyShapeStyle(.background))
                            .shadow(color: .black.opacity(pressed ? 0 : 0.15), radius: 0, y: pressed ? 0 : 1.5)
                    }
                    // Liseré : la touche reste visible sur un fond clair.
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(.primary.opacity(pressed ? 0 : 0.14), lineWidth: 0.5)
                    }
                    .offset(y: pressed ? 1.5 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(display)
    }

    /// Les modificateurs sont des caractères seuls ; le reste forme la touche (« F5 »).
    static func keys(of display: String) -> [String] {
        let modifiers: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]
        var result = display.filter { modifiers.contains($0) }.map(String.init)
        let key = String(display.filter { !modifiers.contains($0) })
        if !key.isEmpty { result.append(key) }
        return result
    }
}
