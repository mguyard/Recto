import AppKit
import SwiftUI

/// Fenêtre « Numériser avec l'iPhone » : la Caméra de continuité de macOS
/// prend une photo de la carte de visite sur l'iPhone et l'envoie au Mac.
struct ScanView: View {
    let onImage: (NSImage) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                .accessibilityHidden(true)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tint)
                .symbolEffect(.variableColor.iterative, options: .repeating)
            Text(L10n.t("Scan a business card"))
                .font(.title3.weight(.semibold))
            Text(L10n.t("Choose your iPhone, then \u{201C}Take Photo\u{201D} or \u{201C}Scan Documents\u{201D}. The text is read on this Mac."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ContinuityCameraButton(title: L10n.t("Choose iPhone…"), onImage: onImage)
                .frame(width: 200, height: 32)
            Text(L10n.t("Your iPhone must use the same Apple Account, with Wi-Fi and Bluetooth on."))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 28)
        .padding(.top, 36)
        .padding(.bottom, 22)
        .frame(width: 380)
    }
}

/// Menu « Fichier › Importer depuis l'iPhone » de la barre de menus.
/// AppKit ne complète l'élément de la Caméra de continuité (appareils, Prendre une photo…)
/// que s'il fait partie de la barre de menus dès son installation : un menu créé à la volée
/// reste vide. Le bouton de la fenêtre de numérisation ouvre donc ce même menu.
@MainActor
enum ContinuityCameraMenu {
    private(set) static var menu: NSMenu?

    /// Entrée à placer dans la barre de menus, au lancement.
    static func makeMenuBarItem() -> NSMenuItem {
        let menu = NSMenu(title: L10n.t("File"))
        let item = NSMenuItem(title: L10n.t("Import from iPhone"), action: nil, keyEquivalent: "")
        // macOS remplit lui-même cet élément avec les appareils disponibles.
        item.identifier = NSMenuItem.importFromDeviceIdentifier
        menu.addItem(item)
        self.menu = menu
        let holder = NSMenuItem()
        holder.submenu = menu
        return holder
    }
}

/// Bouton AppKit qui ouvre le menu « Importer depuis l'iPhone » du système.
/// Il se déclare demandeur d'images : macOS lui livre la photo prise sur l'iPhone.
private struct ContinuityCameraButton: NSViewRepresentable {
    let title: String
    let onImage: (NSImage) -> Void

    func makeNSView(context: Context) -> ImportButton {
        let button = ImportButton(title: title, target: nil, action: nil)
        button.bezelStyle = .push
        button.controlSize = .large
        button.keyEquivalent = "\r"
        button.onImage = onImage
        button.target = button
        button.action = #selector(ImportButton.showImportMenu)
        return button
    }

    func updateNSView(_ nsView: ImportButton, context: Context) {
        nsView.onImage = onImage
    }
}

/// AppKit livre la photo de Continuity Camera sur le fil principal : la conformité
/// à `NSServicesMenuRequestor` est donc isolée au fil principal, comme le bouton.
final class ImportButton: NSButton, @MainActor NSServicesMenuRequestor {
    var onImage: ((NSImage) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    @objc func showImportMenu() {
        // Le bouton doit être le premier répondeur : c'est à lui qu'AppKit livre la photo.
        window?.makeFirstResponder(self)
        guard let menu = ContinuityCameraMenu.menu else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.height + 4), in: self)
    }

    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? {
        if sendType == nil, let returnType, NSImage.imageTypes.contains(returnType.rawValue) || returnType == .pdf {
            return self
        }
        return super.validRequestor(forSendType: sendType, returnType: returnType)
    }

    func readSelection(from pboard: NSPasteboard) -> Bool {
        guard let image = NSImage(pasteboard: pboard) else { return false }
        DispatchQueue.main.async { [weak self] in self?.onImage?(image) }
        return true
    }

    func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        false
    }
}
