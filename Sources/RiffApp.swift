import SwiftUI

@main
struct RiffApp: App {
    @StateObject private var library = Library()
    @StateObject private var player = Player()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(player)
                .tint(.riff)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @State private var libraryPath = NavigationPath()
    @State private var searchPath = NavigationPath()

    var body: some View {
        TabView {
            NavigationStack(path: $libraryPath) { LibraryView() }
                .environment(\.openAlbum, OpenAlbumAction { libraryPath.append($0) })
                .legacyMiniPlayerInset()
                .tabItem { Label("Library", systemImage: "square.stack.fill") }

            NavigationStack(path: $searchPath) { SearchView() }
                .environment(\.openAlbum, OpenAlbumAction { searchPath.append($0) })
                .legacyMiniPlayerInset()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
        }
        .miniPlayerAccessory()
        .sheet(isPresented: $player.showNowPlaying) { NowPlayingView() }
        .sheet(item: $library.trackToAddToPlaylist) { AddToPlaylistSheet(track: $0) }
        .alert("Playback problem",
               isPresented: Binding(get: { player.errorMessage != nil && !player.showNowPlaying },
                                    set: { if !$0 { player.errorMessage = nil } })) {
            if player.hasNext {
                Button("Skip to Next") { player.next() }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(player.errorMessage ?? "")
        }
    }
}

extension View {
    /// iOS 26+: the mini player sits in the tab bar's glass accessory slot, like Apple Music.
    @ViewBuilder
    func miniPlayerAccessory() -> some View {
        if #available(iOS 26.0, *) {
            self
                .tabViewBottomAccessory { MiniPlayer(inAccessory: true) }
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }

    /// Older iOS: a floating mini player above the tab bar.
    @ViewBuilder
    func legacyMiniPlayerInset() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else {
            self.safeAreaInset(edge: .bottom) { LegacyMiniPlayer() }
        }
    }
}
