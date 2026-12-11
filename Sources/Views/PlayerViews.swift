import SwiftUI

// MARK: - Mini player

struct MiniPlayer: View {
    var inAccessory = false
    @EnvironmentObject private var player: Player

    var body: some View {
        let track = player.current
        HStack(spacing: 12) {
            Artwork(url: player.artworkURL ?? track?.thumbnailURL, size: inAccessory ? 32 : 44, corner: inAccessory ? 6 : 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(track?.title ?? "Not Playing")
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                if let track, !inAccessory {
                    Text(track.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if player.isLoading {
                ProgressView().frame(width: 32, height: 32)
            } else {
                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32, height: 32)
                }
                .disabled(track == nil)
            }
            Button { player.next() } label: {
                Image(systemName: "forward.fill")
                    .font(.title3)
                    .frame(width: 32, height: 32)
            }
            .disabled(!player.hasNext)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, inAccessory ? 14 : 12)
        .padding(.vertical, inAccessory ? 0 : 8)
        .background {
            if !inAccessory {
                RoundedRectangle(cornerRadius: 14)
                    .fill(.ultraThickMaterial)
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if track != nil { player.showNowPlaying = true } }
    }
}

/// Floating mini player for iOS versions before 26.
struct LegacyMiniPlayer: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        if player.current != nil {
            MiniPlayer()
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
        }
    }
}

// MARK: - Now Playing

struct NowPlayingView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var showQueue = false
    @State private var showLyrics = false
    @State private var trackForPlaylist: Track?

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(.white.opacity(0.4))
                .frame(width: 40, height: 5)
                .padding(.top, 10)
                .padding(.bottom, 20)
                .contentShape(Rectangle())
                .onTapGesture { dismiss() }

            if let track = player.current {
                if showQueue {
                    queue(for: track)
                } else if showLyrics {
                    VStack(alignment: .leading, spacing: 10) {
                        compactHeader(for: track)
                        LyricsView()
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.bottom, 12)
                } else {
                    Spacer(minLength: 0)
                    SquareArtwork(url: player.artworkURL ?? track.thumbnailURL, corner: 12)
                        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                        .scaleEffect(player.isPlaying || player.isLoading ? 1 : 0.8)
                        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: player.isPlaying)
                    Spacer(minLength: 24)
                    titleRow(for: track)
                        .padding(.bottom, 20)
                }

                Scrubber(current: player.currentTime, duration: player.duration) { player.seek(to: $0) }
                    .disabled(player.isLoading)

                if let message = player.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }

                transportControls
                    .padding(.vertical, 24)

                HStack(spacing: 10) {
                    Image(systemName: "speaker.fill")
                    VolumeSlider().frame(height: 34)
                    Image(systemName: "speaker.wave.3.fill")
                }
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))

                bottomBar(for: track)
                    .padding(.top, 20)
            } else {
                Spacer()
                Text("Not Playing").font(.title3.weight(.semibold))
                Spacer()
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
        .foregroundStyle(.white)
        .background { NowPlayingBackground(url: player.artworkURL ?? player.current?.thumbnailURL) }
        .environment(\.colorScheme, .dark)
        .presentationBackground(.black)
        .sheet(item: $trackForPlaylist) { AddToPlaylistSheet(track: $0) }
    }

    private func titleRow(for track: Track) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                Text(track.artist)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer()
            Menu {
                Button { library.toggleLike(track) } label: {
                    library.isLiked(track)
                        ? Label("Undo Favorite", systemImage: "star.slash")
                        : Label("Favorite", systemImage: "star")
                }
                Button { trackForPlaylist = track } label: {
                    Label("Add to a Playlist…", systemImage: "text.badge.plus")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.bold))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.2), in: Circle())
            }
        }
    }

    private var transportControls: some View {
        HStack {
            Spacer()
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 32))
            }
            Spacer()
            Button { player.togglePlayPause() } label: {
                ZStack {
                    if player.isLoading {
                        ProgressView().controlSize(.large).tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 48))
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: 72, height: 72)
            }
            Spacer()
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 32))
            }
            .disabled(!player.hasNext)
            .opacity(player.hasNext ? 1 : 0.4)
            Spacer()
        }
        .buttonStyle(.plain)
    }

    private func bottomBar(for track: Track) -> some View {
        HStack {
            Spacer()
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    showLyrics.toggle()
                    if showLyrics { showQueue = false }
                }
            } label: {
                Image(systemName: "quote.bubble")
                    .font(.title3)
                    .frame(width: 40, height: 36)
                    .background(showLyrics ? Color.white.opacity(0.25) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8))
            }
            Spacer()
            AirPlayButton().frame(width: 40, height: 36)
            Spacer()
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    showQueue.toggle()
                    if showQueue { showLyrics = false }
                }
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .frame(width: 40, height: 36)
                    .background(showQueue ? Color.white.opacity(0.25) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8))
            }
            Spacer()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.75))
    }

    private func compactHeader(for track: Track) -> some View {
        HStack(spacing: 12) {
            Artwork(url: player.artworkURL ?? track.thumbnailURL, size: 56, corner: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.headline).lineLimit(1)
                Text(track.artist).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            }
            Spacer()
            Button { library.toggleLike(track) } label: {
                Image(systemName: library.isLiked(track) ? "star.fill" : "star")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
        }
    }

    private func queue(for track: Track) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Artwork(url: player.artworkURL ?? track.thumbnailURL, size: 64, corner: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.headline).lineLimit(1)
                    Text(track.artist).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                Spacer()
            }
            Text("Playing Next").font(.headline)
            let upNext = Array(player.queue.enumerated().filter { $0.offset > player.index }.prefix(100))
            if upNext.isEmpty {
                Text("Nothing queued. Use Play Next or Play Last on any song.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(upNext, id: \.offset) { item in
                            HStack(spacing: 12) {
                                Artwork(url: item.element.thumbnailURL, size: 44, corner: 6, key: item.element.artKey)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.element.title).lineLimit(1)
                                    Text(item.element.artist)
                                        .font(.subheadline)
                                        .foregroundStyle(.white.opacity(0.6))
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                            .onTapGesture { player.jump(to: item.offset) }
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.bottom, 16)
    }
}

