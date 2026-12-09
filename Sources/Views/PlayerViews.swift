import SwiftUI

struct MiniPlayer: View {
    @EnvironmentObject private var player: Player

    var body: some View {
        if let track = player.current {
            HStack(spacing: 12) {
                Artwork(url: track.thumbnailURL, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if player.isLoading {
                    ProgressView().frame(width: 36, height: 36)
                } else {
                    Button { player.togglePlayPause() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .frame(width: 36, height: 36)
                    }
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                }
                .disabled(!player.hasNext)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
            .onTapGesture { player.showNowPlaying = true }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
        }
    }
}

struct NowPlayingView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    @State private var trackForPlaylist: Track?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let track = player.current {
                    VStack(spacing: 24) {
                        Artwork(url: track.thumbnailURL, size: 300, corner: 16)
                            .shadow(radius: 20)

                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(track.title).font(.title2.bold()).lineLimit(2)
                                Text(track.artist).font(.title3).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { library.toggleLike(track) } label: {
                                Image(systemName: library.isLiked(track) ? "heart.fill" : "heart").font(.title2)
                            }
                            Button { trackForPlaylist = track } label: {
                                Image(systemName: "text.badge.plus").font(.title2)
                            }
                        }

                        VStack(spacing: 4) {
                            Slider(value: Binding(get: { scrubbing ? scrubValue : player.currentTime },
                                                  set: { scrubValue = $0 }),
                                   in: 0...max(player.duration, 1),
                                   onEditingChanged: { editing in
                                       if editing {
                                           scrubValue = player.currentTime
                                           scrubbing = true
                                       } else {
                                           player.seek(to: scrubValue)
                                           scrubbing = false
                                       }
                                   })
                            HStack {
                                Text(formatTime(scrubbing ? scrubValue : player.currentTime))
                                Spacer()
                                Text(formatTime(player.duration))
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
                        .disabled(player.isLoading)

                        HStack(spacing: 48) {
                            Button { player.previous() } label: {
                                Image(systemName: "backward.fill").font(.title)
                            }
                            Button { player.togglePlayPause() } label: {
                                ZStack {
                                    if player.isLoading {
                                        ProgressView().controlSize(.large)
                                    } else {
                                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                            .font(.system(size: 64))
                                    }
                                }
                                .frame(width: 72, height: 72)
                            }
                            Button { player.next() } label: {
                                Image(systemName: "forward.fill").font(.title)
                            }
                            .disabled(!player.hasNext)
                        }
                        .buttonStyle(.plain)

                        if let message = player.errorMessage {
                            Text(message)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                        }

                        if player.hasNext {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Up Next").font(.headline)
                                ForEach(upNext, id: \.offset) { item in
                                    Button { player.jump(to: item.offset) } label: {
                                        TrackRow(track: item.element, showsMenu: false)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding()
                } else {
                    ContentUnavailableView("Nothing playing", systemImage: "music.note")
                        .padding(.top, 80)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "chevron.down") }
                }
            }
            .sheet(item: $trackForPlaylist) { AddToPlaylistSheet(track: $0) }
        }
    }

    private var upNext: [(offset: Int, element: Track)] {
        Array(player.queue.enumerated().filter { $0.offset > player.index }.prefix(50))
    }
}
