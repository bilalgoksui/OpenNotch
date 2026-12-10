import SwiftUI

struct IslandShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(18, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height - radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.width - radius, y: rect.height),
            control: CGPoint(x: rect.width, y: rect.height)
        )
        path.addLine(to: CGPoint(x: radius, y: rect.height))
        path.addQuadCurve(
            to: CGPoint(x: 0, y: rect.height - radius),
            control: CGPoint(x: 0, y: rect.height)
        )
        path.closeSubpath()
        return path
    }
}

struct NotchIslandView: View {
    @ObservedObject var store: AppStore
    @State private var tint = Theme.accent

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                IslandShape()
                    .fill(Theme.island)
                    .shadow(color: .black.opacity(store.showExpanded ? 0.4 : 0), radius: 14, y: 6)

                collapsed
                    .opacity(store.showExpanded ? 0 : 1)
                    .allowsHitTesting(!store.showExpanded)

                expanded
                    .opacity(store.showExpanded ? 1 : 0)
                    .allowsHitTesting(store.showExpanded)
            }
            .frame(width: store.islandSize.width, height: store.islandSize.height, alignment: .top)
            .clipShape(IslandShape())
            .contentShape(Rectangle())
            .animation(Motion.island, value: store.showExpanded)
            .animation(Motion.island, value: store.islandLive)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: store.nowPlaying?.artworkURL) { _, _ in
            tint = ArtworkTint.color(from: store.nowPlaying?.artwork)
        }
        .onChange(of: store.nowPlaying?.artwork != nil) { _, _ in
            tint = ArtworkTint.color(from: store.nowPlaying?.artwork)
        }
    }

    private var collapsed: some View {
        HStack(spacing: 8) {
            if let item = store.nowPlaying {
                AlbumArt(image: item.artwork, corner: 6)
                    .frame(width: 22, height: 22)
            } else if store.timerRunning {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.accent)
            }

            Spacer(minLength: 8)

            if let item = store.nowPlaying {
                WaveformView(playing: item.isPlaying, color: tint)
                    .frame(width: 22, height: 16)
            } else if store.timerRunning {
                Text(Formatters.clock(store.timerRemaining))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var expanded: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.08))
            Group {
                if store.showingSettings {
                    SettingsPane(store: store)
                } else if store.isDropTargeted {
                    FilesPane(store: store)
                } else {
                    switch store.tab {
                    case .music:
                        MusicPane(store: store)
                    case .files:
                        FilesPane(store: store)
                    case .tools:
                        ToolsPane(store: store)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 2)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "button.roundedtop.horizontal.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 28, height: 30)

            ForEach(Tab.allCases) { tab in
                IslandIcon(
                    symbol: tab.symbol,
                    selected: store.tab == tab && !store.showingSettings,
                    title: tab.title
                ) {
                    store.tab = tab
                    store.showingSettings = false
                }
            }

            Spacer()

            IslandIcon(
                symbol: "gearshape.fill",
                selected: store.showingSettings,
                title: L10n.t("Settings", "Ayarlar")
            ) {
                store.showingSettings.toggle()
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 30)
        .contentShape(Rectangle())
    }
}

struct IslandIcon: View {
    var symbol: String
    var selected: Bool
    var title: String
    var action: () -> Void

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(selected ? Color.white : Theme.muted)
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.1) : Color.white.opacity(0.001))
            )
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .help(title)
    }
}

struct AlbumArt: View {
    var image: NSImage?
    var corner: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), Color.white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: min(28, corner + 10), weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

struct WaveformView: View {
    var playing: Bool
    var color: Color
    var bars: Int = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !playing)) { timeline in
            let t = playing ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, size in
                let gap = max(1.6, size.width * 0.09)
                let width = max(2, (size.width - gap * CGFloat(bars - 1)) / CGFloat(bars))
                for index in 0..<bars {
                    let i = Double(index)
                    let wave = sin(t * (2.7 + i * 0.62) + i * 0.95)
                    let chop = sin(t * (4.3 + i * 0.28) + i * 1.8)
                    let slow = sin(t * 1.15 + i * 0.4)
                    let mixed = playing ? (0.5 * wave + 0.32 * chop + 0.18 * slow) : -0.7
                    let amp = (mixed + 1) / 2
                    let height = max(width, size.height * (playing ? (0.18 + 0.82 * amp) : 0.2))
                    let x = CGFloat(index) * (width + gap)
                    let y = (size.height - height) / 2
                    let rect = CGRect(x: x, y: y, width: width, height: height)
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: width / 2),
                        with: .color(color)
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }
}
