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
                .preferredColorScheme(.dark)
                .tint(.pink)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library

    var body: some View {
        TabView {
            NavigationStack { SearchView() }
                .safeAreaInset(edge: .bottom) { MiniPlayer() }
                .tabItem { Label("Search", systemImage: "magnifyingglass") }

            NavigationStack { LibraryView() }
                .safeAreaInset(edge: .bottom) { MiniPlayer() }
                .tabItem { Label("Library", systemImage: "square.stack.fill") }
        }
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
