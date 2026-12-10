import AppKit
import Combine
import Foundation

@MainActor
final class AppStore: ObservableObject {
    @Published var isExpanded = false
    @Published var isDropTargeted = false
    @Published var tab: Tab = .music
    @Published var nowPlaying: NowPlaying?
    @Published var shelf: [ShelfItem] = []
    @Published var clips: [ClipItem] = []
    @Published var showingSettings = false
    @Published var settingsError: String?
    @Published var launchAtLoginEnabled = LaunchAtLogin.isEnabled
    @Published var timerRemaining: TimeInterval = 0
    @Published var timerRunning = false
    @Published var timerMinutes: Int = 25
    @Published var settingsTick = 0
    @Published var notchWidth: CGFloat = 186
    @Published var notchHeight: CGFloat = 32
    /// Brief "new song" banner under the notch.
    @Published var peeking = false

    let media = NowPlayingService()
    let files = FileShelf()
    var settings = AppSettings()

    private var collapseWork: DispatchWorkItem?
    private var expandWork: DispatchWorkItem?
    private var clipTimer: Timer?
    private var focusTimer: Timer?
    private var hoverTimer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var globalMonitors: [Any] = []
    private var pinnedOpen = false
    private var peekWork: DispatchWorkItem?

    var showExpanded: Bool { isExpanded || isDropTargeted }

    static let expandedWidth: CGFloat = 440
    static let expandedBody: CGFloat = 120
    static let liveSide: CGFloat = 40

    /// Closed: drawn slightly inside the hardware notch so no LCD "black" pixel shows.
    var islandLive: Bool { nowPlaying?.isPlaying == true || timerRunning }

    /// Sides beside the notch plus a thin progress line under it.
    var liveSize: CGSize { CGSize(width: notchWidth + Self.liveSide * 2, height: notchHeight + 5) }
    var peekSize: CGSize { CGSize(width: max(liveSize.width, 300), height: notchHeight + 40) }

    var islandSize: CGSize {
        if showExpanded {
            return CGSize(width: Self.expandedWidth, height: notchHeight + Self.expandedBody)
        }
        if peeking { return peekSize }
        if islandLive { return liveSize }
        return CGSize(width: max(0, notchWidth - 6), height: max(0, notchHeight - 2))
    }

    func start() {
        shelf = files.load()
        media.onChange = { [weak self] item in
            guard let self else { return }
            let old = self.nowPlaying
            self.nowPlaying = item
            if let item, item.isPlaying, let old,
               old.title != item.title || old.artist != item.artist {
                self.peek()
            }
        }
        media.start()
        watchClipboard()
        watchDrags()
        watchHover()
    }

    func stop() {
        media.stop()
        clipTimer?.invalidate()
        focusTimer?.invalidate()
        hoverTimer?.invalidate()
        globalMonitors.forEach { NSEvent.removeMonitor($0) }
        globalMonitors.removeAll()
    }

    func mouseIsOverIsland() -> Bool {
        let point = NSEvent.mouseLocation
        if showExpanded || pinnedOpen {
            let size = CGSize(width: Self.expandedWidth, height: notchHeight + Self.expandedBody)
            return NotchMetrics.hoverZone(size: size, margin: 6).contains(point)
        }
        let closed = peeking || islandLive ? islandSize : CGSize(width: notchWidth, height: notchHeight)
        return NotchMetrics.hoverZone(size: closed, margin: 4).contains(point)
    }

    func hoverChanged(_ hovering: Bool) {
        guard settings.expandOnHover else { return }
        if hovering {
            openFromHover()
        } else {
            scheduleCollapse()
        }
    }

