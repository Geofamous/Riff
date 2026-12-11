import SwiftUI
import AVKit
import MediaPlayer

extension Color {
    /// Red-pink accent in the style of Apple's music app.
    static let riff = Color(red: 0.98, green: 0.18, blue: 0.29)
}

// MARK: - Navigation helper

/// Lets any song menu open that song's album in the current tab.
struct OpenAlbumAction {
    let open: (Album) -> Void
    func callAsFunction(_ album: Album) { open(album) }
}

private struct OpenAlbumKey: EnvironmentKey {
    static let defaultValue: OpenAlbumAction? = nil
}

extension EnvironmentValues {
    var openAlbum: OpenAlbumAction? {
        get { self[OpenAlbumKey.self] }
        set { self[OpenAlbumKey.self] = newValue }
    }
}

/// The small "E" shown next to explicit songs and albums.
struct ExplicitBadge: View {
    var body: some View {
        Text("E")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color(uiColor: .systemBackground))
            .frame(width: 13, height: 13)
            .background(Color.secondary, in: RoundedRectangle(cornerRadius: 2.5))
            .accessibilityLabel("Explicit")
    }
}

// MARK: - Artwork

/// Fixed-size square artwork.
struct Artwork: View {
    let url: URL?
    var size: CGFloat = 48
    var corner: CGFloat = 6
    /// When set, the official cover is looked up and replaces `url` once found.
    var key: ArtKey? = nil
    @State private var official: URL?

    var body: some View {
        AsyncImage(url: official ?? url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    Color(uiColor: .secondarySystemFill)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.35))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .task(id: key) {
            if let key { official = await OfficialCatalog.shared.info(for: key)?.artworkURL }
        }
    }
}

/// Square artwork that fills the available width.
struct SquareArtwork: View {
    let url: URL?
    var corner: CGFloat = 8
    var key: ArtKey? = nil
    @State private var official: URL?

    var body: some View {
        Color(uiColor: .secondarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                AsyncImage(url: official ?? url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .task(id: key) {
                if let key { official = await OfficialCatalog.shared.info(for: key)?.artworkURL }
            }
    }
}

/// Playlist cover: a 2x2 grid of song artwork, like Apple's playlists.
struct MosaicArtwork: View {
    let urls: [URL?]
    var size: CGFloat
    var corner: CGFloat = 8

    var body: some View {
        let images = uniqueURLs
        Group {
            if images.count >= 4 {
                let half = size / 2
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Artwork(url: images[0], size: half, corner: 0)
                        Artwork(url: images[1], size: half, corner: 0)
                    }
                    HStack(spacing: 0) {
                        Artwork(url: images[2], size: half, corner: 0)
                        Artwork(url: images[3], size: half, corner: 0)
                    }
                }
            } else if let first = images.first {
                Artwork(url: first, size: size, corner: 0)
            } else {
                ZStack {
                    LinearGradient(colors: [Color.riff, Color.riff.opacity(0.55)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note.list")
                        .font(.system(size: size * 0.35))
                        .foregroundStyle(.white)
                }
                .frame(width: size, height: size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner))
    }

    private var uniqueURLs: [URL] {
        var seen = Set<URL>()
        return urls.compactMap { $0 }.filter { seen.insert($0).inserted }.prefix(4).map { $0 }
    }
}

// MARK: - Rows & tiles

struct TrackRow: View {
    let track: Track
    var number: Int? = nil
    var showsMenu = true
    var action: () -> Void = {}
    @EnvironmentObject private var player: Player

    private var isCurrent: Bool { player.current?.videoId == track.videoId }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 12) {
                if let number {
                    ZStack {
                        if isCurrent {
                            Image(systemName: "waveform")
                                .foregroundStyle(Color.riff)
                                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                        } else {
                            Text("\(number)").foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline.monospacedDigit())
                    .frame(width: 24)
                } else {
                    Artwork(url: track.thumbnailURL, size: 44, corner: 5, key: track.artKey)
                        .overlay {
                            if isCurrent {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.35))
                                    Image(systemName: "waveform")
                                        .foregroundStyle(.white)
                                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                                }
                            }
                        }
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(track.title)
                            .lineLimit(1)
                            .foregroundStyle(isCurrent ? Color.riff : Color.primary)
                        if track.isExplicit { ExplicitBadge() }
                    }
                    if number == nil || (track.albumArtist != nil && track.artist != track.albumArtist) {
                        Text(track.artist)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                // Divider starts under the title, not at the screen edge (like Apple Music).
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: action)

            if showsMenu {
                Menu {
                    TrackMenuItems(track: track)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
            }
        }
        .listRowInsets(EdgeInsets(top: number == nil ? 5 : 2, leading: 16, bottom: number == nil ? 5 : 2, trailing: 10))
        .contextMenu {
            if showsMenu { TrackMenuItems(track: track) }
        }
    }
}

