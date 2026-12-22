import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        CheckInRunner.register()
        ChatStore.shared.onChange = { PhoneLink.shared.push() }
        ChatStore.shared.resume()
        PhoneLink.shared.activate()
        return true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        ChatStore.shared.systemCompletion = completionHandler
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        // Replies are already on screen. Reminders are not.
        notification.request.identifier.hasPrefix(Notifier.reminderPrefix) ? [.banner, .sound] : []
    }
}

@main
struct ClautApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @StateObject private var store = ChatStore.shared
    @StateObject private var settings = Settings.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if settings.isSetUp { ChatView() } else { WelcomeView() }
            }
            .environmentObject(store)
            .environmentObject(settings)
        }
        .onChange(of: phase) { _, phase in
            switch phase {
            case .active:
                CheckInRunner.runDue()
                PhoneLink.shared.push()
            case .background:
                CheckInRunner.schedule()
            default: break
            }
        }
        .onChange(of: settings.isSetUp) { PhoneLink.shared.push() }
    }
}
