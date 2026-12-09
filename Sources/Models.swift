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
}

struct Album: Identifiable, Codable, Hashable {
    var id: String { browseId }
    let browseId: String
    var title: String
    var artist: String
    var year: String?
    var thumbnailURL: URL?
    var tracks: [Track] = []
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
