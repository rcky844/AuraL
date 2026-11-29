import SwiftUI

// MARK: - Search tab

/// The Search tab is now a thin host around the shared `SearchResultsContainer`,
/// so Home and the Search tab use the exact same search behaviour.
struct SearchView: View {
    @State private var query = ""
    @State private var path = AuraNavPath()
    @State private var scrollY: CGFloat = 0

    private let titleHeight: CGFloat = BottomChrome.isPad ? 84 : 52
    private let searchBarHeight: CGFloat = 56

    /// The title goes up with the rows and fades as it goes; the field follows it until it
    /// reaches the top, then stays there, as in the system's music app, so a new search is
    /// never a scroll back up away. A pull still brings both down with the rows.
    private var headerOffset: CGFloat { -min(scrollY, titleRoom + titleHeight + Pad.titleBottom) }
    /// On an iPad the title sits below the tab bar floating at the top.
    private let titleRoom: CGFloat = BottomChrome.isPad ? Pad.titleTop + 12 : 0
    private var titleOpacity: Double { 1 - min(max(scrollY / (titleHeight * 0.7), 0), 1) }

    var body: some View {
        AuraNavigationStack(path: $path) {
            SearchResultsContainer(query: $query, navPath: $path)
                // Results scroll UNDER the status bar; reserve room for title + search field.
                .auraIgnoresSafeArea(region: .container, edges: .top)
                .auraContentMargins(.top, TabChrome.contentTop + titleRoom + titleHeight + Pad.titleBottom + searchBarHeight, for: .scrollContent)
                // Big-left title above the search field, both scrolling away with the rows.
                .auraOverlay(alignment: .top) {
                    VStack(spacing: Pad.titleBottom) {
                        Text("search")
                            .auraDisplay(Pad.titleSize)
                            .auraDynamicTypeSize(isPad: BottomChrome.isPad)
                            .auraForegroundColor(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: titleHeight)
                            .padding(.horizontal, 16)
                            .opacity(titleOpacity)
                        SearchFieldBar(text: $query, prompt: "Search your library…")
                            .frame(height: searchBarHeight)
                    }
                    .padding(.horizontal, Pad.side)
                    .padding(.top, TabChrome.contentTop + titleRoom)
                    // Once the title has gone, the rows fade into the page as they rise to the
                    // glass field, rather than showing sharp all round it.
                    .auraBackground {
                        LinearGradient(stops: [.init(color: .themeBg, location: 0),
                                               .init(color: .themeBg, location: 0.45),
                                               .init(color: .themeBg.opacity(0), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .opacity(1 - titleOpacity)
                            .allowsHitTesting(false)
                    }
                    .offset(y: headerOffset)
                    .auraIgnoresSafeArea(region: .container, edges: .top)
                }
                .auraOnScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in
                    scrollY = y
                }
                .tabRootCanvas()
                .auraToolbarHidden()
                .searchDestinations()
        }
        .onReceive(NotificationCenter.default.publisher(for: .searchTabReselected)) { _ in
            query = ""
            path = AuraNavPath()
        }
    }
}

extension Notification.Name {
    static let searchTabReselected = Notification.Name("searchTabReselected")
    static let replayWelcome = Notification.Name("replayWelcome")
}

// MARK: - Shared navigation destinations

extension View {
    /// Registers the navigation destinations every search host needs.
    func searchDestinations() -> some View {
        self
            .auraSettledNavigationDestination(for: Album.self) { AlbumDetailView(albumId: $0.id) }
            .auraSettledNavigationDestination(for: Artist.self) { ArtistDetailView(artistId: $0.id, artistName: $0.name, coverArt: $0.coverArt) }
            .auraSettledNavigationDestination(for: Playlist.self) { PlaylistDetailView(playlistId: $0.id) }
            .auraSettledNavigationDestination(for: Mix.self) { MixDetailView(mix: $0) }
            .auraSettledNavigationDestination(for: RadarRelease.self) { RadarReleaseView(release: $0) }
    }
}

// MARK: - Reusable search experience

/// The full search experience — recents-with-thumbnails when the query is empty,
/// ranked results otherwise. Owns its own session state, drives the shared
/// `SearchIndex` engine, and navigates via value-based links so it works inside
/// whichever NavigationStack hosts it (Search tab or Home).
struct SearchResultsContainer: View {
    @Binding var query: String
    /// The host's navigation path — taps push programmatically, which (unlike
    /// `NavigationLink`) works reliably while a `.searchable` field is active.
    @Binding var navPath: AuraNavPath
    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.appAccentColor) private var accentColor

    @AuraStateObject private var appSettings = AppSettings.shared
    @State private var results = SearchResults()
    @State private var isSearching = false
    /// The query the current `results` actually belong to. The empty-state ("No results
    /// for …") is gated on this matching the live query, so it can never render for a
    /// query we haven't finished searching yet (debounce window / first keystroke frame).
    @State private var searchedQuery = ""
    @State private var expandedSections: Set<String> = []
    /// Played songs with a line holding the query, and that line.
    @State private var lyricMatches: [(song: Song, line: String)] = []
    /// The query `lyricMatches` answers: they are found on the phone, so they show before
    /// the server's answer instead of waiting for it.
    @State private var lyricsQuery = ""
    @AuraStateObject private var history = SearchHistory.shared
    /// What Deezer has for the query that the library doesn't.
    @State private var deezer = DeezerFinds()
    /// A link pasted from another service, read back to the song it plays; the search then
    /// runs on its title and artist.
    @State private var linkTrack: (query: String, track: PastedLink.Track)?
    @State private var linkCopied = false

    private let collapsedLimit = 4
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        // ONE stable List with conditional rows. Previously this switched between two
        // separate List views on the first keystroke (empty → results); that teardown
        // dropped the search field's keyboard focus, closing the keyboard after one letter.
        // A single List keeps the scroll view (and the field's focus) alive.
        AuraScrollViewReader { proxy in
        List {
            // iOS 15's plain List still gives this zero-height anchor a default opaque
            // cell. Its insets land exactly under the search field, so clear the row
            // chrome there rather than leaving a black strip above the filters.
            if #available(iOS 16.0, *) {
                Color.clear.frame(height: 0).id("search-top")
            } else {
                Color.clear.frame(height: 0).id("search-top").clearRow()
            }
            operatorChips
            if trimmedQuery.isEmpty {
                recentsRows
            } else {
                pastedLinkRow
                resultsRows
            }
            // Under the recents as under the results: the last row clears the mini player.
            ListEndSpacer()
                .auraListRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        // A plain List holds every row to 44pt, so the one-line rows — "Did you mean", "Show
        // more" — stood in tall empty boxes whatever their insets said.
        .environment(\.defaultMinListRowHeight, 0)
        .auraScrollContentBackgroundHidden()
        .auraScrollIndicatorsHidden()
        .auraScrollDismissesKeyboard(.immediately)
        // A changed query goes back to the first results: the rows scrolled past were the old
        // query's. To the top edge, which keeps the room under the title and field; scrolling to
        // a row put that row at the screen's top, under the field, with the title pushed away.
        .auraOnChange(of: trimmedQuery) { _ in
            withAnimation { proxy.scrollTo("search-top", anchor: .top) }
        }
        // No page colour of its own: the host paints it, with the tab-root glow at its top
        // (`tabRootCanvas`), which an opaque background here would hide.
        .auraTask { SearchIndex.shared.prefetchIfNeeded() }
        .auraTask(id: query) { await runSearch() }
        .auraTask(id: query) { await runDeezerSearch() }
        .auraTask(id: query) { await identifyPastedLink() }
        // What turns a look into a listen. An album or artist opened from search sits armed
        // until something from it actually plays.
        .auraOnChange(of: player.playbackSource) { _, source in
            if !navPath.isEmpty { history.commitIfPlaying(source: source) }
        }
        // Back at the root without having played anything — the entry was just browsing.
        .auraOnChange(of: navPath.count) { _, depth in
            if depth == 0 { history.disarm() }
        }
        }
    }

