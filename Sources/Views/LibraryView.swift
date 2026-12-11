import SwiftUI

private let gridColumns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

struct LibraryView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LibraryLink(title: "Playlists", icon: "music.note.list") { PlaylistsView() }
                LibraryLink(title: "Albums", icon: "square.stack") { AlbumsView() }
                LibraryLink(title: "Songs", icon: "music.note") { SongsView() }
                LibraryLink(title: "Favorite Songs", icon: "star") { LikedSongsView() }

                Text("Recently Added")
                    .font(.title2.bold())
                    .padding(.top, 28)
                    .padding(.bottom, 12)

                let recent = library.recentlyAdded
                if recent.isEmpty {
                    Text("Songs and albums you add show up here. Tap \(Image(systemName: "ellipsis")) on a song and choose Add to Library, or tap \(Image(systemName: "plus.circle.fill")) on an album.")
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 20) {
                        ForEach(recent) { item in
                            switch item {
                            case .album(let album):
                                NavigationLink(value: album) { AlbumTile(album: album) }
                                    .buttonStyle(.plain)
                            case .song(let track):
                                Button { player.play([track]) } label: { SongTile(track: track) }
                                    .buttonStyle(.plain)
                                    .contextMenu { TrackMenuItems(track: track) }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .navigationTitle("Library")
        .navigationDestination(for: Album.self) { AlbumView(album: $0) }
        .navigationDestination(for: UUID.self) { PlaylistView(playlistID: $0) }
    }
}

struct LibraryLink<Destination: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(Color.riff)
                    .frame(width: 30)
                Text(title).font(.title3)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Divider().padding(.leading, 44) }
    }
}

struct PlaylistsView: View {
    @EnvironmentObject private var library: Library
    @State private var showingNew = false
    @State private var newName = ""

    var body: some View {
        List {
            Button {
                newName = ""
                showingNew = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.title2)
                        .foregroundStyle(Color.riff)
                        .frame(width: 56, height: 56)
                        .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                    Text("New Playlist…").foregroundStyle(Color.riff)
                }
            }
            ForEach(library.playlists) { playlist in
                NavigationLink(value: playlist.id) {
                    HStack(spacing: 12) {
                        MosaicArtwork(urls: playlist.tracks.map(\.thumbnailURL), size: 56, corner: 6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.name).lineLimit(1)
                            Text(playlist.tracks.count == 1 ? "1 song" : "\(playlist.tracks.count) songs")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onDelete { library.playlists.remove(atOffsets: $0) }
        }
        .listStyle(.plain)
        .navigationTitle("Playlists")
        .alert("New Playlist", isPresented: $showingNew) {
            TextField("Playlist Name", text: $newName)
            Button("Create") { library.createPlaylist(named: newName) }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct AlbumsView: View {
    @EnvironmentObject private var library: Library

    var body: some View {
        ScrollView {
            if library.albums.isEmpty {
                ContentUnavailableView("No Albums",
                                       systemImage: "square.stack",
                                       description: Text("Albums you add from Search appear here."))
                    .padding(.top, 60)
            } else {
                LazyVGrid(columns: gridColumns, spacing: 20) {
                    ForEach(library.albums) { album in
                        NavigationLink(value: album) { AlbumTile(album: album) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) { library.toggleSaved(album) } label: {
                                    Label("Remove from Library", systemImage: "trash")
                                }
                            }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Albums")
    }
}

struct SongsView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player

    var body: some View {
        let songs = library.allSongs
        List {
            if songs.isEmpty {
                ContentUnavailableView("No Songs",
                                       systemImage: "music.note",
                                       description: Text("Tap \(Image(systemName: "ellipsis")) on any song and choose Add to Library."))
                    .listRowSeparator(.hidden)
            } else {
                HStack(spacing: 14) {
                    PillButton(title: "Play", icon: "play.fill") { player.play(songs) }
                    PillButton(title: "Shuffle", icon: "shuffle") { player.play(songs.shuffled()) }
                }
                .listRowSeparator(.hidden)
            }
            ForEach(Array(songs.enumerated()), id: \.element.id) { i, track in
                TrackRow(track: track) { player.play(songs, startAt: i) }
                    .swipeActions {
                        if library.isSavedIndividually(track) {
                            Button(role: .destructive) { library.removeSong(track) } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
            }
            if !songs.isEmpty {
                Text(tracksSummary(songs))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Songs")
    }
}

struct LikedSongsView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var player: Player

    var body: some View {
        List {
            CollectionHeader(title: "Favorite Songs",
                             subtitle: "",
                             detail: library.liked.isEmpty ? nil : tracksSummary(library.liked),
                             tracks: library.liked) {
                ZStack {
                    LinearGradient(colors: [Color.riff, Color.riff.opacity(0.55)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "star.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(.white)
                }
                .frame(width: 220, height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 20, trailing: 0))

            if library.liked.isEmpty {
                Text("Tap \(Image(systemName: "ellipsis")) on any song and choose Favorite.")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(library.liked.enumerated()), id: \.offset) { i, track in
                TrackRow(track: track) { player.play(library.liked, startAt: i) }
            }
            .onDelete { library.liked.remove(atOffsets: $0) }
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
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
                CollectionHeader(title: playlist.name,
                                 subtitle: "",
                                 detail: playlist.tracks.isEmpty ? nil : tracksSummary(playlist.tracks),
                                 tracks: playlist.tracks) {
                    MosaicArtwork(urls: playlist.tracks.map(\.thumbnailURL), size: 260, corner: 10)
                }
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 20, trailing: 0))

                if playlist.tracks.isEmpty {
                    Text("Tap \(Image(systemName: "ellipsis")) on any song and choose Add to a Playlist.")
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(playlist.tracks.enumerated()), id: \.offset) { i, track in
                    TrackRow(track: track) { player.play(playlist.tracks, startAt: i) }
                }
                .onDelete { library.removeTracks(at: $0, from: playlistID) }
                .onMove { library.moveTracks(from: $0, to: $1, in: playlistID) }
            }
            .listStyle(.plain)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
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
