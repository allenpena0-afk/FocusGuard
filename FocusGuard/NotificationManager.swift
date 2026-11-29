import Foundation
import UserNotifications

extension Notification.Name {
    static let focusGuardOpenMorningCheckIn = Notification.Name("focusGuardOpenMorningCheckIn")
}

@MainActor
@Observable
final class NotificationManager {
    private let center = UNUserNotificationCenter.current()
    private let workWeekdays = [2, 3, 4, 5, 6]

    // Horarios solicitados: 6:00 AM, 6:30 AM, 7:00 AM, 7:30 AM y 7:45 AM
    private let morningSlots: [(hour: Int, minute: Int, label: String)] = [
        (6, 0, "06:00 AM"),
        (6, 30, "06:30 AM"),
        (7, 0, "07:00 AM"),
        (7, 30, "07:30 AM"),
        (7, 45, "07:45 AM"),
    ]

    func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func scheduleMorningCheckInRemindersIfNeeded() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            return
        }

        // Evita duplicar solicitudes previas
        let existingIDs = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix("focusguard.morning.") }
        center.removePendingNotificationRequests(withIdentifiers: existingIDs)

        for weekday in workWeekdays {
            for slot in morningSlots {
                let content = UNMutableNotificationContent()
                content.title = "Check-in matutino · FocusGuard"
                content.body = "¿Qué aplicaciones deseas bloquear durante tus bloques de enfoque de hoy? (Aviso \(slot.label))"
                content.sound = .default
                content.userInfo = ["action": "open_morning_checkin"]

                var components = DateComponents()
                components.weekday = weekday
                components.hour = slot.hour
                components.minute = slot.minute

                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                let id = "focusguard.morning.w\(weekday).\(slot.hour).\(slot.minute)"
                let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)

                try? await center.add(request)
            }
        }
    }

    /// Cancela los avisos restantes del día actual una vez que el usuario confirma su selección.
    func cancelPendingMorningCheckInRemindersForToday() async {
        let todayWeekday = Calendar.current.component(.weekday, from: Date())
        let todayPrefix = "focusguard.morning.w\(todayWeekday)."

        let pending = await center.pendingNotificationRequests()
        let todayIDs = pending.map(\.identifier).filter { $0.hasPrefix(todayPrefix) }

        center.removePendingNotificationRequests(withIdentifiers: todayIDs)
        center.removeAllDeliveredNotifications()
    }
}
