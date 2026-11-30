import AppKit
import Contacts
import SwiftUI

// Menu du panneau de recherche, partage et ancrages AppKit. Extrait de SearchView.swift.

/// Référence vers une vue AppKit, remplie par `AnchorView`.
final class ViewAnchor {
    weak var view: NSView?
}

/// Vue vide posée derrière un bouton SwiftUI : donne à AppKit un point d'ancrage.
struct AnchorView: NSViewRepresentable {
    let anchor: ViewAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}

/// Sélecteur de partage du système. Gardé en vie jusqu'au choix d'un service :
/// le panneau, et la ligne qui l'a ouvert, peuvent se fermer entre-temps.
@MainActor
final class SharePicker: NSObject, @preconcurrency NSSharingServicePickerDelegate {
    private static var current: SharePicker?
    private let picker: NSSharingServicePicker

    private init(items: [Any]) {
        picker = NSSharingServicePicker(items: items)
        super.init()
        picker.delegate = self
    }

    static func show(_ items: [Any], from view: NSView) {
        let share = SharePicker(items: items)
        current = share
        share.picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    /// Service choisi, ou sélecteur refermé sans choix : plus rien à garder.
    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        Self.current = nil
    }
}

/// Entrée du menu « … » d'un contact (nil : séparateur).
struct PanelMenuItem: Identifiable {
    let id = UUID()
    let title: String?
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    private init() {
        title = nil
        action = {}
    }

    static var separator: PanelMenuItem { PanelMenuItem() }
}

/// Menu « … » ouvert au-dessus d'un contact.
struct PanelMenu {
    let items: [PanelMenuItem]
    /// Cadre du bouton « … » dans le panneau.
    let anchor: CGRect
}

/// Menu « … » dessiné dans le panneau, à l'allure d'un menu macOS. Un vrai menu AppKit
/// ouvert au premier clic était refermé aussitôt par macOS : le panneau s'ouvre sans que
/// Recto soit activé (l'icône appartient au Centre de contrôle), et l'activation provoquée
/// par ce clic fermait le menu. Dessiné dans le panneau, il n'est plus concerné.
struct PanelMenuView: View {
    let menu: PanelMenu
    let dismiss: () -> Void
    @State private var hovered: UUID?
    @State private var size = CGSize.zero

    var body: some View {
        GeometryReader { panel in
            ZStack(alignment: .topLeading) {
                // Un clic à côté referme le menu, sans atteindre ce qui est dessous.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: dismiss)
                card
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                    .offset(origin(in: panel.size))
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(menu.items) { item in
                if let title = item.title {
                    Button {
                        dismiss()
                        item.action()
                    } label: {
                        Text(title)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .foregroundStyle(hovered == item.id ? Color.white : Color.primary)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(hovered == item.id ? Color.accentColor : .clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovered = $0 ? item.id : (hovered == item.id ? nil : hovered) }
                } else {
                    Divider().padding(.horizontal, 10).padding(.vertical, 4)
                }
            }
        }
        .padding(5)
        .frame(minWidth: 180)
        .fixedSize()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
    }

    /// Sous le bouton, aligné sur son bord droit ; au-dessus s'il manque de place en bas.
    private func origin(in panel: CGSize) -> CGSize {
        let x = min(max(menu.anchor.maxX - size.width, 6), panel.width - size.width - 6)
        let below = menu.anchor.maxY + 4
        let y = below + size.height <= panel.height - 6 ? below : max(menu.anchor.minY - 4 - size.height, 6)
        return CGSize(width: x, height: y)
    }
}

struct ActionIcon: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.borderless)
        .background(Circle().fill(Color.primary.opacity(0.07)))
        .help(help)
        .accessibilityLabel(help)
    }
}
