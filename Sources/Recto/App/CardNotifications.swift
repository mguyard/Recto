import AppKit
import UserNotifications

/// Notifications macOS de fin d'analyse d'une fiche en attente.
/// Un clic sur la notification rouvre la fiche.
@MainActor
final class CardNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = CardNotifications()

    nonisolated private static let sessionKey = "session"
    /// Notification groupée (textes d'un assistant) : un clic ouvre la fenêtre des fiches en attente.
    nonisolated private static let batchKey = "batch"
    nonisolated private static let batchIdentifier = "mcp-batch"
    private var center: UNUserNotificationCenter { .current() }

    /// À appeler au lancement : le délégué doit être en place avant tout clic sur une notification.
    func install() {
        center.delegate = self
    }

    /// Demandée à la première mise en attente, pas au lancement.
    func requestAuthorization() {
        // Réponse livrée sur une file système, hors du fil principal : la closure ne doit
        // pas hériter de l'isolement de la classe (contrôle à l'exécution du mode Swift 6).
        center.requestAuthorization(options: [.alert, .sound]) { @Sendable _, _ in }
    }

    func notifyFinished(_ session: CaptureSession) {
        let content = UNMutableNotificationContent()
        if case .failed = session.aiState {
            content.title = L10n.t("Apple Intelligence analysis failed")
            content.body = L10n.f("%@ — open the card to try again.", session.title)
        } else {
            content.title = L10n.t("Card ready to review")
            content.body = session.title
        }
        content.sound = .default
        content.userInfo = [Self.sessionKey: session.id.uuidString]
        center.add(UNNotificationRequest(identifier: session.id.uuidString, content: content, trigger: nil))
    }

    /// Fin d'analyse des textes envoyés par un assistant : une seule notification pour tout le lot.
    func notifyBatch(ready: Int, saved: Int, kept: Int) {
        let content = UNMutableNotificationContent()
        if saved > 0 {
            content.title = saved > 1 ? L10n.f("%lld contacts saved", saved) : L10n.t("Contact saved")
            if kept > 0 {
                content.body = kept > 1 ? L10n.f("%lld cards wait for your review: already in Contacts", kept)
                    : L10n.t("1 card waits for your review: already in Contacts")
            }
        } else {
            let count = ready + kept
            content.title = count > 1 ? L10n.f("%lld cards ready to review", count) : L10n.t("Card ready to review")
            content.body = L10n.t("Sent by your assistant. Open them in Recto to check them before saving.")
        }
        content.sound = .default
        content.userInfo = [Self.batchKey: true]
        center.add(UNNotificationRequest(identifier: Self.batchIdentifier, content: content, trigger: nil))
    }

    /// La fiche est rouverte ou abandonnée : sa notification n'a plus lieu d'être.
    func remove(for id: UUID) {
        center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if userInfo[Self.batchKey] != nil {
            Task { @MainActor in AppController.shared.openPendingCards() }
        } else if let value = userInfo[Self.sessionKey] as? String, let id = UUID(uuidString: value) {
            Task { @MainActor in AppController.shared.reopen(id) }
        }
        completionHandler()
    }

    /// Recto peut être l'app active (fenêtre de réglages ouverte) : la notification s'affiche quand même.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}