// MARK: - Lyrics

struct LyricsView: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        switch player.lyrics {
        case .idle, .loading:
            ProgressView()
                .tint(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .unavailable:
            VStack(spacing: 10) {
                Image(systemName: "quote.bubble").font(.largeTitle)
                Text("Lyrics aren't available for this song.")
            }
            .foregroundStyle(.white.opacity(0.6))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .plain(let text):
            ScrollView(showsIndicators: false) {
                Text(text)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 16)
            }
        case .synced(let lines):
            SyncedLyricsView(lines: lines)
        }
    }
}

/// Apple-Music-style lyrics: the current line is bright and scrolls into place;
/// tap any line to jump there.
struct SyncedLyricsView: View {
    let lines: [LyricLine]
    @EnvironmentObject private var player: Player

    private var currentIndex: Int? {
        let t = player.currentTime + 0.25          // tiny lead so the line lights up on the beat
        return lines.lastIndex { $0.time <= t }
    }

    var body: some View {
        let current = currentIndex
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    Color.clear.frame(height: 30)
                    ForEach(lines) { line in
                        let isCurrent = line.id == current
                        Text(line.text.isEmpty ? "• • •" : line.text)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.white.opacity(isCurrent ? 1 : 0.38))
                            .blur(radius: isCurrent ? 0 : 0.7)
                            .scaleEffect(isCurrent ? 1 : 0.96, anchor: .leading)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .id(line.id)
                            .onTapGesture {
                                player.seek(to: line.time)
                                if !player.isPlaying { player.resume() }
                            }
                            .animation(.easeInOut(duration: 0.35), value: isCurrent)
                    }
                    Color.clear.frame(height: 320)
                }
            }
            .onAppear {
                if let current { proxy.scrollTo(current, anchor: UnitPoint(x: 0, y: 0.25)) }
            }
            .onChange(of: current) {
                guard let current else { return }
                withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) {
                    proxy.scrollTo(current, anchor: UnitPoint(x: 0, y: 0.25))
                }
            }
        }
        .mask(
            LinearGradient(stops: [.init(color: .clear, location: 0),
                                   .init(color: .black, location: 0.07),
                                   .init(color: .black, location: 0.85),
                                   .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        )
    }
}

/// Blurred, darkened album art behind the Now Playing screen.
struct NowPlayingBackground: View {
    let url: URL?

    var body: some View {
        ZStack {
            Color(white: 0.12)
            Color.clear
                .overlay {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
                }
                .blur(radius: 70)
                .scaleEffect(1.4)
                .opacity(0.9)
                .clipped()
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.55)],
                           startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: url)
    }
}

/// Thin progress bar that thickens while you drag it.
struct Scrubber: View {
    let current: Double
    let duration: Double
    let onSeek: (Double) -> Void
    @State private var dragValue: Double?

    var body: some View {
        let value = dragValue ?? current
        let progress = duration > 0 ? min(max(value / duration, 0), 1) : 0
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25))
                    Capsule()
                        .fill(.white.opacity(dragValue == nil ? 0.75 : 1))
                        .frame(width: geo.size.width * progress)
                }
                .frame(height: dragValue == nil ? 7 : 12)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            guard duration > 0, geo.size.width > 0 else { return }
                            dragValue = min(max(g.location.x / geo.size.width, 0), 1) * duration
                        }
                        .onEnded { _ in
                            if let v = dragValue { onSeek(v) }
                            dragValue = nil
                        }
                )
                .animation(.easeOut(duration: 0.15), value: dragValue == nil)
            }
            .frame(height: 20)
            HStack {
                Text(formatTime(value))
                Spacer()
                Text("-" + formatTime(max(duration - value, 0)))
            }
            .font(.caption2.monospacedDigit().weight(.medium))
            .foregroundStyle(.white.opacity(0.6))
        }
    }
}
