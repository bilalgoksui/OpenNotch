import AppKit
import Foundation

struct ShelfItem: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var storedPath: String
    var originalPath: String
    var addedAt: Date

    var url: URL { URL(fileURLWithPath: storedPath) }

    var exists: Bool {
        FileManager.default.fileExists(atPath: storedPath)
    }

    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: storedPath)
    }

    var byteCount: String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        let size = Int64(values?.fileSize ?? 0)
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

struct ClipItem: Identifiable, Equatable {
    let id: UUID
    let text: String
    let date: Date

    var preview: String {
        let collapsed = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        if collapsed.count <= 140 { return collapsed }
        return String(collapsed.prefix(140)) + "…"
    }
}

@MainActor
final class FileShelf {
    private let folder: URL
    private let stateURL: URL
    private let limit = 24

    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("OpenNotch", isDirectory: true)
        folder = root.appendingPathComponent("Shelf", isDirectory: true)
        stateURL = root.appendingPathComponent("shelf.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func load() -> [ShelfItem] {
        guard let data = try? Data(contentsOf: stateURL),
              var items = try? JSONDecoder().decode([ShelfItem].self, from: data) else { return [] }
        items.removeAll { !$0.exists }
        persist(items)
        return items
    }

    func add(urls: [URL], to existing: [ShelfItem]) -> [ShelfItem] {
        var items = existing
        for url in urls {
            let resolved = url.standardizedFileURL
            guard resolved.isFileURL else { continue }
            let name = resolved.lastPathComponent
            let dest = uniqueURL(for: name)
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: resolved, to: dest)
                dest.excludeFromBackup()
                let item = ShelfItem(
                    id: UUID(),
                    name: name,
                    storedPath: dest.path,
                    originalPath: resolved.path,
                    addedAt: Date()
                )
                items.removeAll { $0.name == name && $0.originalPath == resolved.path }
                items.insert(item, at: 0)
            } catch {
                continue
            }
        }
        if items.count > limit {
            let overflow = items.suffix(from: limit)
            overflow.forEach { try? FileManager.default.removeItem(at: $0.url) }
            items = Array(items.prefix(limit))
        }
        persist(items)
        return items
    }

    func remove(id: UUID, from existing: [ShelfItem]) -> [ShelfItem] {
        if let item = existing.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: item.url)
        }
        let items = existing.filter { $0.id != id }
        persist(items)
        return items
    }

    func clear(from existing: [ShelfItem]) -> [ShelfItem] {
        existing.forEach { try? FileManager.default.removeItem(at: $0.url) }
        persist([])
        return []
    }

    func reveal(_ item: ShelfItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    private func persist(_ items: [ShelfItem]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }

    private func uniqueURL(for name: String) -> URL {
        let base = folder.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: base.path) { return base }
        let stem = base.deletingPathExtension().lastPathComponent
        let ext = base.pathExtension
        for index in 2...200 {
            let candidate = folder.appendingPathComponent(
                ext.isEmpty ? "\(stem)-\(index)" : "\(stem)-\(index).\(ext)"
            )
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return folder.appendingPathComponent("\(UUID().uuidString)-\(name)")
    }
}

private extension URL {
    func excludeFromBackup() {
        var url = self
        var resource = URLResourceValues()
        resource.isExcludedFromBackup = true
        try? url.setResourceValues(resource)
    }
}
