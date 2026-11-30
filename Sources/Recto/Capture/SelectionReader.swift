import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Lit le texte sélectionné dans l'app au premier plan.
enum SelectionReader {
    /// 1. API d'accessibilité (sans toucher au presse-papiers).
    /// 2. Repli : simulation de ⌘C, lecture, puis restauration du presse-papiers.
    @MainActor
    static func readSelection() async -> String? {
        if let text = accessibilitySelection(), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }
        return await copySelection()
    }

    private static func accessibilitySelection() -> String? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.4)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selected) == .success else { return nil }
        return selected as? String
    }

    @MainActor
    private static func copySelection() async -> String? {
        // On attend que l'utilisateur ait relâché ⌃ ⌥ ⇧ du raccourci, sinon l'app recevrait ⌃⌘C.
        for _ in 0..<30 {
            let flags = CGEventSource.flagsState(.combinedSessionState)
            if flags.intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand]).isEmpty { break }
            try? await Task.sleep(for: .milliseconds(20))
        }

        let pasteboard = NSPasteboard.general
        let saved = snapshot(of: pasteboard)
        let before = pasteboard.changeCount

        postCommandC()

        var text: String?
        for _ in 0..<25 {
            try? await Task.sleep(for: .milliseconds(20))
            if pasteboard.changeCount != before {
                text = pasteboard.string(forType: .string)
                break
            }
        }
        if pasteboard.changeCount != before {
            restore(saved, to: pasteboard)
        }
        return text
    }

    private static func postCommandC() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = CGKeyCode(kVK_ANSI_C)
        let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private static func snapshot(of pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { dict[type] = data }
            }
            return dict
        }
    }

    private static func restore(_ items: [[NSPasteboard.PasteboardType: Data]], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        let restored = items.map { dict -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in dict { item.setData(data, forType: type) }
            return item
        }
        pasteboard.writeObjects(restored)
    }
}

/// État des autorisations système dont l'app a besoin.
enum Permissions {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    /// Affiche la demande système d'accès à l'accessibilité.
    static func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openContactsSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Contacts")
    }

    /// Lecture seule : ne déclenche aucune demande.
    static var screenRecordingGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Demande l'accès à l'enregistrement de l'écran : macOS inscrit alors Recto dans la
    /// liste des Réglages (sinon il faut l'y ajouter à la main) et affiche sa demande, une
    /// seule fois. L'accès accordé ne vaut qu'après relance de l'app.
    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    /// Autorisation de piloter l'app Contacts (mise à jour des fiches qui ont une note).
    /// Lecture seule, sans demande. `nil` quand macOS ne peut pas répondre : l'app Contacts
    /// doit être ouverte pour que l'état soit lisible, et la question n'a peut-être jamais été posée.
    static var contactsAutomationGranted: Bool? {
        let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.AddressBook")
        guard let desc = target.aeDesc else { return nil }
        switch AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, false) {
        case noErr: return true
        case OSStatus(errAEEventNotPermitted): return false
        default: return nil
        }
    }

    static func openAutomationSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    }

    static func openAppleIntelligenceSettings() {
        open("x-apple.systempreferences:com.apple.Siri-Settings.extension")
    }

    static func openKeyboardShortcutsSettings() {
        open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
    }

    private static func open(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }
}
