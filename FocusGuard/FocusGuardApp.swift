import SwiftUI
import UserNotifications

@main
struct FocusGuardApp: App {
    @UIApplicationDelegateAdaptor(AppNotificationDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    @State private var scheduleManager = ScheduleManager()
    @State private var notificationManager = NotificationManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(scheduleManager)
                .environment(notificationManager)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        scheduleManager.syncCurrentState(at: Date())
                    }
                }
        }
    }
}

final class AppNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.notification.request.content.userInfo["action"] as? String == "open_morning_checkin" {
            await MainActor.run {
                NotificationCenter.default.post(name: .focusGuardOpenMorningCheckIn, object: nil)
            }
        }
    }
}
