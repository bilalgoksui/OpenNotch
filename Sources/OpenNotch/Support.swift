import AppKit
import ServiceManagement
import SwiftUI

enum Theme {
    static let island = Color.black
    static let text = Color.white
    static let muted = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.12)
    static let accent = Color(red: 1.0, green: 0.42, blue: 0.13)
}

enum L10n {
    static var turkish: Bool {
        Locale.autoupdatingCurrent.language.languageCode?.identifier == "tr"
    }

    static func t(_ en: String, _ tr: String) -> String {
        turkish ? tr : en
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case music
    case files
    case tools

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .music: "house.fill"
        case .files: "folder.fill"
        case .tools: "clock.fill"
        }
    }

    var title: String {
        switch self {
        case .music: L10n.t("Music", "Müzik")
        case .files: L10n.t("Files", "Dosyalar")
        case .tools: L10n.t("Tools", "Araçlar")
        }
    }
}

struct AppSettings: Equatable {
    var expandOnHover: Bool {
        get { UserDefaults.standard.object(forKey: "expandOnHover") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "expandOnHover") }
    }

    var hoverDelayMs: Double {
        get { UserDefaults.standard.object(forKey: "hoverDelayMs") as? Double ?? 80 }
        set { UserDefaults.standard.set(newValue, forKey: "hoverDelayMs") }
    }

    var collapseDelayMs: Double {
        get { UserDefaults.standard.object(forKey: "collapseDelayMs") as? Double ?? 350 }
        set { UserDefaults.standard.set(newValue, forKey: "collapseDelayMs") }
    }

    var persistShelf: Bool {
        get { UserDefaults.standard.object(forKey: "persistShelf") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "persistShelf") }
    }
}

enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

enum Formatters {
    static func clock(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }

    static func remaining(_ elapsed: TimeInterval, _ duration: TimeInterval) -> String {
        let left = max(0, duration - elapsed)
        return "-\(clock(left))"
    }
}

extension URL {
    var fileExists: Bool { FileManager.default.fileExists(atPath: path) }
}

extension NSImage {
    convenience init?(systemSymbol: String, color: NSColor, size: CGFloat) {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        guard let base = NSImage(systemSymbolName: systemSymbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return nil }
        self.init(size: base.size)
        lockFocus()
        color.set()
        let rect = NSRect(origin: .zero, size: base.size)
        base.draw(in: rect)
        rect.fill(using: .sourceAtop)
        unlockFocus()
    }
}
