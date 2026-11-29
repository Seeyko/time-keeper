import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    enum Destination: String {
        case sites = "com.seeyko.timekeeper.sites"
        case settings = "com.seeyko.timekeeper.settings"
        case newLimit = "com.seeyko.timekeeper.newlimit"
    }

    @Published var destination: Destination?

    func open(_ item: UIApplicationShortcutItem) {
        destination = Destination(rawValue: item.type)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { AppRouter.shared.open(item) }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        Task { @MainActor in AppRouter.shared.destination = .settings }
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        AppRouter.shared.open(shortcutItem)
        completionHandler(true)
    }
}
