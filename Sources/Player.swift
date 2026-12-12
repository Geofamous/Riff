import AVFoundation
import MediaPlayer
import UIKit
import YouTubeKit

enum PlayerError: LocalizedError {
    case noStream
    var errorDescription: String? { "No playable audio stream was found for this track." }
}

/// Streams audio straight from YouTube into AVPlayer. Nothing is saved to the phone.
@MainActor
final class Player: ObservableObject {
    @Published private(set) var queue: [Track] = []
    @Published private(set) var index = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var errorMessage: String?
    @Published var showNowPlaying = false
    /// Best artwork for the current song (official cover once it has been found).
    @Published private(set) var artworkURL: URL?
    /// Lyrics for the current song.
    @Published private(set) var lyrics: LyricsState = .idle

    var current: Track? { queue.indices.contains(index) ? queue[index] : nil }
    var hasNext: Bool { index + 1 < queue.count }

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var observers: [NSObjectProtocol] = []
    private var statusObservation: NSKeyValueObservation?
    private var loadTask: Task<Void, Never>?
    private var urlCache: [String: (url: URL, expires: Date)] = [:]
    /// Song ID -> ID of its studio audio track (same ID when it already is one).
    private var audioIds: [String: (id: String, length: Double?)] = [:]
    private var currentPlayId: String?
    private var retried: Set<String> = []
    private var artwork: MPMediaItemArtwork?
    private var lyricsCache: [String: LyricsState] = [:]
    private var lyricsTask: Task<Void, Never>?

    // Song length and clock.
    // YouTube's audio files often make the iPhone report double the real length, so the
    // length from YouTube Music always wins. If the iPhone's clock also runs at double
    // speed, `timeScale` corrects it (checked against real time a few seconds in).
    private var knownDuration: Double?
    private var timeScale: Double = 1
    private var clockCheck: (wall: Date, media: Double)?
    private var clockChecked = false
    private var endHandled = false