struct TrackMenuItems: View {
    let track: Track
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.openAlbum) private var openAlbum

    var body: some View {
        if library.isSavedIndividually(track) {
            Button(role: .destructive) { library.removeSong(track) } label: {
                Label("Remove from Library", systemImage: "trash")
            }
        } else if !library.isInLibrary(track) {
            Button { library.addSong(track) } label: {
                Label("Add to Library", systemImage: "plus")
            }
        }
        Divider()
        Button { player.playNext(track) } label: {
            Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
        Button { player.addToQueue(track) } label: {
            Label("Play Last", systemImage: "text.line.last.and.arrowtriangle.forward")
        }
        Divider()
        Button { library.trackToAddToPlaylist = track } label: {
            Label("Add to a Playlist…", systemImage: "text.badge.plus")
        }
        Button { library.toggleLike(track) } label: {
            library.isLiked(track)
                ? Label("Undo Favorite", systemImage: "star.slash")
                : Label("Favorite", systemImage: "star")
        }
        if let albumId = track.albumId, let openAlbum {
            Divider()
            Button {
                openAlbum(Album(browseId: albumId,
                                title: track.album ?? "Album",
                                artist: track.albumArtist ?? track.artist,
                                year: track.year,
                                thumbnailURL: track.thumbnailURL))
            } label: {
                Label("Go to Album", systemImage: "square.stack")
            }
        }
    }
}

struct AlbumRow: View {
    let album: Album

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: album.thumbnailURL, size: 56, corner: 6, key: album.artKey)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(album.title).lineLimit(1)
                    if album.isExplicit { ExplicitBadge() }
                }
                Text(albumSubtitle(album))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

struct AlbumTile: View {
    let album: Album

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SquareArtwork(url: album.thumbnailURL, key: album.artKey)
                .padding(.bottom, 4)
            HStack(spacing: 4) {
                Text(album.title)
                    .font(.subheadline)
                    .lineLimit(1)
                if album.isExplicit { ExplicitBadge() }
            }
            Text(album.artist)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

/// Grid tile for a single song in "Recently Added".
struct SongTile: View {
    let track: Track

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SquareArtwork(url: track.thumbnailURL, key: track.artKey)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "music.note")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.black.opacity(0.45), in: Circle())
                        .padding(6)
                }
                .padding(.bottom, 4)
            HStack(spacing: 4) {
                Text(track.title)
                    .font(.subheadline)
                    .lineLimit(1)
                if track.isExplicit { ExplicitBadge() }
            }
            Text(track.artist)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

func albumSubtitle(_ album: Album) -> String {
    [album.kind ?? "Album", album.artist, album.year ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
}

// MARK: - Album / playlist header

struct CollectionHeader<Art: View>: View {
    let title: String
    let subtitle: String
    var detail: String? = nil
    var explicit = false
    let tracks: [Track]
    @ViewBuilder let art: () -> Art
    @EnvironmentObject private var player: Player

    var body: some View {
        VStack(spacing: 4) {
            art()
                .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                .padding(.bottom, 14)
            HStack(spacing: 6) {
                Text(title)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                if explicit { ExplicitBadge() }
            }
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.title3)
                    .foregroundStyle(Color.riff)
                    .multilineTextAlignment(.center)
            }
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            HStack(spacing: 14) {
                PillButton(title: "Play", icon: "play.fill") { player.play(tracks) }
                PillButton(title: "Shuffle", icon: "shuffle") { player.play(tracks.shuffled()) }
            }
            .padding(.top, 14)
            .disabled(tracks.isEmpty)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
    }
}

struct PillButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(Color.riff)
                .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - System controls

/// The system volume slider (moves with the phone's volume buttons).
struct VolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.tintColor = .white
        return view
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

/// The AirPlay / Bluetooth output picker.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor.white.withAlphaComponent(0.7)
        view.activeTintColor = .white
        view.prioritizesVideoDevices = false
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

// MARK: - Add to playlist

struct AddToPlaylistSheet: View {
    let track: Track
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New Playlist", text: $newName)
                        Button("Create") {
                            let playlist = library.createPlaylist(named: newName)
                            library.add(track, to: playlist.id)
                            dismiss()
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if !library.playlists.isEmpty {
                    Section("Playlists") {
                        ForEach(library.playlists) { playlist in
                            Button {
                                library.add(track, to: playlist.id)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    MosaicArtwork(urls: playlist.tracks.map(\.thumbnailURL), size: 44, corner: 6)
                                    Text(playlist.name).foregroundStyle(.primary)
                                    Spacer()
                                    Text("\(playlist.tracks.count)").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
