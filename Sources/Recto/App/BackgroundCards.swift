import AppKit
import Observation
import UserNotifications

/// Fiches mises en arrière-plan : leur fenêtre est masquée, l'analyse continue.
/// Le panneau de la barre des menus les liste ; rien n'est écrit sur le disque.
@MainActor
@Observable
final class BackgroundCards {
    static let shared = BackgroundCards()

    private(set) var sessions: [CaptureSession] = []

    private init() {}

    func contains(_ id: UUID) -> Bool {
        sessions.contains { $0.id == id }
    }

    func add(_ session: CaptureSession) {
        guard !contains(session.id) else { return }
        sessions.append(session)
    }

    func remove(_ id: UUID) {
        sessions.removeAll { $0.id == id }
    }
}

/// Notifications macOS de fin d'analyse d'une fiche en arrière-plan.
/// Un clic sur la notification rouvre la fiche.
@MainActor
final class CardNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = CardNotifications()

    nonisolated private static let sessionKey = "session"
    private var center: UNUserNotificationCenter { .current() }

    /// À appeler au lancement : le délégué doit être en place avant tout clic sur une notification.
    func install() {
        center.delegate = self
    }

    /// Demandée à la première mise en arrière-plan, pas au lancement.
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

    /// La fiche est rouverte ou abandonnée : sa notification n'a plus lieu d'être.
    func remove(for id: UUID) {
        center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let value = response.notification.request.content.userInfo[Self.sessionKey] as? String
        if let value, let id = UUID(uuidString: value) {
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