    // MARK: Search execution

    private func identifyPastedLink() async {
        guard let url = PastedLink.url(in: query) else { return }
        guard let track = await PastedLink.identify(url), !Task.isCancelled else { return }
        let text = [track.title, track.artist].filter { !$0.isEmpty }.joined(separator: " ")
        linkTrack = (text, track)
        linkCopied = false
        query = text
    }

    /// The song a pasted link plays, to read or copy (a title in another alphabet, say).
    @ViewBuilder
    private var pastedLinkRow: some View {
        if let linkTrack, linkTrack.query == query {
            let line = [linkTrack.track.title, linkTrack.track.artist].filter { !$0.isEmpty }.joined(separator: " · ")
            HStack(spacing: 10) {
                Image(systemName: "link").auraForegroundColor(.secondary)
                Text(line)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .auraTextSelection(.enabled)
                Spacer(minLength: 8)
                Button {
                    UIPasteboard.general.string = line
                    linkCopied = true
                } label: {
                    Image(systemName: linkCopied ? "checkmark" : "doc.on.doc")
                        .auraContentTransition(.symbolEffectReplace)
                }
                .auraButtonStyle(.borderless)
                .auraAccessibilityLabel("Copy All")
                .auraSensoryFeedback(.success, trigger: linkCopied) { _, new in new }
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            .auraListRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }

    private func runSearch() async {
        let q = trimmedQuery
        // Only an operator typed so far ("genre:"): its chips are the answer, not a search
        // for the word "genre".
        guard !q.isEmpty, !LocalSearch.parse(q).isEmpty else {
            results = SearchResults()
            lyricMatches = []
            isSearching = false; expandedSections = []
            searchedQuery = ""
            return
        }
        // Leaving and re-entering the tab re-fires `.auraTask(id:)` with an unchanged query.
        // Re-querying then threw the loader up and rebuilt every row for a result set we
        // already had on screen — the whole page visibly jumped for nothing.
        if q == searchedQuery, !results.isEmpty { return }
        expandedSections = []
        // A pasted link is about to be replaced by the song it plays: no "No results" for the URL.
        if PastedLink.url(in: q) != nil { isSearching = true; try? await Task.auraSleep(seconds: 4) }
        if Task.isCancelled { return }
        // Raise the spinner BEFORE the debounce sleep — otherwise the empty query state
        // sits with isSearching == false during those 350ms and the empty-state flashes.
        isSearching = true
        // `.auraTask(id:)` cancels the previous run on each keystroke → debounce + cancel.
        // Answered on the phone, a search needs only to wait out a burst of typing.
        try? await Task.auraSleep(milliseconds: LibraryIndex.shared.isReady ? 120 : 350)
        if Task.isCancelled { return }
        lyricMatches = LyricsIndex.shared.search(q)
        lyricsQuery = q

        let found = await SearchIndex.shared.search(query: q)
        if Task.isCancelled { return }
        results = found
        // Songs already among the results don't need listing again for their words.
        let shown = Set(found.songs.map(\.id))
        lyricMatches = lyricMatches.filter { !shown.contains($0.song.id) }
        searchedQuery = q
        isSearching = false
    }

    /// Asks Deezer too — with the radar on, since it's Deezer's catalogue — and leaves out
    /// what the library's own answer already holds, so it waits for that.
    private func runDeezerSearch() async {
        let q = trimmedQuery
        guard appSettings.radarEnabled, q.count >= 2, !LocalSearch.parse(q).isEmpty else {
            deezer = DeezerFinds()
            return
        }
        if deezer.query == q { return }
        try? await Task.auraSleep(milliseconds: 500)
        if Task.isCancelled { return }
        let deezerQuery = LocalSearch.deezerQuery(q)
        guard !deezerQuery.isEmpty, let found = await RadarCatalog.search(deezerQuery), !Task.isCancelled else { return }
        for _ in 0..<100 where searchedQuery != q {
            try? await Task.auraSleep(milliseconds: 100)
            if Task.isCancelled { return }
        }
        let finds = DeezerFinds(query: q, songs: found.songs, albums: found.albums, library: results)
        RadarService.shared.remember(finds.releases + finds.songs.map(\.release))
        deezer = finds
    }

    // MARK: Recently searched (history with thumbnails)

    /// The search operators one tap away, and the library's names while one is typed.
    @ViewBuilder
    private var operatorChips: some View {
        let chips = LibraryIndex.shared.chips(for: query)
        if !chips.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(chips, id: \.self) { chip in
                        Button { query = chip.query } label: {
                            Text(chip.label)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .auraBackground(.white.opacity(0.1), in: Capsule())
                        }
                        .auraButtonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .auraScrollIndicatorsHidden()
            .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
            .auraListRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var recentsRows: some View {
        if history.entries.isEmpty {
            auraContentUnavailable(
                "Search Your Library",
                systemImage: "magnifyingglass",
                description: Text("Find artists, albums, songs and playlists.")
            )
            .auraListRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        } else {
            AuraSection {
                ForEach(history.entries) { entry in
                    recentEntryRow(entry)
                        // A plain List paints unstyled rows pure black, under the canvas.
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: appSettings.listDensity.verticalPadding + 2,
                                                  leading: 16, bottom: appSettings.listDensity.verticalPadding + 2, trailing: 16))
                        // No full swipe: a tap that drifted sideways was deleting the row.
                        .auraSwipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: AuraButtonRole.destructive) { history.remove(entry) } label: {
                                Image(systemName: "xmark")
                            }
                        }
                }
            } header: {
                HStack {
                    Text("Recently Searched").auraForegroundColor(.white)
                    Spacer()
                    Button("Clear") { history.clear() }.auraForegroundColor(.white)
                }
            }
        }
    }

