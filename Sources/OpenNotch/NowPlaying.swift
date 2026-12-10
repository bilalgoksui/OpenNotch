import AppKit
import Foundation

struct NowPlaying: Equatable {
    enum Player: String {
        case spotify
        case music
    }

    var player: Player
    var title: String
    var artist: String
    var album: String
    var elapsed: TimeInterval
    var duration: TimeInterval
    var isPlaying: Bool
    var artworkURL: String?
    var artwork: NSImage?
    var volume: Int = 50

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, elapsed / duration))
    }

    var bundleID: String {
        switch player {
        case .spotify: "com.spotify.client"
        case .music: "com.apple.Music"
        }
    }

    /// The real app icon of the source player (Spotify / Music).
    var appIcon: NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    var playerName: String {
        switch player {
        case .spotify: "Spotify"
        case .music: L10n.t("Music", "Müzik")
        }
    }

    static func == (lhs: NowPlaying, rhs: NowPlaying) -> Bool {
        lhs.player == rhs.player
            && lhs.title == rhs.title
            && lhs.artist == rhs.artist
            && lhs.album == rhs.album
            && lhs.isPlaying == rhs.isPlaying
            && abs(lhs.elapsed - rhs.elapsed) < 0.4
            && abs(lhs.duration - rhs.duration) < 0.4
            && lhs.artworkURL == rhs.artworkURL
            && lhs.volume == rhs.volume
            && (lhs.artwork == nil) == (rhs.artwork == nil)
    }
}

enum MediaCommand {
    case toggle
    case next
    case previous
    case seek(TimeInterval)
    case volume(Int)
}

@MainActor
final class NowPlayingService {
    private var timer: Timer?
    private var artworkCache: [String: NSImage] = [:]
    private var lastArtworkKey: String?
    private var pollInFlight = false
    private(set) var lastError: String?

    var onChange: ((NowPlaying?) -> Void)?

    func start() {
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func send(_ command: MediaCommand, current: NowPlaying?) {
        guard let current else { return }
        let target = current.player == .spotify ? "Spotify" : "Music"
        let script: String
        switch command {
        case .toggle:
            script = "tell application \"\(target)\" to playpause"
        case .next:
            script = "tell application \"\(target)\" to next track"
        case .previous:
            script = "tell application \"\(target)\" to previous track"
        case .seek(let time):
            script = "tell application \"\(target)\" to set player position to \(max(0, time))"
        case .volume(let level):
            script = "tell application \"\(target)\" to set sound volume to \(min(100, max(0, level)))"
        }
        Task.detached { [weak self] in
            _ = AppleScript.run(script)
            await MainActor.run { self?.poll() }
        }
    }

    func requestAccess() {
        Task.detached {
            _ = AppleScript.run("tell application \"Spotify\" to get player state")
            _ = AppleScript.run("tell application \"Music\" to get player state")
        }
    }

    private func poll() {
        guard !pollInFlight else { return }
        pollInFlight = true
        let running = NSWorkspace.shared.runningApplications
        let spotifyOn = running.contains { $0.bundleIdentifier == "com.spotify.client" }
        let musicOn = running.contains { $0.bundleIdentifier == "com.apple.Music" }
        let spotifyScript = Self.spotifyScript
        let musicScript = Self.musicScript

        Task.detached { [weak self] in
            let spotify = spotifyOn ? NowPlayingService.parse(player: .spotify, raw: AppleScript.run(spotifyScript)) : nil
            let music = musicOn ? NowPlayingService.parse(player: .music, raw: AppleScript.run(musicScript)) : nil
            await MainActor.run {
                self?.applyPoll(spotify: spotify, music: music)
                self?.pollInFlight = false
            }
        }
    }

    private func applyPoll(spotify: NowPlaying?, music: NowPlaying?) {
        let picked: NowPlaying?
        if let spotify, spotify.isPlaying {
            picked = spotify
        } else if let music, music.isPlaying {
            picked = music
        } else {
            picked = spotify ?? music
        }

        if let picked {
            hydrateArtwork(picked)
        } else {
            lastArtworkKey = nil
            onChange?(nil)
        }
    }

    nonisolated static func parse(player: NowPlaying.Player, raw: String?) -> NowPlaying? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "off" || trimmed == "stopped" { return nil }
        let parts = trimmed.components(separatedBy: "|||")
        guard parts.count >= 6 else { return nil }

        let state = parts[0].lowercased()
        if state.contains("stop") { return nil }

        let durationRaw = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        let duration: TimeInterval = player == .spotify ? durationRaw / 1000.0 : durationRaw
        let elapsed = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let art = parts.count > 6 ? parts[6] : ""
        let volume = parts.count > 7 ? Int(parts[7]) ?? 50 : 50

        return NowPlaying(
            player: player,
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            elapsed: elapsed,
            duration: max(duration, 0),
            isPlaying: state.contains("play") && !state.contains("pause"),
            artworkURL: art.isEmpty ? nil : art,
            artwork: nil,
            volume: volume
        )
    }

