import SwiftUI

struct IslandShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(24, rect.height / 2)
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

    var body: some View {
        ZStack(alignment: .top) {
            IslandShape()
                .fill(Theme.island)
                .shadow(color: .black.opacity(store.isExpanded ? 0.45 : 0), radius: 18, y: 8)

            if store.isExpanded || store.isDropTargeted {
                expanded
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            } else {
                collapsed
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipShape(IslandShape())
        .animation(.spring(duration: 0.38, bounce: 0.12), value: store.isExpanded)
        .animation(.spring(duration: 0.38, bounce: 0.12), value: store.isDropTargeted)
        .animation(.easeInOut(duration: 0.2), value: store.tab)
    }

    private var collapsed: some View {
        HStack(spacing: 8) {
            if let art = store.nowPlaying?.artwork {
                Image(nsImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            } else if store.timerRunning {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.accent)
            }

            Spacer(minLength: 0)

            if store.nowPlaying?.isPlaying == true {
                EqualizerView()
                    .frame(width: 14, height: 12)
            } else if store.timerRunning {
                Text(Formatters.clock(store.timerRemaining))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
            } else if store.nowPlaying != nil {
                Image(systemName: "pause.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var expanded: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.08))
            Group {
                if store.showingSettings {
                    SettingsPane(store: store)
                } else if store.isDropTargeted && store.tab == .files {
                    FilesPane(store: store)
                } else {
                    switch store.tab {
                    case .music: MusicPane(store: store)
                    case .files: FilesPane(store: store)
                    case .tools: ToolsPane(store: store)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 2)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "button.roundedtop.horizontal.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.accent)

            ForEach(Tab.allCases) { tab in
                Button {
                    store.tab = tab
                    store.showingSettings = false
                } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.tab == tab && !store.showingSettings ? Color.white : Theme.muted)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(store.tab == tab && !store.showingSettings ? Color.white.opacity(0.08) : .clear)
                        )
                }
                .buttonStyle(.plain)
                .help(tab.title)
            }

            Spacer()

            Button {
                store.showingSettings.toggle()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(store.showingSettings ? Color.white : Theme.muted)
            }
            .buttonStyle(.plain)
            .help(L10n.t("Settings", "Ayarlar"))
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
    }
}

struct EqualizerView: View {
    @State private var bump = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 2, height: bump ? heights[index].0 : heights[index].1)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true)) {
                bump = true
            }
        }
    }

    private var heights: [(CGFloat, CGFloat)] {
        [(11, 4), (7, 12), (10, 5)]
    }
}
