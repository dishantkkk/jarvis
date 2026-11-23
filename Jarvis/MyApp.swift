import AppIntents
import SwiftUI
import UIKit
import UserNotifications

@main struct MyApp: App {
    @UIApplicationDelegateAdaptor(JarvisAppDelegate.self) private var appDelegate

    init() {
        JarvisShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct AskJarvisIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Jarvis"
    static let description = IntentDescription("Opens Jarvis and starts voice listening.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    static let pendingRequestKey = "Jarvis.AskJarvis.pendingRequest"

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: Self.pendingRequestKey)
        return .result()
    }
}

struct JarvisMorningBriefingIntent: AppIntent {
    static let title: LocalizedStringResource = "Morning Briefing"
    static let description = IntentDescription("Opens Jarvis and runs your morning briefing.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: LocalAlertScheduler.morningBriefingPendingKey)
        return .result()
    }
}

struct JarvisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskJarvisIntent(),
            phrases: ["Ask \(.applicationName)"],
            shortTitle: "Ask Jarvis",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: JarvisMorningBriefingIntent(),
            phrases: ["Give me my morning briefing in \(.applicationName)"],
            shortTitle: "Morning Briefing",
            systemImageName: "sun.max.fill"
        )
    }
}

final class JarvisAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.notification.request.identifier == LocalAlertScheduler.morningBriefingIdentifier {
            UserDefaults.standard.set(true, forKey: LocalAlertScheduler.morningBriefingPendingKey)
        }
        completionHandler()
    }
}
