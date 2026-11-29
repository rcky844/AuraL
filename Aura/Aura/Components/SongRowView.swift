import SwiftUI

struct SongRowView: View {
    let song: Song
    var showArt: Bool = true
    var showArtist: Bool = true
    var tappableArtist: Bool = false
    var showTrackNumber: Bool = false
    var disableSwipeActions: Bool = false
    var onTap: (() -> Void)?

    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.appAccentColor) private var accentColor
    @AuraStateObject private var downloadManager = DownloadManager.shared
    @State private var showFileInfo = false
    @State private var showAddToPlaylist = false
    @State private var showShareSheet = false
    @State private var showRadioExistsDialog = false
    @State private var existingRadioPlaylistId: String?
    @State private var existingRadioPlaylistName: String = ""

    var body: some View {
        HStack(spacing: 12) {
            if showTrackNumber {
                Text("\(song.track ?? 0)")
                    .font(.subheadline).auraForegroundColor(.secondary).frame(width: 24)
            }
            if showArt {
                CoverArtImage(coverArt: song.displayCoverArt, size: 50 * Pad.scale, cornerRadius: 6,
                              fallbackCoverArt: song.albumId,
                              placeholderName: song.title, placeholderKind: .song)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(song.title)
                        .font(.subheadline.weight(.medium))
                        .auraForegroundColor(player.currentSong?.id == song.id ? accentColor : .primary)
                        .lineLimit(1)
                    if song.isExplicit {
                        Text("E")
                            .font(.system(size: 9, weight: .bold))
                            .auraForegroundColor(.secondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                if showArtist {
                    if tappableArtist {
                        TappableArtistText(
                            artistString: song.artist ?? auraLocalized("Unknown Artist"),
                            primaryArtistId: song.artistId,
                            font: .caption,
                            foregroundStyle: Color.secondary,
                            tappableStyle: Color.secondary
                        )
                    } else {
                        Text(song.artist ?? auraLocalized("Unknown Artist"))
                            .font(.caption)
                            .auraForegroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer()
            SongDownloadBadge(songId: song.id, accentColor: accentColor)
            Text(song.durationFormatted).font(.caption).auraForegroundColor(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
        .auraAccessibilityElement(.combine)
        .auraAccessibilityLabel("\(song.title), \(song.artist ?? auraLocalized("Unknown Artist")), \(song.durationFormatted)")
        .auraAccessibilityValue(downloadAccessibilityValue)
        .auraAccessibilityHint("Double tap to play")
        .scrollEnter()
        // A plain List paints its rows `systemBackground`, pure black, below the page's
        // own canvas; clear, the row sits on whatever the page is.
        .listRowBackground(Color.clear)
        .modifier(SongRowSwipeModifier(song: song, player: player, disabled: disableSwipeActions))
        .contextMenu {
            Button { player.playNext(song) } label: {
                AuraLabel("Play Next", systemImage: "text.insert")
            }
            Button { player.addToQueue(song) } label: {
                AuraLabel("Add to Queue", systemImage: "text.append")
            }
            Divider()
            Button { toggleStar() } label: {
                AuraLabel(song.isStarred ? "Unfavorite" : "Favorite",
                      systemImage: song.isStarred ? "heart.slash" : "heart")
            }
            Button { showAddToPlaylist = true } label: {
                AuraLabel("Add to Playlist", systemImage: "text.badge.plus")
            }
            let isDownloaded = downloadManager.isDownloaded(song.id)
            let itemState = downloadManager.itemStates[song.id]
            let isInFlight = itemState == .downloading || itemState == .waiting
            Button {
                switch itemState {
                case .paused:
                    downloadManager.resumeDownload(song.id)
                case .cancelled, .failed:
                    downloadManager.retryDownload(song)
                default:
                    Task { await downloadManager.downloadSong(song) }
                }
            } label: {
                if isDownloaded {
                    AuraLabel("Downloaded", systemImage: "checkmark.circle.fill")
                } else if itemState == .downloading {
                    AuraLabel("Downloading…", systemImage: "arrow.down.circle")
                } else if itemState == .waiting {
                    AuraLabel("Queued…", systemImage: "clock")
                } else if itemState == .paused {
                    AuraLabel("Resume", systemImage: "play.circle")
                } else {
                    AuraLabel("Download", systemImage: "arrow.down.circle")
                }
            }
            .disabled(isDownloaded || isInFlight)
            Divider()
            Button { showShareSheet = true } label: {
                AuraLabel("Share", systemImage: "square.and.arrow.up")
            }
            Button { showFileInfo = true } label: {
                AuraLabel("File Info", systemImage: "info.circle")
            }
            Button {
                startRadioWithCheck()
            } label: {
                AuraLabel("Start Radio", systemImage: "antenna.radiowaves.left.and.right")
            }
            if let albumId = song.albumId {
                Divider()
                Button {
                    player.pendingAlbumId = albumId
                } label: {
                    AuraLabel("Go to Album", systemImage: "square.stack")
                }
            }
            if let artistId = song.artistId {
                Button {
                    player.pendingArtistId = artistId
                } label: {
                    AuraLabel("Go to Artist", systemImage: "person")
                }
            }
        }
        .auraConfirmationDialog("Radio already exists", isPresented: $showRadioExistsDialog) {
            if let savedId = existingRadioPlaylistId {
                Button("View Saved Playlist") {
                    player.pendingPlaylistId = savedId
                }
            } else {
                Button("View Existing Radio") {
                    player.pendingRadioOpen = true
                }
            }
            Button("Generate New Radio") {
                player.startRadioFromSong(song)
            }
            Button("Cancel", role: AuraButtonRole.cancel) { }
        } message: {
            Text("\"\(existingRadioPlaylistName)\" already exists. View it or generate a new one?")
        }
        .sheet(isPresented: $showFileInfo) {
            SongInfoSheet(song: song)
        }
        .sheet(isPresented: $showAddToPlaylist) {
            AddToPlaylistView(song: song)
        }
        .sheet(isPresented: $showShareSheet) {
            SongShareSheet(song: song)
        }
    }

    private func startRadioWithCheck() {
        let radioName = "Radio: \(song.title)"

        // Check in-memory radio first
        if player.radioPlaylistName == radioName && !player.radioPlaylistSongs.isEmpty {
            existingRadioPlaylistId = nil
            existingRadioPlaylistName = player.radioPlaylistName
            showRadioExistsDialog = true
            return
        }

        // Check server-side saved playlists
        Task {
            guard let server = ServerManager.shared.currentServer else {
                player.startRadioFromSong(song)
                return
            }
            do {
                let playlists = try await SubsonicClient.shared.getPlaylists(server: server)
                if let existing = playlists.first(where: { $0.name == radioName }) {
                    await MainActor.run {
                        existingRadioPlaylistId = existing.id
                        existingRadioPlaylistName = existing.name
                        showRadioExistsDialog = true
                    }
                } else {
                    await MainActor.run {
                        player.startRadioFromSong(song)
                    }
                }
            } catch {
                await MainActor.run {
                    player.startRadioFromSong(song)
                }
            }
        }
    }

    private var downloadAccessibilityValue: LocalizedStringKey {
        if downloadManager.isDownloaded(song.id) { return "Downloaded" }
        switch downloadManager.itemStates[song.id] {
        case .downloading: return "Downloading"
        case .waiting: return "Queued…"
        case .paused: return "Paused"
        default: return ""
        }
    }

    private func toggleStar() {
        guard let server = ServerManager.shared.currentServer else { return }
        Task {
            if song.isStarred {
                try? await SubsonicClient.shared.unstar(server: server, id: song.id)
            } else {
                try? await SubsonicClient.shared.star(server: server, id: song.id)
            }
        }
    }
}

private struct SongRowSwipeModifier: ViewModifier {
    let song: Song
    let player: AudioPlayer
    let disabled: Bool

    func body(content: Content) -> some View {
        if disabled {
            content
        } else {
            content
                .auraSwipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button { player.playNext(song) } label: {
                        Image(systemName: "text.insert")
                    }
                    .auraAccessibilityLabel("Play Next")
                    .auraTint(.blue)
                    Button { toggleStar() } label: {
                        Image(systemName: song.isStarred ? "heart.slash" : "heart")
                    }
                    .auraAccessibilityLabel(song.isStarred ? "Unfavorite" : "Favorite")
                    .auraTint(.green)
                }
                .auraSwipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button { player.addToQueue(song) } label: {
                        Image(systemName: "text.append")
                    }
                    .auraAccessibilityLabel("Add to Queue")
                    .auraTint(.orange)
                }
        }
    }

    private func toggleStar() {
        guard let server = ServerManager.shared.currentServer else { return }
        Task {
            if song.isStarred {
                try? await SubsonicClient.shared.unstar(server: server, id: song.id)
            } else {
                try? await SubsonicClient.shared.star(server: server, id: song.id)
            }
        }
    }
}

/// Inline per-song download status next to the duration: downloaded arrow, active progress
/// ring, queued dashed ring, or paused icon. Isolating progress reads inside `SongDownloadRing`
/// keeps non-downloading rows from re-rendering on every transfer progress tick.
private struct SongDownloadBadge: View {
    let songId: String
    let accentColor: Color
    @AuraScaledMetric(relativeTo: .auraCaption2) private var ringSize: CGFloat = 13

    private enum VisualState: Equatable {
        case downloaded, downloading, waiting, paused, none
    }

    private var state: VisualState {
        let dm = DownloadManager.shared
        if dm.isDownloaded(songId) { return .downloaded }
        switch dm.itemStates[songId] {
        case .downloading: return .downloading
        case .waiting: return .waiting
        case .paused: return .paused
        default: return .none
        }
    }

    var body: some View {
        Group {
            switch state {
            case .downloaded:
                Image(systemName: "arrow.down.circle.fill")
                    .font(.auraCaption2)
                    .auraForegroundColor(accentColor.opacity(0.6))
            case .downloading:
                SongDownloadRing(songId: songId, accentColor: accentColor, size: ringSize)
            case .waiting:
                Circle()
                    .stroke(.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [2, 2]))
                    .frame(width: ringSize, height: ringSize)
            case .paused:
                Image(systemName: "pause.circle")
                    .font(.auraCaption2)
                    .auraForegroundColor(.secondary)
            case .none:
                EmptyView()
            }
        }
        .auraAnimation(.default, value: state)
    }
}

private struct SongDownloadRing: View {
    let songId: String
    let accentColor: Color
    let size: CGFloat

    var body: some View {
        let progress = max(DownloadManager.shared.downloadProgress[songId] ?? 0, 0.05)
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.18), lineWidth: 1.8)
            Circle()
                .trim(from: 0, to: CGFloat(progress))
                .stroke(accentColor, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .auraAnimation(.linear(duration: 0.2), value: progress)
        }
        .frame(width: size, height: size)
    }
}