    @ViewBuilder
    private func recentEntryRow(_ entry: RecentSearchEntry) -> some View {
        switch entry {
        case .song(let song):
            Button {
                // Left where it is: moved to the top under the finger, it looked deleted.
                player.playSong(song, source: .search(query: ""))
            } label: { recentEntryLabel(entry) }
            .auraButtonStyle(.plain)
        case .artist(let artist):
            auraNavigationLink(value: artist,
                               destination: { ArtistDetailView(artistId: $0.id, artistName: $0.name, coverArt: $0.coverArt) },
                               onTap: { history.arm(entry) }) { recentEntryLabel(entry) }
                .auraButtonStyle(.plain)
        case .album(let album):
            auraNavigationLink(value: album,
                               destination: { AlbumDetailView(albumId: $0.id) },
                               onTap: { history.arm(entry) }) { recentEntryLabel(entry) }
                .auraButtonStyle(.plain)
        case .playlist(let playlist):
            auraNavigationLink(value: playlist,
                               destination: { PlaylistDetailView(playlistId: $0.id) },
                               onTap: { history.arm(entry) }) { recentEntryLabel(entry) }
                .auraButtonStyle(.plain)
        case .mix(let mix):
            // Today's mix of that id when there is one; the saved copy once it's gone.
            let current = MixGenerator.shared.mixes.first { $0.id == mix.id } ?? mix
            auraNavigationLink(value: current,
                               destination: { MixDetailView(mix: $0) },
                               onTap: { history.arm(.mix(current)) }) { recentEntryLabel(entry) }
                .auraButtonStyle(.plain)
        }
    }

