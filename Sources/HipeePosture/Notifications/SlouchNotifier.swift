import UserNotifications

enum SlouchNotifier {
    static func requestAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { granted, error in
                if let error { print("[Hipee] Notification auth error: \(error)") }
                if !granted { print("[Hipee] Notification permission denied") }
            }
    }

    static func notify(forwardBack: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Sit up straight"
        content.body  = "You've been slouching (\(forwardBack > 0 ? "+" : "")\(forwardBack)°). Reset your posture."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { error in
            if let error { print("[Hipee] Notification delivery error: \(error)") }
        }
    }
}
