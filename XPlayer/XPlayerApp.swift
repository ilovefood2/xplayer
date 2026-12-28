// SPDX-License-Identifier: MIT
import SwiftUI

@main
struct XPlayerApp: App {
    @StateObject private var library = LibraryStore()
    @StateObject private var playback = PlaybackController()
    @StateObject private var mediaInfo = MediaInfoStore()
    @StateObject private var network = NetworkStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack { FolderScreen(folder: "") }
                    .tabItem { Label("Library", systemImage: "folder.fill") }
                NavigationStack { FavoritesScreen() }
                    .tabItem { Label("Favorites", systemImage: "heart.fill") }
                NavigationStack { PlaylistsScreen() }
                    .tabItem { Label("Playlists", systemImage: "text.line.first.and.arrowtriangle.forward") }
                NavigationStack { NetworkScreen() }
                    .tabItem { Label("Network", systemImage: "network") }
            }
            .tint(.teal)
            .environmentObject(library)
            .environmentObject(playback)
            .environmentObject(mediaInfo)
            .environmentObject(network)
            .allowsHitTesting(!playback.isPresented || playback.isMinimized)
            .accessibilityHidden(playback.isPresented && !playback.isMinimized)
            .overlay {
                if playback.isPresented {
                    PlayerOverlay(playback: playback)
                        .environmentObject(network)
                }
            }
            .alert("xplayer", isPresented: Binding(get: { library.notice != nil }, set: { if !$0 { library.notice = nil } })) {
                Button("OK", role: .cancel) { library.notice = nil }
            } message: { Text(library.notice ?? "") }
            .overlay {
                if library.isImporting {
                    ZStack {
                        Color.black.opacity(0.5).ignoresSafeArea()
                        VStack(spacing: 16) {
                            ProgressView()
                            Text("Importing videos…").font(.headline)
                            Text("Keep xplayer open until the copy finishes.").font(.caption).foregroundStyle(.secondary)
                        }.padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
                    }
                }
            }
            .onOpenURL { url in Task { await library.open(url, playback: playback) } }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { playback.enterForeground() }
                if phase == .active && !library.isImporting { library.refresh() }
                if phase == .background { playback.enterBackground() }
            }
        }
    }
}

private struct PlayerOverlay: View {
    @ObservedObject var playback: PlaybackController
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let frame = playerFrame(in: geometry)
            let insets = geometry.safeAreaInsets
            let horizontalInset = max(insets.leading, insets.trailing)
            // Keep the same video surface attached while its size and position change.
            PlayerScreen(playback: playback)
                .environment(\.colorScheme, .dark)
                .tint(.mint)
                .frame(width: frame.width, height: frame.height)
                // NavigationStack draws its edge buttons past the content's safe area.
                // Keep the mini player's rounded clip clear of them at full size.
                .padding(.horizontal, playback.isMinimized ? 0 : horizontalInset)
                .clipShape(RoundedRectangle(cornerRadius: playback.isMinimized ? 16 : 0))
                .shadow(radius: playback.isMinimized ? 8 : 0)
                .position(x: frame.midX, y: frame.midY)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: playback.isMinimized)
        }
        .background {
            if !playback.isMinimized { Color.black.ignoresSafeArea() }
        }
    }

    private func playerFrame(in geometry: GeometryProxy) -> CGRect {
        var folds: [CGRect] = []
        var occlusions: [CGRect] = []
        if #available(iOS 27.1, *) {
            folds = geometry.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed).map(\.frame)
            occlusions = geometry.reservedRegions(kind: .occlusion, layoutDirectionBehavior: .fixed).map(\.frame)
        }
        let bounds = CGRect(origin: .zero, size: geometry.size)
        if playback.isMinimized {
            return PlayerLayout.miniFrame(in: bounds, avoiding: folds + occlusions, rightToLeft: layoutDirection == .rightToLeft)
        }
        // When a fold divides the display, keep the video and its controls together.
        return folds.isEmpty ? bounds : PlayerLayout.fullFrame(in: bounds, avoiding: folds + occlusions)
    }
}

enum PlayerLayout {
    static func miniFrame(in bounds: CGRect, avoiding regions: [CGRect], rightToLeft: Bool = false) -> CGRect {
        // Leave room for the system tab bar on compact iPhones.
        let bottom = min(58, bounds.height / 4)
        let safeBounds = CGRect(x: bounds.minX + 12, y: bounds.minY + 12,
                                width: max(0, bounds.width - 24), height: max(0, bounds.height - bottom - 12))
        let preferredWidth = min(280, max(180, bounds.width * 0.55))
        let candidates = clearAreas(in: safeBounds, avoiding: regions).map { area in
            let width = min(preferredWidth, area.width, max(0, (area.height - 44) * 16 / 9))
            let height = min(area.height, width * 9 / 16 + 44)
            let x = rightToLeft ? area.minX : area.maxX - width
            return CGRect(x: x, y: area.maxY - height, width: width, height: height)
        }
        return candidates.max { first, second in
            if first.width != second.width { return first.width < second.width }
            if first.maxY != second.maxY { return first.maxY < second.maxY }
            return rightToLeft ? first.minX > second.minX : first.maxX < second.maxX
        } ?? .zero
    }

    static func fullFrame(in bounds: CGRect, avoiding regions: [CGRect]) -> CGRect {
        clearAreas(in: bounds, avoiding: regions).max {
            $0.width * $0.height < $1.width * $1.height
        } ?? bounds
    }

    private static func clearAreas(in bounds: CGRect, avoiding regions: [CGRect]) -> [CGRect] {
        regions.reduce([bounds]) { areas, region in
            areas.flatMap { area -> [CGRect] in
                let blocked = area.intersection(region)
                guard !blocked.isNull else { return [area] }
                return [
                    CGRect(x: area.minX, y: area.minY, width: area.width, height: blocked.minY - area.minY),
                    CGRect(x: area.minX, y: area.minY, width: blocked.minX - area.minX, height: area.height),
                    CGRect(x: blocked.maxX, y: area.minY, width: area.maxX - blocked.maxX, height: area.height),
                    CGRect(x: area.minX, y: blocked.maxY, width: area.width, height: area.maxY - blocked.maxY)
                ].filter { !$0.isEmpty }
            }
        }
    }
}