    private func recentEntryLabel(_ entry: RecentSearchEntry) -> some View {
        HStack(spacing: 12) {
            if case .mix(let mix) = entry {
                EditorialMixCover(mix: mix, size: 48, cornerRadius: 6)
            } else {
                CoverArtImage(coverArt: entry.coverArt, size: 48 * Pad.scale, cornerRadius: entry.isCircular ? 24 * Pad.scale : 6)
            }
            VStack(alignment: .leading, spacing: 2) {
                // The playing song in the accent, as in every other song list.
                Text(entry.title).font(.subheadline.weight(.medium)).lineLimit(1)
                    .auraForegroundColor(entry.playableSong.map { $0.id == player.currentSong?.id } == true
                                     ? accentColor : .primary)
                if let subtitle = entry.subtitle {
                    Text(subtitle).font(.caption).auraForegroundColor(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Image(systemName: entry.playableSong != nil ? "play.circle" : "chevron.right")
                .font(.caption).auraForegroundColor(Color.auraTertiary)
        }
        .contentShape(Rectangle())
    }

    // MARK: Results

    @ViewBuilder
    private var resultsRows: some View {
        if isSearching && results.isEmpty {
            // The skeleton only stands in for a first answer. Once there is one, it stays on
            // screen while the next letter is searched: "guett" and "guetta" find nearly the
            // same things, and swapping them for a loader at every key made the page blink.
            SkeletonSongList(count: 6)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .auraListRowSeparator(.hidden)
        } else {
            if results.isOffline {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash")
                        .font(.auraCaption2.weight(.semibold))
                    Text("Offline results — downloaded and cached songs only")
                        .font(.caption)
                }
                .auraForegroundColor(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .auraMaterialBackground(AuraMaterial.ultraThin, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .leading)
                .auraListRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            }

            if let suggestion = results.suggestedCorrection {
                Button { query = suggestion } label: {
                    HStack(spacing: 4) {
                        Text("Did you mean:").font(.subheadline).auraForegroundColor(.secondary)
                        Text(suggestion).font(.subheadline.bold()).auraForegroundColor(accentColor)
                    }
                    // A List row is ~44pt tall whatever it contains, so zeroing the insets
                    // alone left this single line floating in a tall empty box. Pinning the
                    // height to the text collapses the row to what it actually shows.
                    .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                }
                .auraButtonStyle(.plain)
                .auraListRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                // Every other row states its insets; this one inherited the List defaults —
                // ~11pt top and bottom and a 20pt leading edge — so it sat in a pocket of dead
                // space and didn't line up with the headers and rows at 16.
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 2, trailing: 16))
            }

            ForEach(matchingMixes) { mix in
                auraNavigationLink(value: mix,
                                   destination: { MixDetailView(mix: $0) },
                                   onTap: { history.arm(.mix(mix)) }) { mixRow(mix) }
                    .auraButtonStyle(.plain)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: appSettings.listDensity.verticalPadding + 2, leading: 16,
                                              bottom: appSettings.listDensity.verticalPadding + 2, trailing: 16))
            }

            ForEach(orderedSections(), id: \.self) { section in
                sectionContent(section)
            }

            if !lyricMatches.isEmpty && lyricsQuery == trimmedQuery {
                let isExpanded = expandedSections.contains("lyrics")
                sectionHeader("In Lyrics", section: "lyrics", total: lyricMatches.count)
                ForEach(isExpanded ? lyricMatches : Array(lyricMatches.prefix(collapsedLimit)), id: \.song.id) { match in
                    lyricRow(match.song, line: match.line)
                }
            }

            let deezerShown = deezer.query == trimmedQuery && !deezer.isEmpty
            if deezerShown {
                DeezerSearchRows(finds: deezer, navPath: $navPath)
                    .id(deezer.query)
            }

            if results.isEmpty && matchingMixes.isEmpty && lyricMatches.isEmpty && !deezerShown && !isSearching && searchedQuery == trimmedQuery {
                auraContentUnavailableSearch(text: trimmedQuery)
                    .auraListRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }

    }