    init() {
        configureAudioSession()
        configureRemoteCommands()

        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                                                      queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time) }
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let item = note.object as? AVPlayerItem
            MainActor.assumeIsolated {
                guard let self, item === self.player.currentItem else { return }
                self.trackEnded()
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                guard let self, let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
                if type == .began {
                    self.isPlaying = false
                    self.updateNowPlaying()
                } else if let optionsRaw,
                          AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume) {
                    self.resume()
                }
            }
        })
    }

    // MARK: - Queue control

    func play(_ tracks: [Track], startAt start: Int = 0) {
        guard tracks.indices.contains(start) else { return }
        queue = tracks
        index = start
        loadCurrent()
    }

    func playNext(_ track: Track) {
        if current == nil { play([track]) } else { queue.insert(track, at: index + 1) }
    }

    func addToQueue(_ track: Track) {
        if current == nil { play([track]) } else { queue.append(track) }
    }

    func jump(to i: Int) {
        guard queue.indices.contains(i) else { return }
        index = i
        loadCurrent()
    }

    func togglePlayPause() { isPlaying ? pause() : resume() }

    func resume() {
        guard current != nil, !isLoading else { return }
        if player.currentItem == nil { loadCurrent(); return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func next() {
        guard hasNext else { return }
        index += 1
        loadCurrent()
    }

    func previous() {
        if currentTime > 3 || index == 0 {
            seek(to: 0)
        } else {
            index -= 1
            loadCurrent()
        }
    }

    func seek(to seconds: Double) {
        currentTime = seconds
        clockCheck = nil
        endHandled = false
        player.seek(to: CMTime(seconds: seconds / timeScale, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
    }

    // MARK: - Loading

    private func loadCurrent() {
        guard let track = current else { return }
        loadTask?.cancel()
        statusObservation = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        isLoading = true
        isPlaying = false
        currentTime = 0
        knownDuration = parseDuration(track.duration)
        duration = knownDuration ?? 0
        timeScale = 1
        clockCheck = nil
        clockChecked = false
        endHandled = false
        if knownDuration == nil { loadLength(for: track) }
        artwork = nil
        artworkURL = track.thumbnailURL
        updateNowPlaying()
        loadArtwork(for: track)
        loadLyrics(for: track)

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let playId = await self.audioTrackId(for: track)
                guard !Task.isCancelled, self.current?.videoId == track.videoId else { return }
                self.currentPlayId = playId
                let url = try await self.streamURL(for: playId)
                guard !Task.isCancelled, self.current?.videoId == track.videoId else { return }
                self.start(url: url, for: track)
            } catch {
                guard !Task.isCancelled, self.current?.videoId == track.videoId else { return }
                self.fail(track, error)
            }
        }
    }

    private func start(url: URL, for track: Track) {
        let item = AVPlayerItem(url: url)
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.streamFailed(track) }
        }
        player.replaceCurrentItem(with: item)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        isLoading = false
        updateNowPlaying()
        prefetchNext()
    }

    /// Stream URLs expire after a few hours. If one fails, fetch a fresh URL once before giving up.
    private func streamFailed(_ track: Track) {
        guard current?.videoId == track.videoId else { return }
        urlCache[currentPlayId ?? track.videoId] = nil
        if retried.insert(track.videoId).inserted {
            loadCurrent()
        } else {
            fail(track, PlayerError.noStream)
        }
    }

    private func fail(_ track: Track, _ error: Error) {
        isLoading = false
        isPlaying = false
        errorMessage = "Couldn't play “\(track.title)”. \(error.localizedDescription)"
        updateNowPlaying()
    }

    private func trackEnded() {
        guard !endHandled else { return }
        endHandled = true
        if hasNext {
            next()
        } else {
            isPlaying = false
            seek(to: 0)
            player.pause()
        }
    }

    /// Picks the highest-bitrate audio-only stream that iOS can play natively (AAC/M4A).
    private func streamURL(for videoId: String) async throws -> URL {
        if let cached = urlCache[videoId], cached.expires > Date() { return cached.url }
        let streams = try await YouTube(videoID: videoId).streams
        let playable = streams.filter { $0.isNativelyPlayable }
        guard let best = playable.filterAudioOnly().highestAudioBitrateStream()
                ?? playable.filter({ $0.includesAudioTrack }).highestAudioBitrateStream()
        else { throw PlayerError.noStream }
        try await best.waitUntilAvailable()
        urlCache[videoId] = (best.url, Date().addingTimeInterval(4 * 60 * 60))
        return best.url
    }

    private func prefetchNext() {
        guard hasNext else { return }
        let next = queue[index + 1]
        Task { [weak self] in
            guard let self else { return }
            let id = await self.audioTrackId(for: next, adjustLength: false)
            _ = try? await self.streamURL(for: id)
        }
    }

    /// Plays the studio audio track instead of a music video's soundtrack whenever YouTube Music
    /// has one, and takes that track's real length.
    private func audioTrackId(for track: Track, adjustLength: Bool = true) async -> String {
        if track.isAudioTrack { return track.videoId }
        let audio: (id: String, length: Double?)
        if let known = audioIds[track.videoId] {
            audio = known
        } else {
            audio = await InnerTube.audioVersion(of: track.videoId) ?? (id: track.videoId, length: nil)
            audioIds[track.videoId] = audio
        }
        if adjustLength, let length = audio.length, current?.videoId == track.videoId {
            knownDuration = length
            duration = length
            updateNowPlaying()
        }
        return audio.id
    }

    private func tick(_ time: CMTime) {
        guard !isLoading else { return }
        let media = time.seconds.isFinite ? time.seconds : 0
        checkClock(media)
        currentTime = media * timeScale

        if knownDuration == nil, let d = player.currentItem?.duration.seconds, d.isFinite, d > 0 {
            let real = d * timeScale
            if abs(real - duration) > 0.5 {
                duration = real
                updateNowPlaying()
            }
        }

        // The file may claim to be longer than the song really is, so finish on the real length.
        if let known = knownDuration, isPlaying, currentTime >= known - 0.3 {
            trackEnded()
        }
    }

    /// Compares the player's clock with real time once per song.
    private func checkClock(_ media: Double) {
        guard !clockChecked, isPlaying, player.timeControlStatus == .playing else {
            if player.timeControlStatus != .playing { clockCheck = nil }
            return
        }
        guard let start = clockCheck else {
            clockCheck = (Date(), media)
            return
        }
        let wall = Date().timeIntervalSince(start.wall)
        guard wall >= 4 else { return }
        let rate = (media - start.media) / wall
        if rate > 1.7 && rate < 2.3 { timeScale = 0.5 }
        clockChecked = true
    }

    private func loadLength(for track: Track) {
        Task { [weak self] in
            guard let seconds = await InnerTube.lengthSeconds(track.videoId),
                  let self, self.current?.videoId == track.videoId,
                  self.knownDuration == nil else { return }   // the audio track's length may already be in
            self.knownDuration = seconds
            self.duration = seconds
            self.updateNowPlaying()
        }
    }

    // MARK: - Lock screen & Control Center

    private func configureAudioSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let track = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let album = track.album { info[MPMediaItemPropertyAlbumTitle] = album }
        if let albumArtist = track.albumArtist { info[MPMediaItemPropertyAlbumArtist] = albumArtist }
        if let number = track.trackNumber { info[MPMediaItemPropertyAlbumTrackNumber] = number }
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadLyrics(for track: Track) {
        lyricsTask?.cancel()
        if let cached = lyricsCache[track.videoId] {
            lyrics = cached
            return
        }
        lyrics = .loading
        let duration = parseDuration(track.duration) ?? 0
        lyricsTask = Task { [weak self] in
            let result = await LyricsService.fetch(for: track, duration: duration)
            guard let self, !Task.isCancelled, self.current?.videoId == track.videoId else { return }
            self.lyricsCache[track.videoId] = result
            self.lyrics = result
        }
    }

    private func loadArtwork(for track: Track) {
        Task { [weak self] in
            let official = await OfficialCatalog.shared.info(for: track.artKey)?.artworkURL
            guard let self, self.current?.videoId == track.videoId else { return }
            if let official { self.artworkURL = official }
            guard let url = official ?? track.thumbnailURL,
                  let result = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: result.0) else { return }
            guard self.current?.videoId == track.videoId else { return }
            self.artwork = Player.makeArtwork(image)
            self.updateNowPlaying()
        }
    }

    /// Built outside the main actor because iOS may call the image handler on a background thread.
    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
