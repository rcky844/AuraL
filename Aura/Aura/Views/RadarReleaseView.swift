import SwiftUI

/// A radar release opened like an album: every song Deezer lists for it, those the server has
/// marked and played from it, the rest playing their preview — and, in the sideload build, to
/// be had one by one or all at once.
struct RadarReleaseView: View {
    let release: RadarRelease

    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.appAccentColor) private var accentColor
    @AuraStateObject private var radarService = RadarService.shared
    @State private var tracks: [DeezerTrack]?
    @State private var unreachable = false
    @State private var tint: UIColor?
    /// The release's songs on the server, looked up in full once the page opens.
    @State private var held: [Song]?

    private var source: PlaybackSource { .mix(id: "radar", name: auraLocalized("Radar")) }
    /// The release in its own order: the server's copy of each song it has, the preview of
    /// the rest.
    private var songs: [Song] {
        tracks?.compactMap { librarySong(for: $0) ?? $0.previewSong(of: release) } ?? []
    }

    /// The release's songs the server has, wherever they're filed — a single that came out
    /// ahead of it, songs fetched one by one. The radar's few until the full look-up lands.
    private var onServer: [Song] { held ?? radarService.current?.inLibrary[release.id] ?? [] }

    private var canFetch: Bool {
        #if APPSTORE_BUILD
        return false
        #else
        return ReleaseFetcher.shared.isAvailable
        #endif
    }

    /// The server has every song of the release: there is nothing left to get.
    private var isWhole: Bool {
        guard let tracks, !tracks.isEmpty else { return false }
        return tracks.allSatisfy { librarySong(for: $0) != nil }
    }

    var body: some View {
        List {
            header
                .auraListRowSeparator(.hidden)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

            if let tracks {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                    RadarTrackRow(track: track, number: track.track_position ?? index + 1, release: release,
                                  librarySong: librarySong(for: track), canFetch: canFetch) {
                        play(track)
                    }
                    .listRowInsets(EdgeInsets(top: AppSettings.shared.listDensity.verticalPadding, leading: 16,
                                              bottom: AppSettings.shared.listDensity.verticalPadding, trailing: 16))
                    .listRowBackground(Color.clear)
                }
                // Closes the list as it does an album's.
                ListSummaryRow(text: meta)
            } else if unreachable {
                auraContentUnavailable {
                    AuraLabel("Deezer couldn't be reached", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("Pull down to try again.")
                }
                .auraListRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                SkeletonSongList(count: 6, showsArt: false)
                    .listRowInsets(EdgeInsets(top: AppSettings.shared.listDensity.verticalPadding, leading: 16,
                                              bottom: AppSettings.shared.listDensity.verticalPadding, trailing: 16))
            }

            ListEndSpacer()
                .auraListRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .auraScrollContentBackgroundHidden()
        .background(TintedCanvas(tint: tint))
        .auraScrollIndicatorsHidden()
        .auraNavigationTitle("")
        .auraNavigationBarTitleDisplayMode(.inline)
        .auraToolbar {
            if #available(iOS 14.0, *) {
                AuraToolbarItem(placement: .auraTopBarTrailing) {
                AuraMenu {
                    if let link = release.link.flatMap(URL.init(string:)) {
                        Button { auraOpen(link) } label: { AuraLabel("Open in Deezer", systemImage: "arrow.up.right") }
                    }
                    if let artistId = release.artist.libraryId {
                        Button { player.pendingArtistId = artistId } label: {
                            AuraLabel("Go to Artist", systemImage: "person")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .auraTint(.primary)
                .auraAccessibilityLabel("More")
            }
            }
        }
        .auraRefreshable { await load() }
        .auraTask { await load() }
        .auraTask {
            guard let cover = release.largeCover else { return }
            if tint == nil { tint = PageTint.cached(cover) }
            tint = await PageTint.load(cover)
        }
    }

    // MARK: Header

    private var header: some View {
        DetailHeader {
            CoverArtImage(coverArt: release.largeCover, size: 220, cornerRadius: 12, placeholderName: release.title)
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
        } titles: { wide in
            Text(release.title)
                .font(wide ? .title.bold() : .auraTitle2.bold())
            if let artistId = release.artist.libraryId {
                Button { player.pendingArtistId = artistId } label: {
                    Text(release.byline)
                        .font(.subheadline.weight(.semibold))
                        .auraForegroundColor(accentColor)
                }
                .auraButtonStyle(.borderless)
            } else {
                Text(release.byline)
                    .font(.subheadline.weight(.semibold))
                    .auraForegroundColor(.secondary)
            }
        } controls: {
            HStack(spacing: 12) {
                Button { play(nil) } label: {
                    AuraLabel("Play", systemImage: "play.fill")
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(accentColor).auraForegroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .auraButtonStyle(.borderless)
                .disabled(songs.isEmpty)

                if canFetch && !isWhole {
                    getAllButton
                } else {
                    Button { player.playShuffled(songs, source: source) } label: {
                        AuraLabel("Shuffle", systemImage: "shuffle")
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 11)
                            .background(Color.primary.opacity(0.08)).auraForegroundColor(.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .auraButtonStyle(.borderless)
                    .disabled(songs.isEmpty)
                }
            }
        }
        .padding(.top, 12)
        .padding(.bottom, DetailListLayout.gap)
        .frame(maxWidth: .infinity)
    }

    /// "Single · 25 Sept 2026 · 12 songs · 41 min"
    private var meta: String {
        var parts = [release.typeLabel]
        if let date = release.releaseDate { parts.append(date.auraFormattedAbbreviatedDate()) }
        if let tracks {
            parts.append(auraLocalized("\(tracks.count) songs"))
            let seconds = tracks.compactMap(\.duration).reduce(0, +)
            if seconds > 0 { parts.append(auraLocalized("\(max(1, seconds / 60)) min")) }
        }
        return parts.joined(separator: " · ")
    }

    /// The whole release in one tap, and how far along it is.
    @ViewBuilder
    private var getAllButton: some View {
        #if !APPSTORE_BUILD
        let fetch = ReleaseFetcher.shared.fetch(for: release.id)
        let failed = fetch?.stage == .failed
        Button { ReleaseFetcher.shared.get(release) } label: {
            AuraLabel(getAllTitle(fetch), systemImage: getAllIcon(fetch))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity).padding(.vertical, 11)
                .background(Color.primary.opacity(0.08))
                .auraForegroundColor(failed ? Color.orange : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .auraButtonStyle(.borderless)
        .disabled(fetch.map { $0.isActive || $0.stage == .ready } ?? false)
        #endif
    }

    #if !APPSTORE_BUILD
    private func getAllTitle(_ fetch: ReleaseFetch?) -> String {
        switch fetch?.stage {
        case nil: return auraLocalized("Get \(release.typeLabel)")
        case .failed?: return auraLocalized("Try Again")
        case .ready?: return auraLocalized("In Your Library")
        case .downloading? where fetch!.progress > 0:
            return "\(fetch!.headline) · \(fetch!.progress.auraFormattedPercent())"
        default: return fetch!.headline
        }
    }

    private func getAllIcon(_ fetch: ReleaseFetch?) -> String {
        switch fetch?.stage {
        case nil: return "arrow.down.circle"
        case .failed?: return "arrow.clockwise"
        case .ready?: return "checkmark.circle.fill"
        default: return "arrow.down.circle.dotted"
        }
    }
    #endif

    // MARK: Playing

    private func librarySong(for track: DeezerTrack) -> Song? {
        onServer.first { RadarRules.sameTitle($0.title, track.title) }
    }

    /// From the top, or from one song, through the release in its own order — the server's
    /// copies and the previews of the rest — then on into the rest of the radar, as its
    /// playlist would.
    private func play(_ track: DeezerTrack?) {
        let songs = songs
        let song: Song?
        if let track {
            let id = librarySong(for: track)?.id ?? "deezer-\(track.id)"
            song = songs.first { $0.id == id }
        } else {
            song = songs.first
        }
        guard let song else {
            ToastManager.shared.show(track == nil ? auraLocalized("No previews for this release")
                                                  : auraLocalized("No preview for this song"),
                                     icon: "speaker.slash")
            return
        }
        start(song, of: songs)
    }

    private func start(_ song: Song, of songs: [Song]) {
        let queue = radarService.queue(playing: songs, of: release)
        let index = queue.firstIndex { $0.id == song.id } ?? 0
        player.playSong(song, fromQueue: queue, startIndex: index, source: source)
    }

    private func load() async {
        // The list already held shows at once, however old; the fresh one replaces it.
        if tracks == nil, let kept = radarService.trackLists[release.id] { tracks = kept.tracks }
        let loaded = await radarService.tracks(of: release)
        if let loaded { tracks = loaded }
        unreachable = loaded == nil && tracks == nil
        held = await radarService.held(release)
    }
}

/// One song of a radar release: its number, title and length — its preview on a tap, and
/// what the sideload build can do to get it.
private struct RadarTrackRow: View {
    let track: DeezerTrack
    let number: Int
    let release: RadarRelease
    let librarySong: Song?
    let canFetch: Bool
    let play: () -> Void

    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.appAccentColor) private var accentColor
    @State private var showAddToPlaylist = false
    @State private var showShare = false

    private var isCurrent: Bool {
        guard let current = player.currentSong?.id else { return false }
        return current == "deezer-\(track.id)" || current == librarySong?.id
    }

    /// What the queue gets: the server's copy, or the preview.
    private var song: Song? { librarySong ?? track.previewSong(of: release) }

    private var subtitle: String {
        var parts: [String] = []
        if let name = track.artist?.name, !release.isBy(name) { parts.append(name) }
        if let seconds = track.duration, seconds > 0 {
            parts.append(auraDurationText(seconds: seconds))
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(number)")
                .font(.subheadline.auraMonospacedDigit())
                .auraForegroundColor(isCurrent ? accentColor : Color.secondary)
                .frame(minWidth: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.subheadline.weight(.medium))
                    .auraForegroundColor(isCurrent ? accentColor : Color.primary)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .auraForegroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing
                .frame(width: 32)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: play)
        .opacity(track.previewURL == nil && librarySong == nil ? 0.5 : 1)
        .auraSwipeActions(edge: .leading, allowsFullSwipe: true) {
            if let song {
                Button { player.addToQueue(song) } label: { Image(systemName: "text.append") }
                    .auraAccessibilityLabel("Add to Queue").auraTint(.orange)
            }
        }
        .auraSwipeActions(edge: .trailing, allowsFullSwipe: true) {
            if let song {
                Button { player.playNext(song) } label: { Image(systemName: "text.insert") }
                    .auraAccessibilityLabel("Play Next").auraTint(.blue)
            }
            #if !APPSTORE_BUILD
            if canFetch && librarySong == nil {
                Button { ReleaseFetcher.shared.get(release, track: SoulseekPick.Track(track)) } label: {
                    Image(systemName: "arrow.down.circle")
                }
                .auraAccessibilityLabel("Get This Song").auraTint(accentColor)
            }
            #endif
        }
        // The library's song menu, in its order; a preview keeps what a preview can do.
        .contextMenu {
            if let song {
                Button { player.playNext(song) } label: { AuraLabel("Play Next", systemImage: "text.insert") }
                Button { player.addToQueue(song) } label: { AuraLabel("Add to Queue", systemImage: "text.append") }
                Divider()
            }
            Button(action: play) {
                AuraLabel(librarySong == nil ? "Play Preview" : "Play", systemImage: "play.circle")
            }
            if let librarySong {
                Button { showAddToPlaylist = true } label: {
                    AuraLabel("Add to Playlist", systemImage: "text.badge.plus")
                }
                Divider()
                Button { showShare = true } label: { AuraLabel("Share", systemImage: "square.and.arrow.up") }
                Button { player.startRadioFromSong(librarySong) } label: {
                    AuraLabel("Start Radio", systemImage: "antenna.radiowaves.left.and.right")
                }
                if let albumId = librarySong.albumId {
                    Divider()
                    Button { player.pendingAlbumId = albumId } label: {
                        AuraLabel("Go to Album", systemImage: "square.stack")
                    }
                }
            }
            if let artistId = librarySong?.artistId ?? release.artist.libraryId {
                Button { player.pendingArtistId = artistId } label: { AuraLabel("Go to Artist", systemImage: "person") }
            }
            #if !APPSTORE_BUILD
            if canFetch && librarySong == nil {
                Button { ReleaseFetcher.shared.get(release, track: SoulseekPick.Track(track)) } label: {
                    AuraLabel("Get This Song", systemImage: "arrow.down.circle")
                }
            }
            #endif
        }
        .auraAccessibilityElement(.combine)
        .sheet(isPresented: $showAddToPlaylist) {
            if let librarySong { AddToPlaylistView(song: librarySong) }
        }
        .sheet(isPresented: $showShare) {
            if let librarySong { SongShareSheet(song: librarySong) }
        }
        .auraAccessibilityLabel("\(number). \(track.title)")
        .auraAccessibilityHint(librarySong == nil ? "Plays its preview" : "Plays it from your library")
        .auraAccessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var trailing: some View {
        if librarySong != nil {
            Image(systemName: "checkmark.circle.fill")
                .font(.auraTitle3)
                .auraForegroundColor(accentColor)
                .auraAccessibilityLabel("In your library")
        } else if canFetch {
            #if !APPSTORE_BUILD
            getControl
            #endif
        }
    }

    #if !APPSTORE_BUILD
    private var getControl: some View {
        SongGetControl(release: release, track: SoulseekPick.Track(track))
    }
    #endif
}

#if !APPSTORE_BUILD
/// A song's Get button, then how far along it is: its own fetch — or its whole release's,
/// which covers it.
struct SongGetControl: View {
    let release: RadarRelease
    let track: SoulseekPick.Track

    @Environment(\.appAccentColor) private var accentColor

    var body: some View {
        let fetcher = ReleaseFetcher.shared
        let own = fetcher.fetch(for: ReleaseFetch.id(release.id, track: track.id))
        let whole = fetcher.fetch(for: release.id)
        // An album being completed: its fetch covers the song when the song is among those missing.
        let rest = fetcher.fetch(for: ReleaseFetch.restId(release.id)).flatMap { $0.missing?.contains(track) == true ? $0 : nil }
        let shown = [whole, rest].compactMap { $0 }.first { $0.stage != .failed } ?? own
        switch shown?.stage {
        case .searching?, .downloading?, .importing?:
            FetchRing(fetch: shown!)
        case .ready?:
            Image(systemName: "checkmark.circle.fill")
                .font(.auraTitle3)
                .auraForegroundColor(accentColor)
                .auraAccessibilityLabel("In your library")
        default:
            Button { fetcher.get(release, track: track) } label: {
                Image(systemName: own?.stage == .failed ? "arrow.clockwise.circle" : "arrow.down.circle")
                    .font(.auraTitle3)
                    .auraForegroundColor(own?.stage == .failed ? Color.orange : Color.secondary)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .auraButtonStyle(.borderless)
            .auraAccessibilityLabel("Get This Song")
        }
    }
}
#endif