    private func hydrateArtwork(_ item: NowPlaying) {
        var next = item
        let key: String
        if let url = item.artworkURL, !url.isEmpty {
            key = url
        } else {
            key = "\(item.player.rawValue)|\(item.artist)|\(item.album)|\(item.title)"
        }

        if let cached = artworkCache[key] {
            next.artwork = cached
            lastArtworkKey = key
            onChange?(next)
            return
        }

        if lastArtworkKey != key {
            onChange?(next)
        }

        if let urlString = item.artworkURL, let url = URL(string: urlString), url.scheme?.hasPrefix("http") == true {
            Task {
                do {
                    let (data, _) = try await URLSession.shared.data(from: url)
                    if let image = NSImage(data: data) {
                        await MainActor.run {
                            self.artworkCache[key] = image
                            self.lastArtworkKey = key
                            var updated = item
                            updated.artwork = image
                            self.onChange?(updated)
                        }
                    }
                } catch {
                    await MainActor.run { self.onChange?(next) }
                }
            }
            return
        }

        if item.player == .music {
            let script = Self.musicArtworkScript
            Task.detached {
                let data = AppleScript.runData(script)
                let image = data.flatMap { NSImage(data: $0) }
                await MainActor.run {
                    if let image {
                        self.artworkCache[key] = image
                        self.lastArtworkKey = key
                        var updated = item
                        updated.artwork = image
                        self.onChange?(updated)
                    } else if self.lastArtworkKey != key {
                        self.onChange?(next)
                    }
                }
            }
            return
        }

        lastArtworkKey = key
        onChange?(next)
    }

    private static let spotifyScript = """
    tell application "Spotify"
      if player state is stopped then return "stopped"
      set t to current track
      set sep to "|||"
      return (player state as text) & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & (player position as text) & sep & ((duration of t) as text) & sep & (artwork url of t) & sep & (sound volume as text)
    end tell
    """

    private static let musicScript = """
    tell application "Music"
      if player state is stopped then return "stopped"
      set t to current track
      set sep to "|||"
      return (player state as text) & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & (player position as text) & sep & ((duration of t) as text) & sep & "" & sep & (sound volume as text)
    end tell
    """

    private static let musicArtworkScript = """
    tell application "Music"
      try
        return raw data of artwork 1 of current track
      on error
        return ""
      end try
    end tell
    """
}

enum AppleScript {
    static func run(_ source: String) -> String? {
        let process = Process()
        let stdout = Pipe()
        let stderr = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        process.standardOutput = stdout
        process.standardError = stderr
        do {
            try process.run()
        } catch {
            return nil
        }

        let deadline = Date().addingTimeInterval(2.5)
        while process.isRunning, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }

        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func runData(_ source: String) -> Data? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.data
    }
}
