import Foundation

enum InnerTubeError: LocalizedError {
    case http(Int)
    case unexpected

    var errorDescription: String? {
        switch self {
        case .http(let code): return "The music service returned an error (HTTP \(code))."
        case .unexpected: return "Unexpected response from the music service."
        }
    }
}

/// Minimal client for YouTube Music's internal "InnerTube" API (the API music.youtube.com itself uses).
/// YouTube reshuffles these responses often, so parsing looks for well-known renderer names
/// anywhere in the JSON instead of relying on long hard-coded paths.
enum InnerTube {
    private static let base = "https://music.youtube.com/youtubei/v1/"
    private static let clientVersion = "1.20251110.01.00"

    // Search filter params used by the YouTube Music web client.
    private static let songsFilter = "EgWKAQIIAWoKEAkQBRAKEAMQBA=="
    private static let albumsFilter = "EgWKAQIYAWoKEAkQBRAKEAMQBA=="

    // MARK: - Public API

    static func searchSongs(_ query: String) async throws -> [Track] {
        let json = try await post("search", ["query": query, "params": songsFilter])
        var seen = Set<String>()
        return findAll("musicResponsiveListItemRenderer", in: json)
            .compactMap { parseTrack($0) }
            .filter { seen.insert($0.videoId).inserted }
    }

    static func searchAlbums(_ query: String) async throws -> [Album] {
        let json = try await post("search", ["query": query, "params": albumsFilter])
        var seen = Set<String>()
        return findAll("musicResponsiveListItemRenderer", in: json)
            .compactMap { parseAlbumItem($0) }
            .filter { seen.insert($0.browseId).inserted }
    }

    /// If this ID is a music video (or a fan upload), returns the studio audio track YouTube Music
    /// links it to (its Song/Video switch), plus that track's length. Nil when there is no audio
    /// version or the ID already is one.
    static func audioVersion(of videoId: String) async -> (id: String, length: Double?)? {
        guard let json = try? await post("next", ["videoId": videoId, "isAudioOnly": true]),
              let panel = findAll("playlistPanelRenderer", in: json).first,
              let first = (panel["contents"] as? [Any])?.first else { return nil }
        // The first queue entry is the requested song; its counterpart (if any) is nested inside it.
        let versions = findAll("playlistPanelVideoRenderer", in: first)
        guard let audio = versions.first(where: { findValue("musicVideoType", in: $0) as? String == "MUSIC_VIDEO_TYPE_ATV" }),
              let id = audio["videoId"] as? String, id != videoId else { return nil }
        return (id, parseDuration(text(audio["lengthText"])))
    }

    /// The real length of a song in seconds, for songs whose list entry didn't include it.
    static func lengthSeconds(_ videoId: String) async -> Double? {
        guard let json = try? await post("player", ["videoId": videoId]),
              let text = dig(json, "videoDetails", "lengthSeconds") as? String,
              let seconds = Double(text), seconds > 0 else { return nil }
        return seconds
    }

    /// Autofill: what YouTube Music suggests for a partly typed search.
    static func suggestions(_ input: String) async throws -> [String] {
        let json = try await post("music/get_search_suggestions", ["input": input])
        var seen = Set<String>()
        return findAll("searchSuggestionRenderer", in: json)
            .compactMap { item -> String? in
                if let q = dig(item, "navigationEndpoint", "searchEndpoint", "query") as? String { return q }
                let t = text(item["suggestion"])
                return t.isEmpty ? nil : t
            }
            .filter { seen.insert($0.lowercased()).inserted }
    }

    static func album(_ browseId: String) async throws -> Album {
        let json = try await post("browse", ["browseId": browseId])
        let header = findAll("musicResponsiveHeaderRenderer", in: json).first
            ?? findAll("musicDetailHeaderRenderer", in: json).first
            ?? [:]

        let title = text(header["title"])
        let subtitleRuns = runs(header["subtitle"])
        var artist = text(header["straplineTextOne"])
        if artist.isEmpty {
            artist = subtitleRuns.filter(isArtist).compactMap { $0["text"] as? String }.joined(separator: ", ")
        }
        let year = subtitleRuns.compactMap { $0["text"] as? String }.first(where: isYear)
        let kind = subtitleRuns.compactMap { $0["text"] as? String }.first(where: isAlbumKind)
        let art = bestThumbnail(in: header)
        let albumTitle = title.isEmpty ? "Unknown album" : title

        let trackRoot = dig(json, "contents", "twoColumnBrowseResultsRenderer", "secondaryContents") ?? json
        var seen = Set<String>()
        var position = 0
        let tracks: [Track] = findAll("musicResponsiveListItemRenderer", in: trackRoot).compactMap { item in
            position += 1
            guard var track = parseTrack(item, fallbackArtist: artist, album: albumTitle, albumId: browseId, fallbackArt: art),
                  seen.insert(track.videoId).inserted else { return nil }
            // Every song on an album page carries the album's details.
            track.album = albumTitle
            track.albumId = browseId
            track.albumArtist = artist
            track.year = year
            track.thumbnailURL = art ?? track.thumbnailURL
            track.trackNumber = Int(text(item["index"]).trimmingCharacters(in: .whitespaces)) ?? position
            return track
        }

        var result = Album(browseId: browseId,
                           title: albumTitle,
                           artist: artist,
                           year: year,
                           thumbnailURL: art,
                           tracks: tracks,
                           kind: kind,
                           explicit: hasExplicitBadge(header) || tracks.contains { $0.isExplicit })

        // Swap in the official cover and release details when Apple's catalog has a clear match.
        if let info = await OfficialCatalog.shared.info(for: result.artKey) {
            result.thumbnailURL = info.artworkURL
            result.year = result.year ?? info.year
            result.genre = info.genre
            result.tracks = result.tracks.map { (track: Track) -> Track in
                var t = track
                t.thumbnailURL = info.artworkURL
                t.year = t.year ?? info.year
                t.genre = info.genre
                return t
            }
        }
        return result
    }

