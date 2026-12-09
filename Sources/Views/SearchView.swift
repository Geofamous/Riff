import SwiftUI

struct SearchView: View {
    enum Kind: String, CaseIterable, Identifiable {
        case songs = "Songs"
        case albums = "Albums"
        var id: String { rawValue }
    }

    @EnvironmentObject private var player: Player
    @State private var query = ""
    @State private var kind: Kind = .songs
    @State private var songs: [Track] = []
    @State private var albums: [Album] = []
    @State private var isSearching = false
    @State private var errorText: String?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        List {
            Picker("Type", selection: $kind) {
                ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)

            if isSearching {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowSeparator(.hidden)
            }
            if let errorText {
                Text(errorText).foregroundStyle(.secondary)
            }

            switch kind {
            case .songs:
                ForEach(Array(songs.enumerated()), id: \.offset) { i, track in
                    Button { player.play(songs, startAt: i) } label: { TrackRow(track: track) }
                        .buttonStyle(.plain)
                }
            case .albums:
                ForEach(albums) { album in
                    NavigationLink(value: album) { AlbumRow(album: album) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Songs, albums, artists")
        .onSubmit(of: .search) { search() }
        .onChange(of: kind) { search() }
        .navigationDestination(for: Album.self) { AlbumView(album: $0) }
        .overlay {
            if songs.isEmpty && albums.isEmpty && !isSearching && errorText == nil {
                ContentUnavailableView("Search YouTube Music",
                                       systemImage: "magnifyingglass",
                                       description: Text("Find songs to play and albums to save."))
            }
        }
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searchTask?.cancel()
        isSearching = true
        errorText = nil
        let kind = kind
        searchTask = Task {
            do {
                switch kind {
                case .songs:
                    let results = try await InnerTube.searchSongs(q)
                    guard !Task.isCancelled else { return }
                    songs = results
                    if results.isEmpty { errorText = "No songs found." }
                case .albums:
                    let results = try await InnerTube.searchAlbums(q)
                    guard !Task.isCancelled else { return }
                    albums = results
                    if results.isEmpty { errorText = "No albums found." }
                }
            } catch {
                guard !Task.isCancelled else { return }
                errorText = error.localizedDescription
            }
            isSearching = false
        }
    }
}
