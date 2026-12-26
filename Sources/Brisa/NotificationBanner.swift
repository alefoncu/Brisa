import UserNotifications

/// Sin esto, macOS no enseña el aviso si Brisa es la app que está delante.
final class NotificationBanner: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationBanner()
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