    // MARK: - Networking

    private static func post(_ endpoint: String, _ payload: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: base + endpoint + "?prettyPrint=false") else { throw InnerTubeError.unexpected }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                         forHTTPHeaderField: "User-Agent")
        request.setValue("67", forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")

        var body = payload
        body["context"] = ["client": ["clientName": "WEB_REMIX",
                                      "clientVersion": clientVersion,
                                      "hl": "en",
                                      "gl": "US"]]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw InnerTubeError.http(http.statusCode)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InnerTubeError.unexpected
        }
        return json
    }

    // MARK: - Item parsing

    private static func parseTrack(_ item: [String: Any],
                                   fallbackArtist: String? = nil,
                                   album: String? = nil,
                                   albumId: String? = nil,
                                   fallbackArt: URL? = nil) -> Track? {
        let videoId = (dig(item, "playlistItemData", "videoId") as? String)
            ?? (findValue("videoId", in: item["overlay"]) as? String)
            ?? (findValue("videoId", in: item["flexColumns"]) as? String)
        guard let videoId else { return nil }

        let title = text(flexColumn(item, 0))
        guard !title.isEmpty else { return nil }

        var artists: [String] = []
        var albumName = album
        var albumBrowseId = albumId
        var duration: String?
        var plain: [String] = []

        for run in infoRuns(item) {
            guard let raw = run["text"] as? String else { continue }
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t == "•" || t == "&" || t == "," { continue }
            switch pageType(run) {
            case "MUSIC_PAGE_TYPE_ARTIST", "MUSIC_PAGE_TYPE_USER_CHANNEL":
                artists.append(t)
            case "MUSIC_PAGE_TYPE_ALBUM":
                albumName = t
                albumBrowseId = browseId(run)
            default:
                if isDuration(t) { duration = t } else { plain.append(t) }
            }
        }

        if duration == nil {
            let fixed = text(dig(item, "fixedColumns", 0, "musicResponsiveListItemFixedColumnRenderer", "text"))
            if isDuration(fixed) { duration = fixed }
        }

        let ignored: Set<String> = ["Song", "Video", "Episode", "E"]
        var artist = artists.joined(separator: ", ")
        if artist.isEmpty, let fallbackArtist, !fallbackArtist.isEmpty { artist = fallbackArtist }
        if artist.isEmpty { artist = plain.first(where: { !ignored.contains($0) }) ?? "Unknown artist" }

        return Track(videoId: videoId,
                     title: title,
                     artist: artist,
                     album: albumName,
                     albumId: albumBrowseId,
                     thumbnailURL: bestThumbnail(in: item) ?? fallbackArt,
                     duration: duration,
                     year: plain.first(where: isYear),
                     explicit: hasExplicitBadge(item),
                     videoType: findValue("musicVideoType", in: item) as? String)
    }

    private static func parseAlbumItem(_ item: [String: Any]) -> Album? {
        let id = (dig(item, "navigationEndpoint", "browseEndpoint", "browseId") as? String)
            ?? findStrings("browseId", in: item).first(where: { $0.hasPrefix("MPREb") })
        guard let id, id.hasPrefix("MPREb") else { return nil }

        let title = text(flexColumn(item, 0))
        let info = infoRuns(item)
        let artist = info.filter(isArtist).compactMap { $0["text"] as? String }.joined(separator: ", ")
        let year = info.compactMap { $0["text"] as? String }.first(where: isYear)

        let kind = info.compactMap { $0["text"] as? String }.first(where: isAlbumKind)

        return Album(browseId: id,
                     title: title.isEmpty ? "Unknown album" : title,
                     artist: artist,
                     year: year,
                     thumbnailURL: bestThumbnail(in: item),
                     kind: kind,
                     explicit: hasExplicitBadge(item))
    }

    private static func hasExplicitBadge(_ obj: Any?) -> Bool {
        findStrings("iconType", in: obj).contains("MUSIC_EXPLICIT_BADGE")
    }

    private static func isAlbumKind(_ s: String) -> Bool {
        ["Album", "EP", "Single", "Compilation", "Live album", "Mixtape", "Soundtrack"].contains(s)
    }

    // MARK: - JSON helpers

    static func dig(_ obj: Any?, _ path: Any...) -> Any? {
        var current = obj
        for step in path {
            if let key = step as? String {
                current = (current as? [String: Any])?[key]
            } else if let i = step as? Int {
                guard let array = current as? [Any] else { return nil }
                let idx = i < 0 ? array.count + i : i
                current = array.indices.contains(idx) ? array[idx] : nil
            }
        }
        return current
    }

    /// Every dictionary stored under `key`, in document order.
    private static func findAll(_ key: String, in obj: Any?) -> [[String: Any]] {
        var out: [[String: Any]] = []
        func walk(_ o: Any) {
            if let dict = o as? [String: Any] {
                for k in dict.keys.sorted() {
                    guard let v = dict[k] else { continue }
                    if k == key, let hit = v as? [String: Any] { out.append(hit) } else { walk(v) }
                }
            } else if let array = o as? [Any] {
                for v in array { walk(v) }
            }
        }
        if let obj { walk(obj) }
        return out
    }

    private static func findValue(_ key: String, in obj: Any?) -> Any? {
        guard let obj else { return nil }
        if let dict = obj as? [String: Any] {
            if let v = dict[key] { return v }
            for k in dict.keys.sorted() {
                if let found = findValue(key, in: dict[k]) { return found }
            }
        } else if let array = obj as? [Any] {
            for v in array {
                if let found = findValue(key, in: v) { return found }
            }
        }
        return nil
    }

    private static func findStrings(_ key: String, in obj: Any?) -> [String] {
        var out: [String] = []
        func walk(_ o: Any) {
            if let dict = o as? [String: Any] {
                for (k, v) in dict {
                    if k == key, let s = v as? String { out.append(s) } else { walk(v) }
                }
            } else if let array = o as? [Any] {
                for v in array { walk(v) }
            }
        }
        if let obj { walk(obj) }
        return out
    }

    private static func runs(_ obj: Any?) -> [[String: Any]] {
        (dig(obj, "runs") as? [[String: Any]]) ?? []
    }

    private static func text(_ obj: Any?) -> String {
        runs(obj).compactMap { $0["text"] as? String }.joined()
    }

    private static func flexColumn(_ item: [String: Any], _ i: Int) -> Any? {
        dig(item, "flexColumns", i, "musicResponsiveListItemFlexColumnRenderer", "text")
    }

    /// Runs from every flex column after the title (artist, album, duration, year...).
    private static func infoRuns(_ item: [String: Any]) -> [[String: Any]] {
        let count = (item["flexColumns"] as? [Any])?.count ?? 0
        return stride(from: 1, to: count, by: 1).flatMap { runs(flexColumn(item, $0)) }
    }

    private static func pageType(_ run: [String: Any]) -> String? {
        dig(run, "navigationEndpoint", "browseEndpoint", "browseEndpointContextSupportedConfigs",
            "browseEndpointContextMusicConfig", "pageType") as? String
    }

    private static func browseId(_ run: [String: Any]) -> String? {
        dig(run, "navigationEndpoint", "browseEndpoint", "browseId") as? String
    }

    private static func isArtist(_ run: [String: Any]) -> Bool {
        let type = pageType(run)
        return type == "MUSIC_PAGE_TYPE_ARTIST" || type == "MUSIC_PAGE_TYPE_USER_CHANNEL"
    }

    private static func isDuration(_ s: String) -> Bool {
        s.range(of: #"^\d{1,2}(:\d{2}){1,2}$"#, options: .regularExpression) != nil
    }

    private static func isYear(_ s: String) -> Bool {
        s.range(of: #"^(19|20)\d{2}$"#, options: .regularExpression) != nil
    }

    private static func bestThumbnail(in obj: Any?) -> URL? {
        guard let thumbs = findValue("thumbnails", in: obj) as? [[String: Any]], !thumbs.isEmpty else { return nil }
        let best = thumbs.max { ($0["width"] as? Int ?? 0) < ($1["width"] as? Int ?? 0) }
        guard var url = best?["url"] as? String else { return nil }
        if url.hasPrefix("//") { url = "https:" + url }
        // Ask Google's image CDN for a larger square image.
        url = url.replacingOccurrences(of: #"=w\d+-h\d+"#, with: "=w544-h544", options: .regularExpression)
        return URL(string: url)
    }
}
