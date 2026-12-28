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
    @State private var selectedCorner: UnitPoint?
    @GestureState private var dragOffset: CGSize?

    private var corner: UnitPoint {
        selectedCorner ?? (layoutDirection == .rightToLeft ? .bottomLeading : .bottomTrailing)
    }

    var body: some View {
        GeometryReader { geometry in
            let bounds = CGRect(origin: .zero, size: geometry.size)
            let layout = playerLayout(in: geometry, bounds: bounds)
            let resting = playback.isMinimized ? layout.miniFrame(at: corner) : layout.fullFrame
            let frame = playback.isMinimized ? layout.draggedFrame(from: resting, by: dragOffset) : resting
            // Keep the same video surface attached while its size and position change.
            PlayerScreen(playback: playback)
                .environment(\.colorScheme, .dark)
                .tint(.mint)
                .frame(width: frame.width, height: frame.height)
                .clipShape(RoundedRectangle(cornerRadius: playback.isMinimized ? 16 : 0))
                .shadow(radius: playback.isMinimized ? 8 : 0)
                .highPriorityGesture(moveMiniPlayer(from: resting, in: bounds),
                                     including: playback.isMinimized ? .all : .subviews)
                .position(x: frame.midX, y: frame.midY)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: playback.isMinimized)
                .animation(reduceMotion || dragOffset != nil ? nil : .snappy(duration: 0.25), value: dragOffset == nil)
        }
        .background {
            if !playback.isMinimized { Color.black.ignoresSafeArea() }
        }
    }

    private func moveMiniPlayer(from frame: CGRect, in bounds: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($dragOffset) { value, offset, _ in
                offset = value.translation
            }
            .onEnded { value in
                guard playback.isMinimized else { return }
                selectedCorner = PlayerLayout.nearestCorner(from: frame, by: value.translation, in: bounds)
            }
    }

    private func playerLayout(in geometry: GeometryProxy, bounds: CGRect) -> PlayerLayout {
        var folds: [CGRect] = []
        var occlusions: [CGRect] = []
        if #available(iOS 27.1, *) {
            folds = geometry.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed).map(\.frame)
            occlusions = geometry.reservedRegions(kind: .occlusion, layoutDirectionBehavior: .fixed).map(\.frame)
        }
        return PlayerLayout(bounds: bounds, folds: folds, occlusions: occlusions)
    }
}

struct PlayerLayout {
    let bounds: CGRect
    var folds: [CGRect] = []
    var occlusions: [CGRect] = []

    var fullFrame: CGRect {
        guard !folds.isEmpty else { return bounds }
        return clearAreas(in: bounds).max {
            $0.width * $0.height < $1.width * $1.height
        } ?? bounds
    }

    static func nearestCorner(from frame: CGRect, by offset: CGSize, in bounds: CGRect) -> UnitPoint {
        UnitPoint(x: frame.midX + offset.width < bounds.midX ? 0 : 1,
                  y: frame.midY + offset.height < bounds.midY ? 0 : 1)
    }

    func miniFrame(at corner: UnitPoint) -> CGRect {
        let target = CGPoint(x: bounds.minX + bounds.width * corner.x, y: bounds.minY + bounds.height * corner.y)
        return miniFrame(closestTo: target)
    }

    func draggedFrame(from frame: CGRect, by offset: CGSize?) -> CGRect {
        guard let offset else { return frame }
        return miniFrame(closestTo: CGPoint(x: frame.midX + offset.width, y: frame.midY + offset.height))
    }

    private func miniFrame(closestTo target: CGPoint) -> CGRect {
        // Keep both the navigation actions and the bottom tabs accessible.
        let safeBounds = bounds.insetBy(dx: min(12, bounds.width / 4), dy: min(58, bounds.height / 4))
        let preferredWidth = min(280, max(180, bounds.width * 0.55))
        let candidates = clearAreas(in: safeBounds).map { area in
            let width = min(preferredWidth, area.width, max(0, (area.height - 44) * 16 / 9))
            let height = min(area.height, width * 9 / 16 + 44)
            let x = min(max(area.minX, target.x - width / 2), area.maxX - width)
            let y = min(max(area.minY, target.y - height / 2), area.maxY - height)
            return CGRect(x: x, y: y, width: width, height: height)
        }
        // A cutout can leave a thin strip that is too small for the player controls.
        let minimumWidth = min(160, candidates.map(\.width).max() ?? 0)
        return candidates.filter { $0.width >= minimumWidth }.min {
            hypot($0.midX - target.x, $0.midY - target.y) < hypot($1.midX - target.x, $1.midY - target.y)
        } ?? .zero
    }

    private func clearAreas(in bounds: CGRect) -> [CGRect] {
        (folds + occlusions).reduce([bounds]) { areas, region in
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
