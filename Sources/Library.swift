import SwiftUI

/// Your albums, playlists and liked songs, saved as JSON on the phone.
@MainActor
final class Library: ObservableObject {
    @Published var albums: [Album] = [] { didSet { save() } }
    @Published var playlists: [Playlist] = [] { didSet { save() } }
    @Published var liked: [Track] = [] { didSet { save() } }

    /// Set this to show the "Add to Playlist" sheet for a track.
    @Published var trackToAddToPlaylist: Track?

    private struct Snapshot: Codable {
        var albums: [Album]
        var playlists: [Playlist]
        var liked: [Track]
    }

    private let fileURL = URL.documentsDirectory.appending(path: "library.json")
    private var isLoading = false

    init() { load() }

    // MARK: Albums

    func isSaved(_ album: Album) -> Bool { albums.contains { $0.id == album.id } }

    func toggleSaved(_ album: Album) {
        if let i = albums.firstIndex(where: { $0.id == album.id }) {
            albums.remove(at: i)
        } else {
            albums.insert(album, at: 0)
        }
    }

    /// Updates a saved album with freshly fetched data.
    func refresh(_ album: Album) {
        guard !album.tracks.isEmpty, let i = albums.firstIndex(where: { $0.id == album.id }) else { return }
        albums[i] = album
    }

    // MARK: Liked songs

    func isLiked(_ track: Track) -> Bool { liked.contains { $0.videoId == track.videoId } }

    func toggleLike(_ track: Track) {
        if let i = liked.firstIndex(where: { $0.videoId == track.videoId }) {
            liked.remove(at: i)
        } else {
            liked.insert(track, at: 0)
        }
    }

    // MARK: Playlists

    func playlist(_ id: UUID) -> Playlist? { playlists.first { $0.id == id } }

    @discardableResult
    func createPlaylist(named name: String) -> Playlist {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let playlist = Playlist(name: trimmed.isEmpty ? "New Playlist" : trimmed)
        playlists.append(playlist)
        return playlist
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].name = trimmed
    }

    func add(_ track: Track, to id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].tracks.append(track)
    }

    func removeTracks(at offsets: IndexSet, from id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].tracks.remove(atOffsets: offsets)
    }

    func moveTracks(from source: IndexSet, to destination: Int, in id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].tracks.move(fromOffsets: source, toOffset: destination)
    }

    // MARK: Persistence

    private func load() {
        isLoading = true
        defer { isLoading = false }
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        albums = snapshot.albums
        playlists = snapshot.playlists
        liked = snapshot.liked
    }

    private func save() {
        guard !isLoading else { return }
        let snapshot = Snapshot(albums: albums, playlists: playlists, liked: liked)
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
