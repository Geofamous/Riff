import Foundation

struct LyricLine: Identifiable, Hashable {
    let id: Int
    let time: Double      // seconds into the song
    let text: String
}

enum LyricsState: Equatable {
    case idle
    case loading
    case synced([LyricLine])
    case plain(String)
    case unavailable
}

/// Fetches lyrics from LRCLIB (lrclib.net), a free, open database of time-synced lyrics.
enum LyricsService {
    private static let userAgent = "Riff/1.0 (https://github.com/Geofamous/Riff)"

    static func fetch(for track: Track, duration: Double) async -> LyricsState {
        let artist = track.artKey.primaryArtist
        let title = cleanTitle(track.title)

        if let exact = await get(artist: artist, title: title, album: track.album, duration: duration),
           let state = state(from: exact) {
            return state
        }
        if let best = await search(artist: artist, title: title, duration: duration),
           let state = state(from: best) {
            return state
        }
        return .unavailable
    }

    // MARK: - Requests

    private static func get(artist: String, title: String, album: String?, duration: Double) async -> [String: Any]? {
        var items = [URLQueryItem(name: "artist_name", value: artist),
                     URLQueryItem(name: "track_name", value: title)]
        if let album, !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        return await request("https://lrclib.net/api/get", items) as? [String: Any]
    }

    private static func search(artist: String, title: String, duration: Double) async -> [String: Any]? {
        guard let results = await request("https://lrclib.net/api/search",
                                          [URLQueryItem(name: "track_name", value: title),
                                           URLQueryItem(name: "artist_name", value: artist)]) as? [[String: Any]],
              !results.isEmpty else { return nil }

        func closeInLength(_ r: [String: Any]) -> Bool {
            guard duration > 0, let d = r["duration"] as? Double else { return true }
            return abs(d - duration) <= 4
        }
        func hasSynced(_ r: [String: Any]) -> Bool { !((r["syncedLyrics"] as? String) ?? "").isEmpty }

        return results.first { hasSynced($0) && closeInLength($0) }
            ?? results.first { hasSynced($0) }
            ?? results.first { !((($0["plainLyrics"] as? String) ?? "").isEmpty) }
    }

    private static func request(_ base: String, _ items: [URLQueryItem]) async -> Any? {
        var components = URLComponents(string: base)
        components?.queryItems = items
        guard let url = components?.url else { return nil }
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 12
        guard let result = try? await URLSession.shared.data(for: req),
              (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: result.0)
    }

    // MARK: - Parsing

    private static func state(from record: [String: Any]) -> LyricsState? {
        if let synced = record["syncedLyrics"] as? String {
            let lines = parse(synced)
            if !lines.isEmpty { return .synced(lines) }
        }
        if let plain = record["plainLyrics"] as? String, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .plain(plain)
        }
        if record["instrumental"] as? Bool == true { return .plain("This song is an instrumental.") }
        return nil
    }

    /// Parses LRC text: "[01:23.45] line" (a line can carry several timestamps).
    static func parse(_ lrc: String) -> [LyricLine] {
        guard let regex = try? NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2}(?:[\.:]\d{1,3})?)\]"#) else { return [] }
        var entries: [(Double, String)] = []
        for raw in lrc.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            for m in matches {
                let minutes = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                entries.append((minutes * 60 + seconds, text))
            }
        }
        return entries
            .sorted { $0.0 < $1.0 }
            .enumerated()
            .map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }

    /// "Song (feat. Someone) [Official Video]" -> "Song"
    private static func cleanTitle(_ title: String) -> String {
        var t = title.replacingOccurrences(of: #"\s*[\(\[](feat|ft|with|prod|official|lyric|audio|video|visuali)[^\)\]]*[\)\]]"#,
                                           with: "", options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: #"\s+-\s+.*remaster.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        return t.trimmingCharacters(in: .whitespaces)
    }
}
