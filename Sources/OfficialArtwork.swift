import Foundation

/// What we look up official artwork by: the artist plus the album (or the song title
/// when the album isn't known).
struct ArtKey: Hashable {
    let artist: String
    let album: String?
    let title: String?

    /// Songs from the same album share one lookup.
    var cacheKey: String {
        if let album, !album.isEmpty {
            return CatalogText.normalize(primaryArtist) + "|" + CatalogText.normalize(album)
        }
        return CatalogText.normalize(primaryArtist) + "|song|" + CatalogText.normalize(title ?? "")
    }

    /// "Artist A, Artist B & C" -> "Artist A"
    var primaryArtist: String {
        artist.components(separatedBy: CharacterSet(charactersIn: ",&"))
            .first?.trimmingCharacters(in: .whitespaces) ?? artist
    }
}

extension Track {
    var artKey: ArtKey { ArtKey(artist: albumArtist ?? artist, album: album, title: title) }
}

extension Album {
    var artKey: ArtKey { ArtKey(artist: artist, album: title, title: nil) }
}

/// Official release details from Apple's public catalog (iTunes Search API).
struct OfficialInfo: Codable, Hashable {
    var artworkURL: URL
    var year: String?
    var genre: String?
    var explicit: Bool?
}

/// Looks up official album artwork, caches it on the phone, and keeps requests slow
/// enough to stay inside the catalog's rate limit.
actor OfficialCatalog {
    static let shared = OfficialCatalog()

    private var memory: [String: OfficialInfo?] = [:]          // nil value = looked up, no match
    private var inFlight: [String: Task<OfficialInfo?, Never>] = [:]
    private var nextSlot = Date.distantPast
    private let defaultsKey = "officialCatalogCache.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let saved = try? JSONDecoder().decode([String: OfficialInfo].self, from: data) {
            memory = saved.mapValues { Optional($0) }
        }
    }

    func info(for key: ArtKey) async -> OfficialInfo? {
        let k = key.cacheKey
        if let cached = memory[k] { return cached }
        if let running = inFlight[k] { return await running.value }
        let task = Task { await self.fetch(key) }
        inFlight[k] = task
        let result = await task.value
        inFlight[k] = nil
        memory[k] = .some(result)
        if result != nil { persist() }
        return result
    }

    // MARK: - Lookup

    private func fetch(_ key: ArtKey) async -> OfficialInfo? {
        let artist = key.primaryArtist
        if let album = key.album, !album.isEmpty,
           let hit = await search(term: "\(artist) \(CatalogText.searchable(album))", entity: "album",
                                  match: { CatalogText.same($0["collectionName"], album) && CatalogText.sameArtist($0["artistName"], artist) }) {
            return hit
        }
        if let title = key.title, !title.isEmpty,
           let hit = await search(term: "\(artist) \(CatalogText.searchable(title))", entity: "song",
                                  match: { CatalogText.same($0["trackName"], title) && CatalogText.sameArtist($0["artistName"], artist) }) {
            return hit
        }
        return nil
    }

    private func search(term: String, entity: String, match: ([String: Any]) -> Bool) async -> OfficialInfo? {
        await throttle()
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: "15"),
            URLQueryItem(name: "country", value: Locale.current.region?.identifier ?? "US"),
        ]
        guard let url = components?.url,
              let result = try? await URLSession.shared.data(from: url),
              (result.1 as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              let hit = results.first(where: match),
              let small = hit["artworkUrl100"] as? String else { return nil }

        // Apple serves any size from the same URL; 1200px is plenty for a phone.
        let big = small.replacingOccurrences(of: #"\d+x\d+bb"#, with: "1200x1200bb", options: .regularExpression)
        guard let artURL = URL(string: big) else { return nil }
        let explicitness = (hit["collectionExplicitness"] as? String) ?? (hit["trackExplicitness"] as? String)
        return OfficialInfo(artworkURL: artURL,
                            year: (hit["releaseDate"] as? String).map { String($0.prefix(4)) },
                            genre: hit["primaryGenreName"] as? String,
                            explicit: explicitness.map { $0 == "explicit" })
    }

    /// At most ~3 requests a second.
    private func throttle() async {
        let slot = max(Date(), nextSlot)
        nextSlot = slot.addingTimeInterval(0.35)
        let delay = slot.timeIntervalSinceNow
        if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
    }

    private func persist() {
        let found = memory.compactMapValues { $0 }
        if let data = try? JSONEncoder().encode(found) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}

/// Text matching that ignores case, accents, punctuation, "(Deluxe Edition)" and "- Single".
enum CatalogText {
    static func normalize(_ s: String) -> String {
        var t = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        t = t.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+-\s+(single|ep)$"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "&", with: "and")
        return String(t.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// Title without bracketed extras, for the search box.
    static func searchable(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
    }

    static func same(_ value: Any?, _ s: String) -> Bool {
        guard let v = value as? String else { return false }
        let a = normalize(v), b = normalize(s)
        return !a.isEmpty && !b.isEmpty && (a == b || (min(a.count, b.count) >= 4 && (a.hasPrefix(b) || b.hasPrefix(a))))
    }

    static func sameArtist(_ value: Any?, _ s: String) -> Bool {
        guard let v = value as? String else { return false }
        let a = normalize(v), b = normalize(s)
        return !a.isEmpty && !b.isEmpty && (a == b || a.contains(b) || b.contains(a))
    }
}
