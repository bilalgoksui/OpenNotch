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
        .padding(.bottom, 14)
        .padding(.top, 10)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Theme.muted)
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
            artwork(item)
                .frame(width: 92, height: 92)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(item.playerName) · \(item.artist)")
                        .font(.system(size: 12, weight: .medium))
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

                HStack(spacing: 22) {
                    Spacer()
                    control("backward.end.fill") {
                        store.media.send(.previous, current: item)
                    }
                    control(item.isPlaying ? "pause.fill" : "play.fill", large: true) {
                        store.media.send(.toggle, current: item)
                    }
                    control("forward.end.fill") {
                        store.media.send(.next, current: item)
                    }
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func artwork(_ item: NowPlaying) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.12), Color.white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let image = item.artwork {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func control(_ symbol: String, large: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: large ? 18 : 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: large ? 34 : 24, height: large ? 34 : 24)
        }
        .buttonStyle(.plain)
    }
}

struct ProgressRail: View {
    var progress: Double
    var elapsed: TimeInterval
    var duration: TimeInterval
    var onSeek: (Double) -> Void

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let width = max(0, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule()
                        .fill(Color.white)
                        .frame(width: max(6, width * progress))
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
            .frame(height: 4)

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
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
        .padding(.top, 8)
    }
}

struct ShelfTile: View {
    let item: ShelfItem
    var onRemove: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: item.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 42, height: 42)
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
                .frame(width: 64)
        }
        .padding(8)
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
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
        .padding(.top, 8)
    }

    private var timer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("Focus timer", "Odak sayacı"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Text(store.timerRunning ? Formatters.clock(store.timerRemaining) : "\(store.timerMinutes):00")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
            HStack(spacing: 6) {
                ForEach([5, 15, 25, 45], id: \.self) { minutes in
                    Button("\(minutes)m") { store.timerMinutes = minutes }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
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
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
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
                        ForEach(store.clips.prefix(6)) { item in
                            Button {
                                store.copyClip(item)
                            } label: {
                                Text(item.preview)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(7)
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
        VStack(alignment: .leading, spacing: 10) {
            Text("OpenNotch")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
            Text(L10n.t("Free, open source, no paywall.", "Ücretsiz, açık kaynak, kilit yok."))
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)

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
            }

            Link(L10n.t("GitHub repository", "GitHub deposu"), destination: URL(string: "https://github.com/bilalgoksui/OpenNotch")!)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.accent)

            Button(L10n.t("Quit OpenNotch", "OpenNotch’tan çık")) {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.8))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func toggle(_ title: String, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        Button {
            set(!isOn)
        } label: {
            HStack {
                Text(title)
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Theme.accent : Theme.muted)
            }
            .font(.system(size: 12, weight: .medium))
        }
        .buttonStyle(.plain)
    }
}
