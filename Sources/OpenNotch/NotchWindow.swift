import AppKit
import Combine
import SwiftUI

enum NotchMetrics {
    static func hostScreen() -> NSScreen {
        NSScreen.screens.first(where: hasNotch) ?? NSScreen.main ?? NSScreen.screens[0]
    }

    static func hasNotch(_ screen: NSScreen) -> Bool {
        screen.safeAreaInsets.top > 20 && screen.auxiliaryTopLeftArea != nil
    }

    static func geometry(on screen: NSScreen) -> (centerX: CGFloat, width: CGFloat, height: CGFloat) {
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let width = max(1, right.minX - left.maxX)
            let height = screen.safeAreaInsets.top > 0 ? screen.safeAreaInsets.top : 32
            let centerX = (left.maxX + right.minX) / 2
            return (centerX, width, height)
        }
        return (screen.frame.midX, 186, 32)
    }

    /// Island-shaped rect hanging from the top screen edge, grown by `margin`
    /// on the sides/bottom and past the top edge so the very top pixel row counts.
    static func hoverZone(size: CGSize, margin: CGFloat) -> NSRect {
        let screen = hostScreen()
        let geo = geometry(on: screen)
        return NSRect(
            x: geo.centerX - size.width / 2 - margin,
            y: screen.frame.maxY - size.height - margin,
            width: size.width + margin * 2,
            height: size.height + margin + 4
        )
    }

    static func mouseIsNearNotch(_ location: NSPoint) -> Bool {
        let geo = geometry(on: hostScreen())
        return hoverZone(size: CGSize(width: geo.width, height: geo.height), margin: 40).contains(location)
    }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            makeKey()
        }
        super.sendEvent(event)
    }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class ClickThroughView: NSView {
    var interactiveRect: CGRect = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard interactiveRect.contains(point) else { return nil }
        return super.hitTest(point)
    }

    override var mouseDownCanMoveWindow: Bool { false }
}

final class DropHostView: NSView {
    var onHover: ((Bool) -> Void)?
    var onClick: (() -> Void)?
    var onDrop: (([URL]) -> Void)?
    var onDrag: ((Bool) -> Void)?
    var trackingRect: CGRect = .zero {
        didSet {
            if oldValue != trackingRect {
                updateTrackingAreas()
            }
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL, .png, .tiff, NSPasteboard.PasteboardType("NSFilenamesPboardType")])
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        let rect = trackingRect.isEmpty ? bounds : trackingRect
        addTrackingArea(
            NSTrackingArea(
                rect: rect,
                options: [.mouseEnteredAndExited, .activeAlways],
                owner: self,
                userInfo: nil
            )
        )
    }

    override func mouseEntered(with event: NSEvent) {}
    override func mouseExited(with event: NSEvent) {}

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onDrag?(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { onDrag?(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = Self.urls(from: sender)
        onDrag?(false)
        guard !urls.isEmpty else { return false }
        onDrop?(urls)
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) { onDrag?(false) }

    private static func urls(from sender: NSDraggingInfo) -> [URL] {
        let pasteboard = sender.draggingPasteboard
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            return urls
        }
        if let paths = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            return paths.map { URL(fileURLWithPath: $0) }
        }
        return []
    }
}

@MainActor
final class NotchWindowController: NSObject {
    private let store: AppStore
    private let panel = NotchPanel(
        contentRect: NSRect(x: 0, y: 0, width: 540, height: 220),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    private let rootView = ClickThroughView(frame: .zero)
    private let dropView = DropHostView(frame: .zero)
    private let hosting: FirstMouseHostingView<NotchIslandView>
    private var cancellables = Set<AnyCancellable>()

    init(store: AppStore) {
        self.store = store
        hosting = FirstMouseHostingView(rootView: NotchIslandView(store: store))
        super.init()
        configurePanel()
        bind()
        layout()
    }

    func show() {
        layout()
        panel.orderFrontRegardless()
    }

    private func configurePanel() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovable = false
        panel.isFloatingPanel = true
        // After isFloatingPanel (which resets the level to .floating): sit just above
        // the menu bar (24) so menu titles never draw over the island.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.animationBehavior = .none
        panel.acceptsMouseMovedEvents = true
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true

        hosting.safeAreaRegions = []
        hosting.autoresizingMask = [.width, .height]
        dropView.autoresizingMask = [.width, .height]
        dropView.addSubview(hosting)
        rootView.addSubview(dropView)
        panel.contentView = rootView

        dropView.onHover = nil
        dropView.onClick = nil
        dropView.onDrop = { [weak self] urls in self?.store.drop(urls) }
        dropView.onDrag = { [weak self] active in
            self?.store.isDropTargeted = active
            if active {
                self?.store.isExpanded = true
                self?.store.tab = .files
            }
        }
    }

    private func bind() {
        Publishers.Merge4(
            store.$isExpanded.map { _ in () },
            store.$isDropTargeted.map { _ in () },
            store.$timerRunning.map { _ in () },
            store.$nowPlaying.map { $0?.isPlaying == true }.removeDuplicates().map { _ in () }
        )
        .merge(with: store.$peeking.map { _ in () })
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.updateHitRect() }
        .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.layout() }
            .store(in: &cancellables)
    }

    private func layout() {
        let screen = NotchMetrics.hostScreen()
        let geo = NotchMetrics.geometry(on: screen)
        if abs(store.notchWidth - geo.width) > 0.5 || abs(store.notchHeight - geo.height) > 0.5 {
            store.notchWidth = geo.width
            store.notchHeight = geo.height
        }
        let windowSize = NSSize(width: 540, height: 220)
        panel.setFrame(
            NSRect(
                x: geo.centerX - windowSize.width / 2,
                y: screen.frame.maxY - windowSize.height,
                width: windowSize.width,
                height: windowSize.height
            ),
            display: true
        )
        rootView.frame = CGRect(origin: .zero, size: windowSize)
        dropView.frame = rootView.bounds
        hosting.frame = dropView.bounds
        updateHitRect()
    }

    private func updateHitRect() {
        let windowSize = panel.frame.size
        let size = store.islandSize
        let island = CGRect(
            x: (windowSize.width - size.width) / 2,
            y: windowSize.height - size.height,
            width: size.width,
            height: size.height
        )
        rootView.interactiveRect = island
        dropView.trackingRect = island
    }
}
