import AppKit
import ServiceManagement

/// MacHub support (github.com/bilalgoksui/MacHub).
/// MacHub writes this app's settings into its UserDefaults, then posts `settingsChanged`
/// with this app's bundle id. We reload settings and apply the launch-at-login wish.
@MainActor
enum HubLink {
    static let settingsChanged = Notification.Name("com.bilalgoksui.MacHub.settingsChanged")
    private static var observer: NSObjectProtocol?

    /// Call once at launch. `onChange` runs when MacHub changes a setting.
    static func start(onChange: @escaping @MainActor () -> Void) {
        UserDefaults.standard.set(1, forKey: "hub.protocol")
        reportLaunchAtLogin()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: settingsChanged, object: Bundle.main.bundleIdentifier, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
                applyLaunchAtLogin()
                onChange()
            }
        }
    }

    /// Lets MacHub show the real login-item state. Call after changing it in the app.
    static func reportLaunchAtLogin() {
        UserDefaults.standard.set(SMAppService.mainApp.status == .enabled, forKey: "launchAtLogin")
    }

    private static func applyLaunchAtLogin() {
        let wanted = UserDefaults.standard.bool(forKey: "launchAtLogin")
        guard wanted != (SMAppService.mainApp.status == .enabled) else { return }
        if wanted {
            try? SMAppService.mainApp.register()
        } else {
            try? SMAppService.mainApp.unregister()
        }
        reportLaunchAtLogin()
    }
}