    private func watchHover() {
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.syncHoverFromMouse() }
        }
        if let hoverTimer {
            RunLoop.main.add(hoverTimer, forMode: .common)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] event in
            self?.syncHoverFromMouse()
            return event
        }) {
            globalMonitors.append(local)
        }

        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] _ in
            Task { @MainActor in self?.syncHoverFromMouse() }
        }) {
            globalMonitors.append(global)
        }
    }

    private func syncHoverFromMouse() {
        guard settings.expandOnHover else { return }
        if mouseIsOverIsland() {
            openFromHover()
        } else {
            scheduleCollapse()
        }
    }

    private func openFromHover() {
        collapseWork?.cancel()
        collapseWork = nil
        expandWork?.cancel()
        if !isExpanded {
            if nowPlaying != nil && !isDropTargeted {
                tab = .music
                showingSettings = false
            }
            isExpanded = true
        }
    }

    private func scheduleCollapse() {
        guard !pinnedOpen, !isDropTargeted, isExpanded else { return }
        guard collapseWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.collapseWork = nil
            guard !self.pinnedOpen, !self.isDropTargeted else { return }
            if self.mouseIsOverIsland() { return }
            self.isExpanded = false
            self.showingSettings = false
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + settings.collapseDelayMs / 1000, execute: work)
    }

    private func peek() {
        guard !showExpanded else { return }
        peekWork?.cancel()
        peeking = true
        let work = DispatchWorkItem { [weak self] in self?.peeking = false }
        peekWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8, execute: work)
    }

    func togglePinned() {
        pinnedOpen.toggle()
        isExpanded = pinnedOpen || isExpanded
        if !pinnedOpen {
            hoverChanged(false)
        }
    }

    func clickedCollapsed() {
        tab = .music
        showingSettings = false
        if pinnedOpen {
            pinnedOpen = false
        } else {
            pinnedOpen = true
            isExpanded = true
        }
    }

    func drop(_ urls: [URL]) {
        shelf = files.add(urls: urls, to: shelf)
        tab = .files
        isExpanded = true
        isDropTargeted = false
    }

    func removeShelf(_ id: UUID) {
        shelf = files.remove(id: id, from: shelf)
    }

    func clearShelf() {
        shelf = files.clear(from: shelf)
    }

    func copyClip(_ item: ClipItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.text, forType: .string)
    }

    func startTimer() {
        timerRemaining = TimeInterval(timerMinutes * 60)
        timerRunning = true
        focusTimer?.invalidate()
        focusTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.timerRemaining -= 1
                if self.timerRemaining <= 0 {
                    self.timerRemaining = 0
                    self.timerRunning = false
                    self.focusTimer?.invalidate()
                    NSSound(named: "Glass")?.play()
                }
            }
        }
        if let focusTimer {
            RunLoop.main.add(focusTimer, forMode: .common)
        }
    }

    func stopTimer() {
        timerRunning = false
        focusTimer?.invalidate()
        timerRemaining = 0
    }

    func toggleLaunchAtLogin() {
        let next = !launchAtLoginEnabled
        settingsError = LaunchAtLogin.setEnabled(next)
        launchAtLoginEnabled = LaunchAtLogin.isEnabled
        settingsTick += 1
    }

    func refreshSettings() {
        settingsTick += 1
        launchAtLoginEnabled = LaunchAtLogin.isEnabled
    }

    private func watchClipboard() {
        clipTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.readClipboard() }
        }
        if let clipTimer {
            RunLoop.main.add(clipTimer, forMode: .common)
        }
    }

    private func readClipboard() {
        let board = NSPasteboard.general
        guard board.changeCount != lastChangeCount else { return }
        lastChangeCount = board.changeCount
        guard let text = board.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty else { return }
        if clips.first?.text == text { return }
        clips.insert(ClipItem(id: UUID(), text: text, date: Date()), at: 0)
        if clips.count > 30 {
            clips = Array(clips.prefix(30))
        }
    }

    private func watchDrags() {
        let dragged = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged]) { [weak self] event in
            Task { @MainActor in
                guard let self else { return }
                let pasteboard = NSPasteboard(name: .drag)
                let hasFiles = pasteboard.availableType(from: [.fileURL]) != nil
                    || pasteboard.types?.contains(NSPasteboard.PasteboardType("NSFilenamesPboardType")) == true
                guard hasFiles else { return }
                if NotchMetrics.mouseIsNearNotch(NSEvent.mouseLocation) {
                    self.isDropTargeted = true
                    self.isExpanded = true
                }
            }
        }
        let up = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] _ in
            Task { @MainActor in
                self?.isDropTargeted = false
            }
        }
        if let dragged { globalMonitors.append(dragged) }
        if let up { globalMonitors.append(up) }
    }
}
