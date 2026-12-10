import AppKit
import SwiftUI

@main
struct OpenNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    /// MacHub can hide the icon; the notch itself stays and reopening the app brings it back.
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    var body: some Scene {
        MenuBarExtra("OpenNotch", systemImage: "button.roundedtop.horizontal.fill", isInserted: $showMenuBarIcon) {
            Button(L10n.t("Show notch", "Notch’u göster")) {
                delegate.windowController?.show()
            }
            Button(L10n.t("Request music access", "Müzik izni iste")) {
                delegate.store.media.requestAccess()
            }
            Divider()
            Button(L10n.t("Quit", "Çıkış")) {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = AppStore()
    var windowController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        store.start()
        windowController = NotchWindowController(store: store)
        windowController?.show()
        HubLink.start { [weak self] in self?.store.refreshSettings() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        UserDefaults.standard.set(true, forKey: "showMenuBarIcon")
        windowController?.show()
        return false
    }
}