    // MARK: Made For You

    /// The generated mixes a query names — a word of the title starting with it. The radar
    /// answers to what it is as well as to its name.
    private var matchingMixes: [Mix] {
        let typed = SongQuery.fold(trimmedQuery)
        guard typed.count >= 2 else { return [] }
        var mixes = MixGenerator.shared.mixes
        if appSettings.radarEnabled {
            mixes.insert(RadarService.shared.current?.mix ?? Radar.emptyMix, at: 0)
        }
        // The shelf's covers, as Home draws them.
        return CoverArtists.distinctLeads(mixes).filter { mix in
            var names = [mix.title]
            if mix.kind == .radar {
                names += [auraLocalized("New releases"), "release radar", "nouveautés", "sorties"]
            }
            return names.contains { name in
                let folded = SongQuery.fold(name)
                return folded.hasPrefix(typed) || folded.split(separator: " ").contains { $0.hasPrefix(typed) }
            }
        }
    }

    private func mixRow(_ mix: Mix) -> some View {
        HStack(spacing: 12) {
            EditorialMixCover(mix: mix, size: 48, cornerRadius: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(mix.title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(mix.subtitle).font(.caption).auraForegroundColor(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).auraForegroundColor(Color.auraTertiary)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func sectionContent(_ section: String) -> some View {
        switch section {
        case "artists":
            if !results.artists.isEmpty {
                let isExpanded = expandedSections.contains("artists")
                let visible = isExpanded ? results.artists : Array(results.artists.prefix(collapsedLimit))
                sectionHeader("Artists", section: "artists", total: results.artists.count)
                ForEach(visible) { artist in
                    entityRow(value: artist,
                              destination: { ArtistDetailView(artistId: $0.id, artistName: $0.name, coverArt: $0.coverArt) },
                              coverArt: artist.coverArt, circular: true,
                              title: artist.name, subtitle: nil) {
                        SearchRanking.shared.recordTap(query: trimmedQuery, resultId: artist.id)
                        // Armed, not recorded: opening an artist is not listening to one.
                        history.arm(.artist(artist))
                    }
                }
            }
        case "songs":
            if !results.songs.isEmpty {
                let isExpanded = expandedSections.contains("songs")
                let visible = isExpanded ? results.songs : Array(results.songs.prefix(collapsedLimit))
                sectionHeader("Songs", section: "songs", total: results.songs.count)
                ForEach(visible) { song in songRow(song) }
            }
        case "albums":
            if !results.albums.isEmpty {
                let isExpanded = expandedSections.contains("albums")
                let visible = isExpanded ? results.albums : Array(results.albums.prefix(collapsedLimit))
                sectionHeader("Albums", section: "albums", total: results.albums.count)
                ForEach(visible) { album in
                    entityRow(value: album,
                              destination: { AlbumDetailView(albumId: $0.id) },
                              coverArt: album.coverArt, circular: false,
                              title: album.name, subtitle: album.artist ?? auraLocalized("Unknown")) {
                        SearchRanking.shared.recordTap(query: trimmedQuery, resultId: album.id)
                        history.arm(.album(album))
                    }
                }
            }
        case "playlists":
            if !results.playlists.isEmpty {
                let isExpanded = expandedSections.contains("playlists")
                let visible = isExpanded ? results.playlists : Array(results.playlists.prefix(collapsedLimit))
                sectionHeader("Playlists", section: "playlists", total: results.playlists.count)
                ForEach(visible) { playlist in
                    entityRow(value: playlist,
                              destination: { PlaylistDetailView(playlistId: $0.id) },
                              coverArt: playlist.coverArt, circular: false,
                              title: playlist.name, subtitle: playlist.songCount.map { auraLocalized("\($0) songs") }) {
                        SearchRanking.shared.recordTap(query: trimmedQuery, resultId: playlist.id)
                        history.arm(.playlist(playlist))
                    }
                }
            }
        default:
            EmptyView()
        }
    }

    // MARK: Row builders

    private func entityRow<V: Hashable, Destination: View>(
        value: V,
        @ViewBuilder destination: @escaping (V) -> Destination,
        coverArt: String?, circular: Bool,
        title: String, subtitle: String?, onTap: @escaping () -> Void
    ) -> some View {
        auraNavigationLink(value: value, destination: destination, onTap: onTap) {
            HStack(spacing: 12) {
                CoverArtImage(coverArt: coverArt, size: 44 * Pad.scale, cornerRadius: circular ? 22 * Pad.scale : 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
                    if let subtitle { Text(subtitle).font(.caption).auraForegroundColor(.secondary).lineLimit(1) }
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .auraButtonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: appSettings.listDensity.verticalPadding + 2,
                                  leading: 16, bottom: appSettings.listDensity.verticalPadding + 2, trailing: 16))
    }

    private func lyricRow(_ song: Song, line: String) -> some View {
        Button {
            player.playSong(song, source: .search(query: trimmedQuery))
            history.record(.song(song))
        } label: {
            HStack(spacing: 12) {
                CoverArtImage(coverArt: song.displayCoverArt, size: 48, cornerRadius: 6,
                              placeholderName: song.title, placeholderKind: .album)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(verbatim: "“\(line)”").font(.caption).auraForegroundColor(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .auraButtonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: appSettings.listDensity.verticalPadding,
                                  leading: 16, bottom: appSettings.listDensity.verticalPadding, trailing: 16))
    }

    private func songRow(_ song: Song) -> some View {
        SongRowView(song: song, tappableArtist: false, disableSwipeActions: true) {
            SearchRanking.shared.recordTap(query: trimmedQuery, resultId: song.id)
            player.playSong(song, source: .search(query: trimmedQuery))
            history.record(.song(song))
        }
        .auraSwipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { player.addToQueue(song) } label: { Image(systemName: "text.append") }
                .auraAccessibilityLabel("Add to Queue").auraTint(.orange)
        }
        .auraSwipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { player.playNext(song) } label: { Image(systemName: "text.insert") }
                .auraAccessibilityLabel("Play Next").auraTint(.blue)
        }
        .listRowInsets(EdgeInsets(top: appSettings.listDensity.verticalPadding,
                                  leading: 16, bottom: appSettings.listDensity.verticalPadding, trailing: 16))
    }

    /// A section's title, with its See All on the right while it holds more than it shows.
    ///
    /// The See All used to be a row of its own under the section's last result. Sections
    /// run to different lengths, so those rows landed at scattered heights down the page,
    /// and between a section and the next they read as belonging to either. On the title
    /// it sits where the eye already is, at the same place in every section.
    private func sectionHeader(_ title: String, section: String, total: Int) -> some View {
        SearchSectionHeader(title: LocalizedStringKey(title), hidden: total - collapsedLimit,
                            isExpanded: expandedSections.contains(section)) {
            if expandedSections.contains(section) {
                expandedSections.remove(section)
            } else {
                expandedSections.insert(section)
            }
        }
    }

    // MARK: Section ordering

    private func orderedSections() -> [String] {
        SearchSectionOrder.sections(query: trimmedQuery,
                                    songTitles: results.songs.map(\.title),
                                    albumNames: results.albums.map(\.name),
                                    artistNames: results.artists.map(\.name),
                                    playlistNames: results.playlists.map(\.name))
    }
}

/// A search section's title, and its See All / Show Less on the right when it holds more
/// than it shows. Shared by the library's sections and Deezer's.
struct SearchSectionHeader: View {
    let title: LocalizedStringKey
    /// How many results the collapsed section leaves out; no button when none.
    let hidden: Int
    let isExpanded: Bool
    let toggle: () -> Void

    @Environment(\.appAccentColor) private var accentColor

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.auraTitle3.bold())
            Spacer(minLength: 12)
            if hidden > 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { toggle() }
                } label: {
                    Text(isExpanded ? "Show Less" : "See All")
                        .font(.subheadline.weight(.medium))
                        .auraForegroundColor(accentColor)
                        // A word is a small target: it reaches past its letters without
                        // making the header any taller than the ones without it.
                        .contentShape(Rectangle().inset(by: -12))
                }
                .auraButtonStyle(.plain)
                .auraAccessibilityHint(isExpanded ? Text("Shows the first results only") : Text("Shows \(hidden) more"))
            }
        }
        .auraForegroundColor(Color.primary)
        .scrollEnter()
        .auraListRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 4, trailing: 16))
    }
}
