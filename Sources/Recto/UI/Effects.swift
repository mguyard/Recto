import SwiftUI

/// Couleurs du halo d'analyse, dans l'esprit d'Apple Intelligence.
enum Palette {
    static let glow: [Color] = [
        Color(red: 0.35, green: 0.56, blue: 1.00),
        Color(red: 0.72, green: 0.42, blue: 1.00),
        Color(red: 1.00, green: 0.42, blue: 0.66),
        Color(red: 1.00, green: 0.66, blue: 0.33),
        Color(red: 0.35, green: 0.56, blue: 1.00)
    ]

    /// Dégradé d'avatar stable pour un même nom.
    static func avatarColors(for seed: String) -> [Color] {
        let pairs: [(Color, Color)] = [
            (Color(red: 0.36, green: 0.52, blue: 0.98), Color(red: 0.55, green: 0.36, blue: 0.95)),
            (Color(red: 0.20, green: 0.70, blue: 0.68), Color(red: 0.18, green: 0.48, blue: 0.80)),
            (Color(red: 0.96, green: 0.52, blue: 0.36), Color(red: 0.90, green: 0.32, blue: 0.52)),
            (Color(red: 0.48, green: 0.62, blue: 0.30), Color(red: 0.22, green: 0.55, blue: 0.42)),
            (Color(red: 0.62, green: 0.42, blue: 0.86), Color(red: 0.86, green: 0.40, blue: 0.70)),
            (Color(red: 0.95, green: 0.70, blue: 0.30), Color(red: 0.92, green: 0.45, blue: 0.25))
        ]
        let hash = seed.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        let pair = pairs[hash % pairs.count]
        return [pair.0, pair.1]
    }
}

/// Halo lumineux qui tourne autour de la fenêtre pendant l'analyse.
struct GlowBorder: View {
    var active: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !active)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            let angle = Angle.degrees(seconds.truncatingRemainder(dividingBy: 3.5) / 3.5 * 360)
            let gradient = AngularGradient(colors: Palette.glow, center: .center, angle: angle)
            // Forme de la fenêtre elle-même (angles du système), et non un rayon fixe.
            // Le trait est centré sur le bord : la moitié extérieure est coupée par la
            // fenêtre, d'où des épaisseurs doublées (2 et 9 pt visibles).
            ZStack {
                ConcentricRectangle()
                    .stroke(gradient, lineWidth: 4)
                ConcentricRectangle()
                    .stroke(gradient, lineWidth: 18)
                    .blur(radius: 12)
                    .opacity(0.75)
            }
        }
        .opacity(active ? 1 : 0)
        .animation(.easeInOut(duration: 0.7), value: active)
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

/// Barre scintillante affichée à la place d'un champ que l'IA est en train de chercher.
struct ShimmerBar: View {
    var widthFraction: CGFloat = 0.6

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
            let x = CGFloat(t) * 2.4 - 0.7
            GeometryReader { geo in
                Capsule()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color.purple.opacity(0.10), location: 0),
                                .init(color: Color.blue.opacity(0.32), location: 0.5),
                                .init(color: Color.purple.opacity(0.10), location: 1)
                            ],
                            startPoint: UnitPoint(x: x - 0.5, y: 0.5),
                            endPoint: UnitPoint(x: x + 0.5, y: 0.5)
                        )
                    )
                    .frame(width: geo.size.width * widthFraction, height: 9)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .frame(height: 14)
        .allowsHitTesting(false)
    }
}

/// Avatar rond : logo de l'entreprise, initiales, ou silhouette pendant l'analyse.
struct AvatarView: View {
    var initials: String
    var seed: String
    var logo: Data?
    var analyzing: Bool
    var size: CGFloat = 72

    var body: some View {
        ZStack {
            if let logo, let image = NSImage(data: logo) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(colors: Palette.avatarColors(for: seed), startPoint: .topLeading, endPoint: .bottomTrailing)
                if initials.isEmpty {
                    Image(systemName: analyzing ? "sparkles" : "person.fill")
                        .accessibilityHidden(true)
                        .font(.system(size: size * 0.38, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .symbolEffect(.pulse, options: .repeating, isActive: analyzing)
                } else {
                    Text(initials)
                        .font(.system(size: size * 0.36, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if analyzing {
                TimelineView(.animation) { context in
                    let angle = Angle.degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2 * 360)
                    Circle()
                        .strokeBorder(AngularGradient(colors: Palette.glow, center: .center, angle: angle), lineWidth: 2.5)
                        .padding(-5)
                }
            }
        }
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
        .animation(.smooth, value: initials)
    }
}

/// Champ de saisie de la fiche : fond discret, surlignage quand l'analyse le remplit,
/// scintillement tant que l'IA le cherche.
struct StyledField: View {
    var placeholder: String
    @Binding var text: String
    var pending: Bool = false
    var flash: Bool = false
    var multiline: Bool = false

    @FocusState var focused: Bool

    init(placeholder: String, text: Binding<String>, pending: Bool = false, flash: Bool = false, multiline: Bool = false) {
        self.placeholder = placeholder
        self._text = text
        self.pending = pending
        self.flash = flash
        self.multiline = multiline
    }

    var body: some View {
        Group {
            if multiline {
                TextField(pending && text.isEmpty ? "" : placeholder, text: $text, axis: .vertical)
                    .lineLimit(1...4)
            } else {
                TextField(pending && text.isEmpty ? "" : placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .focused($focused)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(flash ? Color.accentColor.opacity(0.20) : Color.primary.opacity(focused ? 0.075 : 0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(focused ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            if pending && text.isEmpty {
                ShimmerBar()
                    .padding(.horizontal, 9)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.45), value: flash)
        .animation(.easeOut(duration: 0.3), value: pending && text.isEmpty)
    }
}

/// Icône d'un compte Contacts : logo du service ou initiale (voir `AccountInfo.logo`), sinon symbole système.
struct AccountIcon: View {
    let account: AccountInfo

    var body: some View {
        // Décoratif : le nom du compte est écrit à côté.
        Group {
            if let logo = account.logo {
                Image(nsImage: logo)
            } else {
                Image(systemName: account.symbol)
            }
        }
        .accessibilityHidden(true)
    }
}
