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
            CollectionHeader(title: a.title,
                             subtitle: a.artist,
                             detail: [a.kind ?? "Album", a.genre ?? "", a.year ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
                             explicit: a.isExplicit,
                             tracks: a.tracks) {
                SquareArtwork(url: a.thumbnailURL, corner: 10)
                    .frame(width: 260)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 20, trailing: 0))

            if a.tracks.isEmpty && errorText == nil {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowSeparator(.hidden)
            }
            if let errorText {
                Text(errorText).foregroundStyle(.secondary)
            }

            ForEach(Array(a.tracks.enumerated()), id: \.offset) { i, track in
                TrackRow(track: track, number: track.trackNumber ?? i + 1) { player.play(a.tracks, startAt: i) }
            }

            if !a.tracks.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    if let year = a.year { Text("Released \(year)") }
                    Text(tracksSummary(a.tracks))
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .listRowSeparator(.hidden)
                .padding(.top, 8)
            }
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { library.toggleSaved(a) } label: {
                    Image(systemName: library.isSaved(a) ? "checkmark.circle.fill" : "plus.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.title3)
                }
                .disabled(a.tracks.isEmpty)
                .accessibilityLabel(library.isSaved(a) ? "Remove from Library" : "Add to Library")
            }
        }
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
