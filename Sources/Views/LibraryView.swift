import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var library: Library
    @State private var showingNewPlaylist = false
    @State private var newName = ""

    var body: some View {
        List {
            Section {
                NavigationLink {
                    LikedSongsView()
                } label: {
                    HStack {
                        Label("Liked Songs", systemImage: "heart.fill")
                        Spacer()
                        Text("\(library.liked.count)").foregroundStyle(.secondary)
                    }
                }
            }

            Section("Playlists") {
                ForEach(library.playlists) { playlist in
                    NavigationLink(value: playlist.id) {
                        HStack(spacing: 12) {
                            Artwork(url: playlist.tracks.first?.thumbnailURL, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name).lineLimit(1)
                                Text("\(playlist.tracks.count) songs")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { library.playlists.remove(atOffsets: $0) }

                Button {
                    newName = ""
                    showingNewPlaylist = true
                } label: {
                    Label("New Playlist", systemImage: "plus")
                }
            }

            Section("Albums") {
                if library.albums.isEmpty {
                    Text("Albums you save show up here. Tap + on any album.")
                        .foregroundStyle(.secondary)
                }
                ForEach(library.albums) { album in
                    NavigationLink(value: album) { AlbumRow(album: album) }
                }
                .onDelete { library.albums.remove(atOffsets: $0) }
            }
        }
        .navigationTitle("Library")
        .navigationDestination(for: Album.self) { AlbumView(album: $0) }
        .navigationDestination(for: UUID.self) { PlaylistView(playlistID: $0) }
        .alert("New Playlist", isPresented: $showingNewPlaylist) {
            TextField("Name", text: $newName)
            Button("Create") { library.createPlaylist(named: newName) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct LikedSongsView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player

    var body: some View {
        List {
            if library.liked.isEmpty {
                Text("Long-press any song and choose Like.").foregroundStyle(.secondary)
            } else {
                PlayShuffleButtons(tracks: library.liked)
            }
            ForEach(Array(library.liked.enumerated()), id: \.offset) { i, track in
                Button { player.play(library.liked, startAt: i) } label: { TrackRow(track: track) }
                    .buttonStyle(.plain)
            }
            .onDelete { library.liked.remove(atOffsets: $0) }
        }
        .listStyle(.plain)
        .navigationTitle("Liked Songs")
    }
}

struct PlaylistView: View {
    let playlistID: UUID
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player
    @State private var renaming = false
    @State private var newName = ""

    var body: some View {
        if let playlist = library.playlist(playlistID) {
            List {
                if playlist.tracks.isEmpty {
                    Text("Long-press any song and choose Add to Playlist.")
                        .foregroundStyle(.secondary)
                } else {
                    PlayShuffleButtons(tracks: playlist.tracks)
                }
                ForEach(Array(playlist.tracks.enumerated()), id: \.offset) { i, track in
                    Button { player.play(playlist.tracks, startAt: i) } label: { TrackRow(track: track) }
                        .buttonStyle(.plain)
                }
                .onDelete { library.removeTracks(at: $0, from: playlistID) }
                .onMove { library.moveTracks(from: $0, to: $1, in: playlistID) }
            }
            .listStyle(.plain)
            .navigationTitle(playlist.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            newName = playlist.name
                            renaming = true
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
            .alert("Rename Playlist", isPresented: $renaming) {
                TextField("Name", text: $newName)
                Button("Save") { library.rename(playlistID, to: newName) }
                Button("Cancel", role: .cancel) {}
            }
        } else {
            ContentUnavailableView("Playlist not found", systemImage: "music.note.list")
        }
    }
}

struct PlayShuffleButtons: View {
    let tracks: [Track]
    @EnvironmentObject private var player: Player

    var body: some View {
        HStack(spacing: 12) {
            Button { player.play(tracks) } label: {
                Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            Button { player.play(tracks.shuffled()) } label: {
                Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .listRowSeparator(.hidden)
    }
}
