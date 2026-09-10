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
            let height = max(screen.safeAreaInsets.top, 32)
            let centerX = (left.maxX + right.minX) / 2
            return (centerX, width, height)
        }
        return (screen.frame.midX, 186, 32)
    }

    static func mouseIsNearNotch(_ location: NSPoint) -> Bool {
        let screen = hostScreen()
        let geo = geometry(on: screen)
        let zone = NSRect(
            x: geo.centerX - max(geo.width, 240) / 2,
            y: screen.frame.maxY - 88,
            width: max(geo.width, 240),
            height: 88
        )
        return zone.contains(location)
    }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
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
        addTrackingArea(
            NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
        )
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    override func mouseDown(with event: NSEvent) {
        onClick?()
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
        contentRect: NSRect(x: 0, y: 0, width: 560, height: 260),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: false
    )
    private let rootView = ClickThroughView(frame: .zero)
    private let dropView = DropHostView(frame: .zero)
    private let hosting: NSHostingView<NotchIslandView>
    private var cancellables = Set<AnyCancellable>()

    init(store: AppStore) {
        self.store = store
        hosting = NSHostingView(rootView: NotchIslandView(store: store))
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
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovable = false
        panel.isFloatingPanel = true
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

        dropView.onHover = { [weak self] hovering in self?.store.hoverChanged(hovering) }
        dropView.onClick = { [weak self] in self?.store.clickedCollapsed() }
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
        store.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.layout() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.layout() }
            .store(in: &cancellables)
    }

    private func layout() {
        let screen = NotchMetrics.hostScreen()
        let geo = NotchMetrics.geometry(on: screen)
        let windowSize = NSSize(width: 560, height: 260)
        panel.setFrame(
            NSRect(
                x: geo.centerX - windowSize.width / 2,
                y: screen.frame.maxY - windowSize.height,
                width: windowSize.width,
                height: windowSize.height
            ),
            display: true
        )

        let expanded = store.isExpanded || store.isDropTargeted
        let width: CGFloat = expanded ? 508 : (store.nowPlaying != nil || store.timerRunning ? geo.width + 72 : geo.width)
        let height: CGFloat = expanded ? 196 : geo.height
        let island = CGRect(
            x: (windowSize.width - width) / 2,
            y: windowSize.height - height,
            width: width,
            height: height
        )
        rootView.frame = CGRect(origin: .zero, size: windowSize)
        rootView.interactiveRect = island
        dropView.frame = island
        hosting.frame = dropView.bounds
    }
}
