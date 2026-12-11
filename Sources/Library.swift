import SwiftUI

/// Your albums, playlists and liked songs, saved as JSON on the phone.
@MainActor
final class Library: ObservableObject {
    @Published var albums: [Album] = [] { didSet { save() } }
    @Published var playlists: [Playlist] = [] { didSet { save() } }
    @Published var liked: [Track] = [] { didSet { save() } }
    /// Songs added to the library one at a time (not as part of a saved album).
    @Published var songs: [Track] = [] { didSet { save() } }

    /// Set this to show the "Add to Playlist" sheet for a track.
    @Published var trackToAddToPlaylist: Track?

    private struct Snapshot: Codable {
        var albums: [Album]
        var playlists: [Playlist]
        var liked: [Track]
        var songs: [Track]?
    }

    private let fileURL = URL.documentsDirectory.appending(path: "library.json")
    private var isLoading = false

    init() {
        load()
        Task { await upgradeArtwork() }
    }

    // MARK: Albums

    func isSaved(_ album: Album) -> Bool { albums.contains { $0.id == album.id } }

    func toggleSaved(_ album: Album) {
        if let i = albums.firstIndex(where: { $0.id == album.id }) {
            albums.remove(at: i)
        } else {
            var saved = album
            saved.addedAt = Date()
            albums.insert(saved, at: 0)
        }
    }

    /// Updates a saved album with freshly fetched data, keeping when it was added.
    func refresh(_ album: Album) {
        guard !album.tracks.isEmpty, let i = albums.firstIndex(where: { $0.id == album.id }) else { return }
        var updated = album
        updated.addedAt = albums[i].addedAt
        albums[i] = updated
    }

    // MARK: Songs

    /// True if the song was added on its own or is on a saved album.
    func isInLibrary(_ track: Track) -> Bool {
        songs.contains { $0.videoId == track.videoId }
            || albums.contains { $0.tracks.contains { $0.videoId == track.videoId } }
    }

    /// True if the song was added on its own (so it can be removed on its own).
    func isSavedIndividually(_ track: Track) -> Bool {
        songs.contains { $0.videoId == track.videoId }
    }

    /// Every song in the library: single songs plus songs on saved albums, A–Z.
    var allSongs: [Track] {
        var seen = Set<String>()
        let combined = songs + albums.flatMap { album in
            album.tracks.map { (track: Track) -> Track in
                var t = track
                t.addedAt = t.addedAt ?? album.addedAt
                return t
            }
        }
        return combined
            .filter { seen.insert($0.videoId).inserted }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func addSong(_ track: Track) {
        guard !isSavedIndividually(track) else { return }
        var saved = track
        saved.addedAt = Date()
        // If the song is on an album we already have, borrow that album's details.
        if let onAlbum = albums.lazy.flatMap(\.tracks).first(where: { $0.videoId == track.videoId }) {
            saved = saved.enriched(from: onAlbum)
        }
        songs.insert(saved, at: 0)
        enrich(saved)
        applyOfficialArt(saved)
    }

    func removeSong(_ track: Track) {
        songs.removeAll { $0.videoId == track.videoId }
    }

    /// Search results often lack the year, track number and album art, so look the song up
    /// on its album page and copy those details over.
    private func enrich(_ track: Track) {
        guard let albumId = track.albumId,
              track.year == nil || track.trackNumber == nil || track.albumArtist == nil else { return }
        Task {
            guard let album = try? await InnerTube.album(albumId),
                  let match = album.tracks.first(where: { $0.videoId == track.videoId }) else { return }
            if let i = songs.firstIndex(where: { $0.videoId == track.videoId }) {
                songs[i] = songs[i].enriched(from: match)
            }
            if let i = liked.firstIndex(where: { $0.videoId == track.videoId }) {
                liked[i] = liked[i].enriched(from: match)
            }
        }
    }

    // MARK: Official artwork

    /// Replaces a song's artwork everywhere it's saved with the official cover.
    private func applyOfficialArt(_ track: Track) {
        Task {
            guard let info = await OfficialCatalog.shared.info(for: track.artKey) else { return }
            setOfficial(info, forVideoId: track.videoId)
        }
    }

    private func setOfficial(_ info: OfficialInfo, forVideoId id: String) {
        func fix(_ t: Track) -> Track {
            guard t.videoId == id, t.thumbnailURL != info.artworkURL else { return t }
            var u = t
            u.thumbnailURL = info.artworkURL
            if u.year == nil { u.year = info.year }
            if u.genre == nil { u.genre = info.genre }
            return u
        }
        if songs.contains(where: { $0.videoId == id }) { songs = songs.map(fix) }
        if liked.contains(where: { $0.videoId == id }) { liked = liked.map(fix) }
        if playlists.contains(where: { $0.tracks.contains { $0.videoId == id } }) {
            playlists = playlists.map { (p: Playlist) -> Playlist in
                var q = p
                q.tracks = q.tracks.map(fix)
                return q
            }
        }
    }

    /// One pass over everything saved before official artwork existed.
    private func upgradeArtwork() async {
        for album in albums {
            guard let info = await OfficialCatalog.shared.info(for: album.artKey),
                  let i = albums.firstIndex(where: { $0.id == album.id }),
                  albums[i].thumbnailURL != info.artworkURL else { continue }
            var a = albums[i]
            a.thumbnailURL = info.artworkURL
            a.year = a.year ?? info.year
            a.genre = a.genre ?? info.genre
            a.tracks = a.tracks.map { (track: Track) -> Track in
                var t = track
                t.thumbnailURL = info.artworkURL
                return t
            }
            albums[i] = a
        }
        var seen = Set<String>()
        let loose = (songs + liked + playlists.flatMap(\.tracks)).filter { seen.insert($0.videoId).inserted }
        for track in loose {
            if let info = await OfficialCatalog.shared.info(for: track.artKey) {
                setOfficial(info, forVideoId: track.videoId)
            }
        }
    }

    // MARK: Recently added

    enum RecentItem: Identifiable {
        case album(Album)
        case song(Track)
        var id: String {
            switch self {
            case .album(let a): return "album-" + a.id
            case .song(let t): return "song-" + t.id
            }
        }
        var addedAt: Date {
            switch self {
            case .album(let a): return a.addedAt ?? .distantPast
            case .song(let t): return t.addedAt ?? .distantPast
            }
        }
    }

    var recentlyAdded: [RecentItem] {
        let items = albums.map(RecentItem.album) + songs.map(RecentItem.song)
        return Array(items.enumerated()
            .sorted { $0.element.addedAt != $1.element.addedAt ? $0.element.addedAt > $1.element.addedAt : $0.offset < $1.offset }
            .map(\.element)
            .prefix(24))
    }

    // MARK: Liked songs

    func isLiked(_ track: Track) -> Bool { liked.contains { $0.videoId == track.videoId } }

    func toggleLike(_ track: Track) {
        if let i = liked.firstIndex(where: { $0.videoId == track.videoId }) {
            liked.remove(at: i)
        } else {
            var t = track
            t.addedAt = Date()
            liked.insert(t, at: 0)
            // Favoriting a song also adds it to your library.
            if !isInLibrary(track) { addSong(track) } else { enrich(t); applyOfficialArt(t) }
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
        applyOfficialArt(track)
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
        songs = snapshot.songs ?? []
    }

    private func save() {
        guard !isLoading else { return }
        let snapshot = Snapshot(albums: albums, playlists: playlists, liked: liked, songs: songs)
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
