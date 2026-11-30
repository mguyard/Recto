import AppKit
import SwiftUI

/// Petite bulle d'information en haut de l'écran (« Aucun texte sélectionné », « Contact enregistré »…).
@MainActor
enum HUD {
    private static var panel: NSPanel?
    private static var hideTask: Task<Void, Never>?

    /// Bouton facultatif de la bulle (« Annuler » après un enregistrement).
    struct Action {
        let title: String
        let handler: @MainActor () -> Void
    }

    static func show(_ message: String, symbol: String, duration: Double = 1.8, action: Action? = nil) {
        hideTask?.cancel()
        panel?.orderOut(nil)

        // Un clic sur le bouton ferme la bulle puis lance l'action.
        let tap: (() -> Void)? = action.map { action in
            {
                hideTask?.cancel()
                HUD.panel?.orderOut(nil)
                HUD.panel = nil
                action.handler()
            }
        }
        let host = FirstClickHostingView(rootView: HUDView(message: message, symbol: symbol, actionTitle: action?.title, onAction: tap))
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize

        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = action == nil
        panel.canHide = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = host

        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 24))
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.18; panel.animator().alphaValue = 1 }
        self.panel = panel

        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }, completionHandler: {
                Task { @MainActor in
                    panel.orderOut(nil)
                    // Rien ne reste en mémoire une fois la bulle disparue.
                    if HUD.panel === panel { HUD.panel = nil }
                }
            })
        }
    }
}

/// La bulle ne devient jamais fenêtre active : son bouton doit réagir dès le premier clic.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct HUDView: View {
    let message: String
    let symbol: String
    var actionTitle: String?
    var onAction: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.tint)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(3)
            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: .capsule)
        .padding(12)
        .frame(maxWidth: 460)
    }
}
