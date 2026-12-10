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

enum Motion {
    static let island: Animation = .spring(response: 0.42, dampingFraction: 0.8)
}

enum ArtworkTint {
    static func color(from image: NSImage?) -> Color {
        guard let image else { return Theme.accent }
        let pixels = 6
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return Theme.accent }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(
            in: NSRect(x: 0, y: 0, width: pixels, height: pixels),
            from: .zero,
            operation: .copy,
            fraction: 1
        )
        NSGraphicsContext.restoreGraphicsState()

        var red = 0.0, green = 0.0, blue = 0.0, count = 0.0
        for x in 0..<pixels {
            for y in 0..<pixels {
                guard let sampled = rep.colorAt(x: x, y: y),
                      let rgb = sampled.usingColorSpace(.deviceRGB) ?? sampled.usingColorSpace(.sRGB)
                else { continue }
                red += Double(rgb.redComponent)
                green += Double(rgb.greenComponent)
                blue += Double(rgb.blueComponent)
                count += 1
            }
        }
        guard count > 0 else { return Theme.accent }
        red /= count
        green /= count
        blue /= count
        let brightest = max(red, green, blue, 0.18)
        return Color(
            red: min(1, red / brightest * 0.92 + 0.18),
            green: min(1, green / brightest * 0.92 + 0.18),
            blue: min(1, blue / brightest * 0.92 + 0.18)
        )
    }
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
        case .music: "music.note"
        case .files: "folder.fill"
        case .tools: "timer"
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
        get { UserDefaults.standard.object(forKey: "hoverDelayMs") as? Double ?? 0 }
        set { UserDefaults.standard.set(newValue, forKey: "hoverDelayMs") }
    }

    var collapseDelayMs: Double {
        get { UserDefaults.standard.object(forKey: "collapseDelayMs") as? Double ?? 400 }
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
