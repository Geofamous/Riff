import Foundation

struct Track: Identifiable, Codable, Hashable {
    var id: String { videoId }
    let videoId: String
    var title: String
    var artist: String
    var album: String?
    var albumId: String?
    var thumbnailURL: URL?
    var duration: String?
    // Extra metadata (all optional so older saved libraries still load)
    var albumArtist: String?
    var year: String?
    var trackNumber: Int?
    var explicit: Bool?
    var addedAt: Date?
    var genre: String?
    /// YouTube Music's kind of upload: "MUSIC_VIDEO_TYPE_ATV" is the studio audio track,
    /// "MUSIC_VIDEO_TYPE_OMV" an official music video, "MUSIC_VIDEO_TYPE_UGC" a user upload.
    var videoType: String?

    var isExplicit: Bool { explicit ?? false }
    var isAudioTrack: Bool { videoType == "MUSIC_VIDEO_TYPE_ATV" }

    /// Fills in anything this track is missing from a richer copy of the same song
    /// (for example the version on its album page).
    func enriched(from other: Track) -> Track {
        var t = self
        if t.album == nil { t.album = other.album }
        if t.albumId == nil { t.albumId = other.albumId }
        if let art = other.thumbnailURL { t.thumbnailURL = art }   // album art beats video stills
        if t.duration == nil { t.duration = other.duration }
        if t.albumArtist == nil { t.albumArtist = other.albumArtist }
        if t.year == nil { t.year = other.year }
        if t.trackNumber == nil { t.trackNumber = other.trackNumber }
        if t.genre == nil { t.genre = other.genre }
        if t.explicit == nil || other.explicit == true { t.explicit = other.explicit ?? t.explicit }
        return t
    }
}

struct Album: Identifiable, Codable, Hashable {
    var id: String { browseId }
    let browseId: String
    var title: String
    var artist: String
    var year: String?
    var thumbnailURL: URL?
    var tracks: [Track] = []
    var kind: String?          // "Album", "EP", "Single"…
    var explicit: Bool?
    var addedAt: Date?
    var genre: String?

    var isExplicit: Bool { explicit ?? tracks.contains { $0.isExplicit } }
}

struct Playlist: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var tracks: [Track] = []
    var createdAt = Date()
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0:00" }
    let s = Int(seconds.rounded())
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}

/// "12 songs, 47 minutes"
func tracksSummary(_ tracks: [Track]) -> String {
    let total = tracks.compactMap { parseDuration($0.duration) }.reduce(0, +)
    let songs = tracks.count == 1 ? "1 song" : "\(tracks.count) songs"
    let minutes = Int((total / 60).rounded())
    return total > 0 ? "\(songs), \(minutes) minute\(minutes == 1 ? "" : "s")" : songs
}

/// "3:45" -> 225
func parseDuration(_ text: String?) -> Double? {
    guard let text else { return nil }
    let parts = text.split(separator: ":").compactMap { Double($0) }
    guard !parts.isEmpty else { return nil }
    return parts.reduce(0) { $0 * 60 + $1 }
}
