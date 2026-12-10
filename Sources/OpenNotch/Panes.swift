import SwiftUI

struct MusicPane: View {
    @ObservedObject var store: AppStore

    var body: some View {
        Group {
            if let item = store.nowPlaying {
                playing(item)
            } else {
                empty
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .padding(.top, 4)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Text(L10n.t("Nothing is playing", "Şu an bir şey çalmıyor"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Text(L10n.t(
                "Start Spotify or Apple Music. First use may ask permission to control those apps.",
                "Spotify veya Apple Music’i aç. İlk kullanımda bu uygulamaları kontrol etme izni isteyebilir."
            ))
            .font(.system(size: 11))
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 360)

            Button(L10n.t("Request access", "İzin iste")) {
                store.media.requestAccess()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(0.1)))
            .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func playing(_ item: NowPlaying) -> some View {
        HStack(spacing: 14) {
            AlbumArt(image: item.artwork, corner: 12)
                .frame(width: 84, height: 84)
                .overlay(alignment: .bottomTrailing) {
                    if let icon = item.appIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 22, height: 22)
                            .shadow(color: .black.opacity(0.5), radius: 3)
                            .offset(x: 5, y: 5)
                            .help(item.playerName)
                    }
                }

            VStack(spacing: 6) {
                VStack(spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(item.artist)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }

                ProgressRail(
                    progress: item.progress,
                    elapsed: item.elapsed,
                    duration: item.duration
                ) { fraction in
                    store.media.send(.seek(fraction * max(item.duration, 1)), current: item)
                }

                HStack(spacing: 18) {
                    control("backward.fill") {
                        store.media.send(.previous, current: item)
                    }
                    playButton(item)
                    control("forward.fill") {
                        store.media.send(.next, current: item)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            VolumeRail(volume: item.volume) { level in
                store.media.send(.volume(level), current: item)
            }
            .frame(width: 20, height: 84)
        }
    }

    private func control(_ symbol: String, action: @escaping () -> Void) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 32)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }

    private func playButton(_ item: NowPlaying) -> some View {
        Image(systemName: item.isPlaying ? "pause.fill" : "play.fill")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: 34, height: 34)
            .background(Circle().fill(Color.white))
            .contentShape(Circle())
            .onTapGesture { store.media.send(.toggle, current: item) }
    }
}

struct VolumeRail: View {
    var volume: Int
    var onChange: (Int) -> Void
    @State private var dragLevel: Double?
    @State private var lastSent = -100

    private var level: Double { dragLevel ?? Double(volume) / 100 }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule().fill(Color.white).frame(height: max(4, geo.size.height * level))
                }
                .frame(width: 5)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let next = min(1, max(0, 1 - value.location.y / max(geo.size.height, 1)))
                            dragLevel = next
                            let target = Int((next * 100).rounded())
                            if abs(target - lastSent) >= 4 {
                                lastSent = target
                                onChange(target)
                            }
                        }
                        .onEnded { _ in
                            let target = Int((level * 100).rounded())
                            if target != lastSent { onChange(target) }
                            lastSent = -100
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { dragLevel = nil }
                        }
                )
            }
            Image(systemName: level <= 0.01 ? "speaker.slash.fill" : level < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.muted)
                .frame(height: 12)
        }
        .help(L10n.t("Volume", "Ses"))
    }
}

struct ProgressRail: View {
    var progress: Double
    var elapsed: TimeInterval
    var duration: TimeInterval
    var onSeek: (Double) -> Void

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { geo in
                let width = max(0, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule()
                        .fill(Color.white)
                        .frame(width: max(5, width * progress))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { value in
                            let fraction = min(1, max(0, value.location.x / max(width, 1)))
                            onSeek(fraction)
                        }
                )
            }
            .frame(height: 3)

            HStack {
                Text(Formatters.clock(elapsed))
                Spacer()
                Text(Formatters.remaining(elapsed, duration))
            }
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.muted)
            .monospacedDigit()
        }
    }
}

struct FilesPane: View {
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.isDropTargeted
                     ? L10n.t("Drop to hold", "Bırak, burada dursun")
                     : L10n.t("File shelf", "Dosya rafı"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                if !store.shelf.isEmpty {
                    Button(L10n.t("Clear", "Temizle")) {
                        store.clearShelf()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                }
            }

            if store.shelf.isEmpty {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(store.isDropTargeted ? Theme.accent : Color.white.opacity(0.18))
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(store.isDropTargeted ? Theme.accent.opacity(0.12) : Color.white.opacity(0.03))
                    )
                    .overlay {
                        VStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 18, weight: .semibold))
                            Text(L10n.t("Drag files into the notch", "Dosyaları notch’a sürükle"))
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(Theme.muted)
                    }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(store.shelf) { item in
                            ShelfTile(item: item) {
                                store.removeShelf(item.id)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .padding(.top, 2)
    }
}

struct ShelfTile: View {
    let item: ShelfItem
    var onRemove: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: item.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 32, height: 32)
                    .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }

                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.black.opacity(0.7))
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .offset(x: 6, y: -6)
            }
            Text(item.name)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(width: 56)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.06)))
        .contextMenu {
            Button(L10n.t("Reveal in Finder", "Finder’da göster")) {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }
            Button(L10n.t("Remove", "Kaldır"), role: .destructive, action: onRemove)
        }
    }
}

struct ToolsPane: View {
    @ObservedObject var store: AppStore

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            timer
            clipboard
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .padding(.top, 2)
    }

    private var timer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t("Focus timer", "Odak sayacı"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text(store.timerRunning ? Formatters.clock(store.timerRemaining) : "\(store.timerMinutes):00")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
            }
            HStack(spacing: 5) {
                ForEach([5, 15, 25, 45], id: \.self) { minutes in
                    Button("\(minutes)") { store.timerMinutes = minutes }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 26, height: 20)
                        .background(Capsule().fill(store.timerMinutes == minutes ? Color.white.opacity(0.16) : Color.white.opacity(0.06)))
                        .foregroundStyle(.white)
                        .disabled(store.timerRunning)
                }
            }
            Button(store.timerRunning ? L10n.t("Stop", "Durdur") : L10n.t("Start", "Başlat")) {
                store.timerRunning ? store.stopTimer() : store.startTimer()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 22)
            .background(Capsule().fill(Theme.accent))
            .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var clipboard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("Clipboard", "Pano"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            if store.clips.isEmpty {
                Text(L10n.t("Copy something and it shows up here.", "Bir şey kopyala, burada görünsün."))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(store.clips.prefix(10)) { item in
                            Button {
                                store.copyClip(item)
                            } label: {
                                Text(item.preview)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsPane: View {
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            toggle(L10n.t("Expand on hover", "Üzerine gelince aç"), isOn: store.settings.expandOnHover) {
                store.settings.expandOnHover = $0
                store.refreshSettings()
            }
            toggle(L10n.t("Launch at login", "Açılışta başlat"), isOn: store.launchAtLoginEnabled) {
                _ = $0
                store.toggleLaunchAtLogin()
            }

            if let error = store.settingsError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
            }

            HStack {
                Link(L10n.t("GitHub", "GitHub"), destination: URL(string: "https://github.com/bilalgoksui/OpenNotch")!)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Spacer()
                Button(L10n.t("Quit OpenNotch", "OpenNotch’tan çık")) { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func toggle(_ title: String, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isOn ? Theme.accent : Theme.muted)
        }
        .font(.system(size: 12, weight: .medium))
        .frame(height: 22)
        .contentShape(Rectangle())
        .onTapGesture { set(!isOn) }
    }
}
