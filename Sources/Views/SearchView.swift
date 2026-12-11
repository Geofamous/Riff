import SwiftUI

struct SearchView: View {
    enum Kind: String, CaseIterable, Identifiable {
        case songs = "Songs"
        case albums = "Albums"
        var id: String { rawValue }
    }

    @EnvironmentObject private var player: Player
    @AppStorage("recentSearches") private var recentRaw = ""
    @State private var query = ""
    @State private var kind: Kind = .songs
    @State private var songs: [Track] = []
    @State private var albums: [Album] = []
    @State private var isSearching = false
    @State private var errorText: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var suggestions: [String] = []
    @State private var submitted = ""

    private var recents: [String] { recentRaw.split(separator: "\n").map(String.init) }
    private var hasResults: Bool { !songs.isEmpty || !albums.isEmpty }

    var body: some View {
        List {
            if hasResults || isSearching || errorText != nil {
                Picker("Type", selection: $kind) {
                    ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
            }

            if isSearching {
                HStack { Spacer(); ProgressView(); Spacer() }
                    .listRowSeparator(.hidden)
            }
            if let errorText {
                Text(errorText).foregroundStyle(.secondary)
            }

            if !hasResults && !isSearching && errorText == nil && !recents.isEmpty {
                Section {
                    ForEach(recents, id: \.self) { recent in
                        Button {
                            query = recent
                            search()
                        } label: {
                            Text(recent).foregroundStyle(Color.riff)
                        }
                    }
                } header: {
                    HStack {
                        Text("Recently Searched")
                            .font(.title3.bold())
                            .foregroundStyle(.primary)
                            .textCase(nil)
                        Spacer()
                        Button("Clear") { recentRaw = "" }
                            .font(.subheadline)
                            .textCase(nil)
                    }
                }
            }

            switch kind {
            case .songs:
                ForEach(Array(songs.enumerated()), id: \.offset) { i, track in
                    TrackRow(track: track) { player.play(songs, startAt: i) }
                }
            case .albums:
                ForEach(albums) { album in
                    NavigationLink(value: album) { AlbumRow(album: album) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Artists, Songs, Albums")
        .searchSuggestions {
            ForEach(suggestions, id: \.self) { suggestion in
                Button {
                    query = suggestion
                    search()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: recents.contains(suggestion) ? "clock.arrow.circlepath" : "magnifyingglass")
                            .foregroundStyle(.secondary)
                        Text(suggestion).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.left").font(.footnote).foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .task(id: query) { await loadSuggestions() }
        .onSubmit(of: .search) { search() }
        .onChange(of: kind) { search() }
        .onChange(of: query) {
            if query.isEmpty {
                searchTask?.cancel()
                songs = []
                albums = []
                errorText = nil
                isSearching = false
            }
        }
        .navigationDestination(for: Album.self) { AlbumView(album: $0) }
        .overlay {
            if !hasResults && !isSearching && errorText == nil && recents.isEmpty {
                ContentUnavailableView("Search",
                                       systemImage: "magnifyingglass",
                                       description: Text("Find songs to play and albums to add to your library."))
            }
        }
    }

    /// Recent searches that match first, then YouTube Music's suggestions; waits for a short pause in typing.
    private func loadSuggestions() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, q != submitted else { suggestions = []; return }
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        let local = recents.filter { $0.localizedCaseInsensitiveContains(q) }.prefix(3)
        let remote = (try? await InnerTube.suggestions(q)) ?? []
        guard !Task.isCancelled else { return }
        var seen = Set<String>()
        suggestions = Array((Array(local) + remote).filter { seen.insert($0.lowercased()).inserted }.prefix(8))
    }

    private func remember(_ q: String) {
        var list = recents.filter { $0.caseInsensitiveCompare(q) != .orderedSame }
        list.insert(q, at: 0)
        recentRaw = list.prefix(10).joined(separator: "\n")
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        submitted = q
        suggestions = []
        remember(q)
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
