import SwiftUI

struct Artwork: View {
    let url: URL?
    var size: CGFloat = 48
    var corner: CGFloat = 6

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    Color.gray.opacity(0.25)
                    Image(systemName: "music.note").foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner))
    }
}

struct TrackRow: View {
    let track: Track
    var number: Int? = nil
    var showsMenu = true
    @EnvironmentObject private var player: Player

    var body: some View {
        let row = HStack(spacing: 12) {
            if let number {
                Text("\(number)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 28)
            } else {
                Artwork(url: track.thumbnailURL)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .lineLimit(1)
                    .foregroundStyle(player.current?.videoId == track.videoId ? Color.accentColor : Color.primary)
                Text(track.artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let duration = track.duration {
                Text(duration)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())

        if showsMenu {
            row.contextMenu { TrackMenuItems(track: track) }
        } else {
            row
        }
    }
}

struct TrackMenuItems: View {
    let track: Track
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library

    var body: some View {
        Button { player.playNext(track) } label: {
            Label("Play Next", systemImage: "text.insert")
        }
        Button { player.addToQueue(track) } label: {
            Label("Add to Queue", systemImage: "text.append")
        }
        Button { library.toggleLike(track) } label: {
            library.isLiked(track)
                ? Label("Remove from Liked", systemImage: "heart.slash")
                : Label("Like", systemImage: "heart")
        }
        Button { library.trackToAddToPlaylist = track } label: {
            Label("Add to Playlist…", systemImage: "music.note.list")
        }
    }
}

struct AlbumRow: View {
    let album: Album

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: album.thumbnailURL, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title).lineLimit(1)
                Text(albumSubtitle(album))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

func albumSubtitle(_ album: Album) -> String {
    [album.artist, album.year ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
}

struct AddToPlaylistSheet: View {
    let track: Track
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New playlist name", text: $newName)
                        Button("Create") {
                            let playlist = library.createPlaylist(named: newName)
                            library.add(track, to: playlist.id)
                            dismiss()
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if !library.playlists.isEmpty {
                    Section("Your Playlists") {
                        ForEach(library.playlists) { playlist in
                            Button {
                                library.add(track, to: playlist.id)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(playlist.name).foregroundStyle(.primary)
                                    Spacer()
                                    Text("\(playlist.tracks.count)").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
