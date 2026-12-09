import SwiftUI

struct AlbumView: View {
    let album: Album
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @State private var fetched: Album?
    @State private var errorText: String?

    private var shown: Album {
        fetched ?? library.albums.first { $0.id == album.id } ?? album
    }

    var body: some View {
        let a = shown
        List {
            VStack(spacing: 12) {
                Artwork(url: a.thumbnailURL, size: 220, corner: 12)
                    .shadow(radius: 12)
                Text(a.title)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text(albumSubtitle(a))
                    .foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Button { player.play(a.tracks) } label: {
                        Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button { player.play(a.tracks.shuffled()) } label: {
                        Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button { library.toggleSaved(a) } label: {
                        Image(systemName: library.isSaved(a) ? "checkmark" : "plus")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(library.isSaved(a) ? "Remove from Library" : "Add to Library")
                }
                .disabled(a.tracks.isEmpty)
            }
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)

            if a.tracks.isEmpty && errorText == nil {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowSeparator(.hidden)
            }
            if let errorText {
                Text(errorText).foregroundStyle(.secondary)
            }

            ForEach(Array(a.tracks.enumerated()), id: \.offset) { i, track in
                Button { player.play(a.tracks, startAt: i) } label: {
                    TrackRow(track: track, number: i + 1)
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: album.id) { await load() }
    }

    private func load() async {
        do {
            let full = try await InnerTube.album(album.browseId)
            fetched = full
            library.refresh(full)
        } catch {
            if shown.tracks.isEmpty { errorText = error.localizedDescription }
        }
    }
}
