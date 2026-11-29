import SwiftUI
import PhotosUI
import UIKit

struct PlaylistDetailView: View {
    let playlistId: String

    @EnvironmentObject private var serverManager: ServerManager
    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.appAccentColor) private var accentColor
    @State private var playlist: PlaylistWithSongs?
    @State private var isLoading = true
    @State private var showEditSheet = false
    @State private var showCoverPicker = false
    @State private var pendingRemoval: (song: Song, index: Int)?
    @State private var undoTask: Task<Void, Never>?
    @State private var isStarred = false
    @State private var showDownloadConfirm = false
    @State private var showDuplicatesConfirm = false
    @State private var coverArtRefreshId = UUID()
    @State private var showAddSongs = false
    @State private var suggestions: [Song] = []
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var wide: Bool { horizontalSizeClass == .regular }
    @ViewBuilder
    private func headerLayout<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if wide {
            HStack(alignment: .bottom, spacing: 24, content: content)
        } else {
            VStack(spacing: 16, content: content)
        }
    }

    var body: some View {
        Group {
            if let playlist = playlist {
                List {
                    // Header. On an iPhone Duo's wide screen the cover stands at the left and
                    // the name and buttons sit beside it, at its foot, as on an album page.
                    headerLayout {
                        // Cover + name sit at the top; the song list follows directly
                        // below the buttons rather than being pushed to mid-screen.
                        headerCover
                        .frame(width: 200, height: 200)
                        .coverMenu(cornerRadius: 12, actions: [
                            CoverMenuAction(title: auraLocalized("Change Cover Art"), systemImage: "photo") {
                                showCoverPicker = true
                            },
                            CoverMenuAction(title: auraLocalized("Save Cover Art"), systemImage: "square.and.arrow.down") {
                                if let period = WrappedCovers.period(for: playlistId) {
                                    CoverArtSaver.save(rendering: GeneratedCoverView(nature: .retrospective(period.coverLabel),
                                                                                     size: 400, cornerRadius: 0))
                                } else {
                                    CoverArtSaver.save(coverArt: playlist.coverArt)
                                }
                            },
                            CoverMenuAction(title: auraLocalized("Remove Cover Art"), systemImage: "trash",
                                            isDestructive: true) {
                                Task { await removePlaylistCoverArt() }
                            },
                        ])

                        VStack(alignment: wide ? .leading : .center, spacing: 16) {
                        VStack(alignment: wide ? .leading : .center, spacing: 4) {
                            Text(playlist.name)
                                .font(wide ? .title.bold() : .auraTitle2.bold())
                                .multilineTextAlignment(wide ? .leading : .center)
                                .lineLimit(2)
                                .padding(.horizontal, wide ? 0 : 24)

                            // Show the description in place of the author when one is set.
                            if let comment = playlist.comment,
                               !comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(comment)
                                    .font(.subheadline)
                                    .auraForegroundColor(.secondary)
                                    .multilineTextAlignment(wide ? .leading : .center)
                                    .padding(.horizontal, wide ? 0 : 24)
                            } else if let owner = playlist.owner {
                                Text(owner).font(.subheadline).auraForegroundColor(.secondary)
                            }
                        }

                        HStack(spacing: 12) {
                            Button {
                                if let songs = playlist.entry, !songs.isEmpty {
                                    player.playSong(songs[0], fromQueue: songs, source: .playlist(id: playlistId, name: playlist.name))
                                }
                            } label: {
                                AuraLabel("Play", systemImage: "play.fill")
                                    .lineLimit(1).minimumScaleFactor(0.8)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                                    .background(accentColor).auraForegroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .auraButtonStyle(.borderless)
                            Button {
                                if let songs = playlist.entry, !songs.isEmpty {
                                    player.playShuffled(songs, source: .playlist(id: playlistId, name: playlist.name))
                                }
                            } label: {
                                AuraLabel("Shuffle", systemImage: "shuffle")
                                    .lineLimit(1).minimumScaleFactor(0.8)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                                    .background(Color.primary.opacity(0.08)).auraForegroundColor(.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .auraButtonStyle(.borderless)
                        }
                        .frame(maxWidth: wide ? 360 : nil)
                        .padding(.horizontal, wide ? 0 : 16)
                        }
                        .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
                    }
                    .padding(.horizontal, wide ? 16 : 0)
                    .padding(.top, 12)
                    .padding(.bottom, DetailListLayout.gap)
                    .frame(maxWidth: .infinity)
                    .auraListRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    if let songs = playlist.entry {
                        ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
                            SongRowView(song: song, tappableArtist: false, disableSwipeActions: true) {
                                player.playSong(song, fromQueue: songs, startIndex: index, source: .playlist(id: playlistId, name: playlist.name))
                            }
                            .auraSwipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: AuraButtonRole.destructive) {
                                    removeSong(song: song, at: index)
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .auraAccessibilityLabel("Remove")
                                Button { player.playNext(song) } label: {
                                    Image(systemName: "text.insert")
                                }
                                .auraAccessibilityLabel("Play Next")
                                .auraTint(.blue)
                            }
                            .auraSwipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button { player.addToQueue(song) } label: {
                                    Image(systemName: "text.append")
                                }
                                .auraAccessibilityLabel("Add to Queue")
                                .auraTint(.orange)
                            }
                            .listRowInsets(EdgeInsets(top: AppSettings.shared.listDensity.verticalPadding,
                                                      leading: 16,
                                                      bottom: AppSettings.shared.listDensity.verticalPadding,
                                                      trailing: 16))
                        }
                        // Closes the list as it does an album's.
                        if !songs.isEmpty {
                            ListSummaryRow(text: Self.summary(of: songs))
                        }
                    }
                    if playlist.entry?.isEmpty ?? true {
                        emptyPlaylistPrompt
                            .auraListRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                    if !suggestions.isEmpty {
                        suggestionsSection
                    }

                    ListEndSpacer()
                        .auraListRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .auraScrollContentBackgroundHidden()
                .background(ArtworkCanvas(coverArt: playlist.coverArt))
                .auraScrollIndicatorsHidden()
            } else if isLoading {
                List {
                    SkeletonPlaylistHeader()
                        .auraListRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)

                    ForEach(0..<10, id: \.self) { _ in
                        SkeletonSongRow()
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
                .auraScrollContentBackgroundHidden()
                .background(Color.themeBg)
                .auraScrollIndicatorsHidden()
            } else {
                loadFailedView
            }
        }
        .auraNavigationBarTitleDisplayMode(.inline)
        .auraToolbar {
            if #available(iOS 14.0, *) {
                AuraToolbarItem(placement: .auraTopBarTrailing) {
                AuraMenu {
                    Button { togglePlaylistStar() } label: {
                        AuraLabel(isStarred ? "Unpin" : "Pin", systemImage: isStarred ? "pin.slash" : "pin")
                    }
                    Button {
                        if let songs = playlist?.entry { player.playNext(songs, name: playlist?.name ?? "") }
                    } label: {
                        AuraLabel("Play Next", systemImage: "text.insert")
                    }
                    Button {
                        if let songs = playlist?.entry, !songs.isEmpty {
                            var shuffled = songs; shuffled.shuffle()
                            player.addToQueue(shuffled)
                        }
                    } label: {
                        AuraLabel("Add to Queue", systemImage: "text.append")
                    }
                    downloadMenuButton
                    Toggle(isOn: Binding(
                        get: { DownloadManager.shared.keptPlaylistIds.contains(playlistId) },
                        set: { DownloadManager.shared.setKeepDownloaded(playlistId, $0) }
                    )) {
                        AuraLabel("Keep Downloaded", systemImage: "arrow.down.circle.dotted")
                    }
                    Divider()
                    Button { showAddSongs = true } label: {
                        AuraLabel("Add Songs", systemImage: "plus")
                    }
                    Button { showEditSheet = true } label: {
                        AuraLabel("Modify", systemImage: "pencil")
                    }
                    if !duplicateIndexes.isEmpty {
                        Button(role: AuraButtonRole.destructive) { showDuplicatesConfirm = true } label: {
                            AuraLabel("Remove Duplicates", systemImage: "square.on.square.dashed")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                }
                // In the back button's colour, not the accent: the pair frames the page.
                .auraTint(.primary)
            }
            }
        }
        .auraSettleTopBar()
        .auraConfirmationDialog("Download Playlist?", isPresented: $showDownloadConfirm, titleVisibility: .visible) {
            Button("Download All Songs") {
                if let songs = playlist?.entry, !songs.isEmpty {
                    Task { await DownloadManager.shared.downloadAlbum(songs, groupId: playlistId, name: playlist?.name) }
                }
            }
            Button("Cancel", role: AuraButtonRole.cancel) {}
        } message: {
            Text("Download all \(playlist?.entry?.count ?? 0) songs in this playlist?")
        }
        .auraConfirmationDialog("Remove Duplicates?", isPresented: $showDuplicatesConfirm, titleVisibility: .visible) {
            Button("Remove Duplicates", role: AuraButtonRole.destructive) { removeDuplicates() }
            Button("Cancel", role: AuraButtonRole.cancel) {}
        } message: {
            Text("The first copy of each song stays. Copies to remove: \(duplicateIndexes.count)")
        }
        .auraTask {
            isStarred = AppSettings.shared.isPinned(playlistId)
            await loadPlaylist()
        }
        // Edits made here are what a reopen shows first.
        .onDisappear { if let playlist { Self.shown[playlistId] = (playlist, suggestions) } }
        .sheet(isPresented: $showAddSongs) {
            AddSongsSheet(playlistSongs: playlist?.entry ?? []) { song in
                await add(song)
            }
        }
        .sheet(isPresented: $showEditSheet) {
            if let pl = playlist {
                PlaylistEditView(playlistId: pl.id, currentName: pl.name, currentComment: pl.comment ?? "", coverArt: pl.coverArt) {
                    await loadPlaylist()
                }
            }
        }
        .auraCoverPhotoPicker(isPresented: $showCoverPicker) { data in
            handlePhotoPicked(data)
        }
    }

    /// The Download entry for the playlist menu — reflects the three group states.
    @ViewBuilder private var downloadMenuButton: some View {
        if DownloadManager.shared.isGroupDownloading(playlistId) {
            Button(role: AuraButtonRole.destructive) {
                DownloadManager.shared.cancelGroupDownload(playlistId)
            } label: {
                AuraLabel("Cancel Download", systemImage: "xmark.circle")
            }
        } else if let songs = playlist?.entry, !songs.isEmpty, DownloadManager.shared.allDownloaded(songs.map { $0.id }) {
            Button {} label: {
                AuraLabel("Downloaded", systemImage: "checkmark.circle.fill")
            }
            .disabled(true)
        } else {
            Button {
                showDownloadConfirm = true
            } label: {
                AuraLabel("Download", systemImage: "arrow.down.circle")
            }
        }
    }

    /// "12 songs · 48 min".
    private static func summary(of songs: [Song]) -> String {
        let seconds = songs.compactMap(\.duration).reduce(0, +)
        let count = songs.count == 1 ? auraLocalized("1 song") : auraLocalized("\(songs.count) songs")
        guard seconds > 0 else { return count }
        let length = auraDurationUnits(seconds: max(seconds, 60))
        return "\(count) · \(length)"
    }

    private func removeSong(song: Song, at index: Int) {
        // A removal still in its undo window goes to the server now: the new one's task
        // replaces its task, and it used to be dropped, coming back on the next load.
        let earlier = pendingRemoval
        // Optimistically remove from local list
        pendingRemoval = (song: song, index: index)
        playlist?.entry?.remove(at: index)
        if let count = playlist?.songCount { playlist?.songCount = count - 1 }
        ToastManager.shared.show(auraLocalized("Removed \"\(song.title)\""), icon: "minus.circle.fill",
                                 duration: 4, action: (auraLocalized("Undo"), undoRemoval))

        undoTask?.cancel()
        undoTask = Task {
            // ponytail: removals faster than the server answers can still race; a queue if that shows up.
            if let earlier {
                try? await PlaylistEditQueue.shared.remove([earlier.song.id], at: [earlier.index], from: playlistId)
            }
            try? await Task.auraSleep(seconds: 4)
            guard !Task.isCancelled else { return }
            // Commit removal to server
            await commitRemoval(song, at: index)
        }
    }

    /// Every copy after a song's first, by position.
    private var duplicateIndexes: [Int] {
        let songs = playlist?.entry ?? []
        var seen = Set<String>()
        return songs.indices.filter { !seen.insert(songs[$0].id).inserted }
    }

    private func removeDuplicates() {
        Task {
            // A removal still in its undo window goes first, so the server's positions match ours.
            if let removal = pendingRemoval {
                undoTask?.cancel()
                await commitRemoval(removal.song, at: removal.index)
            }
            let copies = duplicateIndexes
            guard !copies.isEmpty, let songs = playlist?.entry, let server = serverManager.currentServer else { return }
            do {
                try await SubsonicClient.shared.removeSongsFromPlaylist(server: server, playlistId: playlistId, songIndexes: copies)
                let removed = Set(copies)
                playlist?.entry = songs.indices.filter { !removed.contains($0) }.map { songs[$0] }
                if let count = playlist?.songCount { playlist?.songCount = count - copies.count }
                ToastManager.shared.show(auraLocalized("Copies removed: \(copies.count)"), icon: "checkmark")
            } catch {
                ToastManager.shared.show(auraLocalized("Couldn't remove the duplicates"), icon: "exclamationmark.triangle")
                await loadPlaylist()
            }
        }
    }

    private func undoRemoval() {
        undoTask?.cancel()
        guard let removal = pendingRemoval else { return }
        // Re-insert the song at its original position
        let insertIndex = min(removal.index, playlist?.entry?.count ?? 0)
        playlist?.entry?.insert(removal.song, at: insertIndex)
        if let count = playlist?.songCount { playlist?.songCount = count + 1 }
        pendingRemoval = nil
    }

    private func commitRemoval(_ song: Song, at songIndex: Int) async {
        do {
            // Out of reach, the removal waits in the queue, by song rather than by row.
            try await PlaylistEditQueue.shared.remove([song.id], at: [songIndex], from: playlistId)
        } catch {
            // If server fails, reload to get correct state
            await loadPlaylist()
        }
        await MainActor.run { pendingRemoval = nil }
    }

    /// Shown when the playlist couldn't be loaded (e.g. the server is
    /// unreachable) so navigating in never leaves a blank screen.
    private var loadFailedView: some View {
        auraContentUnavailable {
            AuraLabel("Couldn't load playlist",
                  systemImage: serverManager.hasNetwork ? "exclamationmark.icloud" : "wifi.slash")
        } description: {
            Text("Check your connection or server, then try again.")
        } actions: {
            Button("Retry") {
                Task { await loadPlaylist() }
            }
            .auraButtonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.themeBg)
    }

    /// What this session last showed of each playlist, suggestions included, so a reopened
    /// one comes back whole at once while the server is asked again.
    @MainActor private static var shown: [String: (playlist: PlaylistWithSongs, suggestions: [Song])] = [:]

    private func loadPlaylist() async {
        // The copy saved for offline shows at once, so a slow mobile network only delays the
        // refresh, not the page.
        await MainActor.run {
            if playlist == nil, let last = Self.shown[playlistId] {
                playlist = last.playlist
                suggestions = last.suggestions
            }
            if playlist == nil,
               let saved = OfflinePlaylistsStore.shared.playlists.first(where: { $0.id == playlistId }) {
                playlist = PlaylistWithSongs(id: saved.id, name: saved.name, songCount: saved.songCount,
                                             duration: saved.songs.compactMap(\.duration).reduce(0, +),
                                             coverArt: saved.coverArt, owner: nil, entry: saved.songs,
                                             comment: saved.comment, public: nil)
            }
            isLoading = playlist == nil
        }
        guard let server = serverManager.currentServer else {
            await MainActor.run { isLoading = false }
            return
        }
        do {
            let result = try await SubsonicClient.shared.getPlaylist(server: server, id: playlistId)
            await MainActor.run {
                playlist = result
                isLoading = false
                coverArtRefreshId = UUID()
            }
            // Warm song thumbnails so rows don't pop in while scrolling.
            // Capped: huge playlists shouldn't trigger hundreds of fetches at once.
            await MainActor.run { Self.shown[playlistId] = (result, suggestions) }
            if suggestions.isEmpty {
                let picked = await PlaylistSuggester.suggest(server: server, for: result.entry ?? [])
                await MainActor.run {
                    withAnimation { suggestions = picked }
                    Self.shown[playlistId] = (result, picked)
                }
            }
            let thumbIds = (result.entry ?? []).prefix(300).compactMap(\.displayCoverArt)
            ArtworkCache.shared.prefetch(coverArtIds: Array(thumbIds), pointSize: 50)
        } catch {
            AppLogger.shared.log("❌ Playlist load error: \(error.localizedDescription)")
            await MainActor.run { isLoading = false }
        }
    }

    /// An empty playlist says so and offers the way to fill it.
    private var emptyPlaylistPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .auraForegroundColor(Color.auraTertiary)
            Text("This playlist is empty")
                .font(.headline)
            Text("Add songs here, or from any song's menu with Add to Playlist.")
                .font(.subheadline)
                .auraForegroundColor(.secondary)
                .multilineTextAlignment(.center)
            Button { showAddSongs = true } label: {
                AuraLabel("Add Songs", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .auraBackground(accentColor.opacity(0.15), in: Capsule())
                    .auraForegroundColor(accentColor)
            }
            .auraButtonStyle(.borderless)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 32)
    }

    @ViewBuilder
    private var suggestionsSection: some View {
        HStack {
            Text("Suggestions").font(.auraTitle3.bold()).scrollEnter()
            Spacer()
            Button {
                Task {
                    guard let server = serverManager.currentServer else { return }
                    let picked = await PlaylistSuggester.suggest(server: server, for: playlist?.entry ?? [])
                    withAnimation { suggestions = picked }
                }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .auraButtonStyle(.borderless)
            .auraAccessibilityLabel("Refresh Suggestions")
        }
        .padding(.top, 24)
        .auraListRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        ForEach(suggestions) { song in
            HStack(spacing: 8) {
                SongRowView(song: song, disableSwipeActions: true) {
                    player.playSong(song, fromQueue: [song])
                }
                Button { Task { await add(song) } } label: {
                    Image(systemName: "plus.circle")
                        .font(.auraTitle3)
                        .auraForegroundColor(accentColor)
                        .frame(width: 44, height: 44)
                }
                .auraButtonStyle(.borderless)
                .auraAccessibilityLabel("Add to Playlist")
            }
            .listRowInsets(EdgeInsets(top: AppSettings.shared.listDensity.verticalPadding, leading: 16,
                                      bottom: AppSettings.shared.listDensity.verticalPadding, trailing: 8))
            .listRowBackground(Color.clear)
        }
    }

    private func add(_ song: Song) async {
        do {
            let sent = try await PlaylistEditQueue.shared.add([song], to: playlistId)
            await MainActor.run { withAnimation { suggestions.removeAll { $0.id == song.id } } }
            if sent {
                await loadPlaylist()
            } else {
                // Kept for later, it shows here as it does in the saved copy.
                playlist?.entry?.append(song)
                if let count = playlist?.songCount { playlist?.songCount = count + 1 }
            }
        } catch {
            ToastManager.shared.show(auraLocalized("Couldn't add the song"), icon: "exclamationmark.triangle")
        }
    }

    private func togglePlaylistStar() {
        // Playlist starring is visual-only (Subsonic doesn't support starring playlists)
        // We use it as a local favourite indicator
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            isStarred.toggle()
        }
        // Persist via pinning
        AppSettings.shared.togglePin(playlistId: playlistId)
    }

    @State private var isProcessingPhoto = false

    private func handlePhotoPicked(_ data: Data) {
        guard !isProcessingPhoto else { return }
        isProcessingPhoto = true
        AppLogger.shared.log("📷 Got data: \(data.count) bytes, processing...")
        Task.detached(priority: .userInitiated) {
            guard let processed = Self.processPickedImageSync(data: data) else {
                AppLogger.shared.log("📷 Image processing failed")
                await MainActor.run { isProcessingPhoto = false }
                return
            }
            AppLogger.shared.log("📷 Done: \(Int(processed.size.width))x\(Int(processed.size.height)), uploading directly")
            // Upload directly — no crop step (crop was causing freezes)
            if let jpegData = processed.jpegData(compressionQuality: 0.9) {
                await uploadPlaylistCoverArt(data: jpegData)
            }
            await MainActor.run { isProcessingPhoto = false }
        }
    }

    /// Normalize orientation, center-crop to square, and downscale.
    private static func processPickedImageSync(data: Data) -> UIImage? {
        guard let uiImage = UIImage(data: data) else { return nil }
        var image = uiImage

        // Normalize EXIF orientation
        if image.imageOrientation != .up {
            let renderer = UIGraphicsImageRenderer(size: image.size)
            image = renderer.image { _ in image.draw(at: .zero) }
        }

        // Center-crop to square
        let side = min(image.size.width, image.size.height)
        let x = (image.size.width - side) / 2
        let y = (image.size.height - side) / 2
        if let cgImage = image.cgImage?.cropping(to: CGRect(x: x * image.scale, y: y * image.scale, width: side * image.scale, height: side * image.scale)) {
            image = UIImage(cgImage: cgImage)
        }

        // Downscale to max 1200px for cover art
        let maxDim: CGFloat = 1200
        if max(image.size.width, image.size.height) > maxDim {
            let s = maxDim / max(image.size.width, image.size.height)
            let newSize = CGSize(width: image.size.width * s, height: image.size.height * s)
            let r = UIGraphicsImageRenderer(size: newSize)
            image = r.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
        }

        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return image.preparingForDisplay() ?? image
        }
        return image
    }

    /// Pulled out of the header: inlined, the surrounding expression stopped
    /// type-checking in reasonable time.
    @ViewBuilder private var headerCover: some View {
        ZStack {
            PlaylistCoverView(playlistId: playlistId, coverArt: playlist?.coverArt, size: 200 * Pad.scale, cornerRadius: 12,
                              placeholderName: playlist?.name)
                .id(coverArtRefreshId)
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)

            if isProcessingPhoto {
                RoundedRectangle(cornerRadius: 12)
                    .auraFill(AuraMaterial.ultraThin)
                    .frame(width: 200, height: 200)
                AuraProgressView()
                    .scaleEffect(1.5)
                    .auraTint(.primary)
            }
        }
    }

    private func uploadPlaylistCoverArt(data: Data) async {
        guard let server = serverManager.currentServer,
              await PlaylistCovers.upload(data, playlistId: playlistId, server: server) else { return }
        // The cached picture would otherwise keep showing.
        if let coverArt = playlist?.coverArt {
            ArtworkCache.shared.removeImages(forCoverArt: coverArt)
        }
        await loadPlaylist()
        coverArtRefreshId = UUID()
    }

    /// Remove a custom playlist cover via the Navidrome native API (reverts to the
    /// auto-generated cover built from the playlist's songs).
    private func removePlaylistCoverArt() async {
        guard let server = serverManager.currentServer else { return }
        guard await PlaylistCovers.remove(playlistId: playlistId, server: server) else {
            ToastManager.shared.show(auraLocalized("Couldn’t remove cover art"), icon: "exclamationmark.triangle.fill")
            return
        }
        if let coverArt = playlist?.coverArt {
            ArtworkCache.shared.removeImages(forCoverArt: coverArt)
        }
        await loadPlaylist()
        coverArtRefreshId = UUID()
        ToastManager.shared.show(auraLocalized("Cover art removed"), icon: "checkmark")
    }
}

// MARK: - Playlist Edit View

struct PlaylistEditView: View {
    let playlistId: String
    let currentName: String
    let currentComment: String
    var coverArt: String? = nil
    var onSave: () async -> Void

    @EnvironmentObject private var serverManager: ServerManager
    @EnvironmentObject private var player: AudioPlayer

    var body: some View {
        PlaylistFormSheet(playlistId: playlistId, coverArt: coverArt,
                          initialName: currentName, initialComment: currentComment) { name, comment in
            guard let server = serverManager.currentServer,
                  (try? await SubsonicClient.shared.updatePlaylist(server: server, id: playlistId,
                                                                   name: name, comment: comment)) != nil
            else { return false }
            // Now Playing names what plays by its source; a renamed playlist renames it there too.
            if case .playlist(let id, _) = player.playbackSource, id == playlistId {
                player.playbackSource = .playlist(id: id, name: name)
            }
            await onSave()
            return true
        }
    }
}

/// Search the server and add songs one tap at a time, the sheet staying open. Before a
/// search it offers suggestions, so it never opens on a blank page.
struct AddSongsSheet: View {
    let playlistSongs: [Song]
    let onAdd: (Song) async -> Void
    @EnvironmentObject private var serverManager: ServerManager
    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.appAccentColor) private var accentColor
    @Environment(\.auraDismiss) private var dismiss
    @State private var query = ""
    @State private var results: [Song] = []
    @State private var suggestions: [Song] = []
    @State private var isSearching = false
    @State private var added: Set<String> = []

    private var alreadyIn: Set<String> { Set(playlistSongs.map(\.id)) }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        AuraPlainNavigationStack {
            List {
                VStack(spacing: 12) {
                    SheetTitle("add songs")
                        .padding(.horizontal, 16)
                    SearchFieldBar(text: $query, prompt: "Songs, artists, albums")
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
                .auraListRowSeparator(.hidden)

                if searching {
                    if results.isEmpty && !isSearching {
                        Text("No results")
                            .font(.subheadline)
                            .auraForegroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                            .listRowBackground(Color.clear)
                            .auraListRowSeparator(.hidden)
                    }
                    ForEach(results) { row($0) }
                } else if !suggestions.isEmpty {
                    Text("Suggestions")
                        .font(.auraTitle3.bold())
                        .scrollEnter()
                        .padding(.top, 8)
                        .listRowBackground(Color.clear)
                        .auraListRowSeparator(.hidden)
                    ForEach(suggestions) { row($0) }
                } else {
                    AuraProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                        .listRowBackground(Color.clear)
                        .auraListRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .auraScrollIndicatorsHidden()
            .auraScrollDismissesKeyboard(.immediately)
            .auraSheet()
            .auraToolbar {
                if #available(iOS 14.0, *) {
                    AuraToolbarItem(placement: .auraTopBarTrailing) {
                    Button("Done") { dismiss() }
                        .auraFontWeight(.semibold)
                }
                }
            }
            .auraTask {
                guard let server = serverManager.currentServer else { return }
                suggestions = await PlaylistSuggester.suggest(server: server, for: playlistSongs, count: 25)
            }
            .auraTask(id: query) {
                let text = query.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { results = []; return }
                isSearching = true
                defer { isSearching = false }
                try? await Task.auraSleep(milliseconds: 300)
                guard !Task.isCancelled, let server = serverManager.currentServer else { return }
                let found = try? await SubsonicClient.shared.search3(server: server, query: text,
                                                                     artistCount: 0, albumCount: 0, songCount: 40)
                if !Task.isCancelled { results = found?.song ?? [] }
            }
        }
    }

    private func row(_ song: Song) -> some View {
        let isIn = alreadyIn.contains(song.id) || added.contains(song.id)
        return HStack(spacing: 8) {
            SongRowView(song: song, disableSwipeActions: true) {
                player.playSong(song, fromQueue: [song])
            }
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { _ = added.insert(song.id) }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await onAdd(song) }
            } label: {
                Image(systemName: isIn ? "checkmark.circle.fill" : "plus.circle")
                    .font(.auraTitle3)
                    .auraForegroundColor(accentColor)
                    .auraContentTransition(.symbolEffectReplace)
                    .frame(width: 44, height: 44)
            }
            .auraButtonStyle(.borderless)
            .disabled(isIn)
            .auraAccessibilityLabel(isIn ? "Added" : "Add to Playlist")
        }
        .listRowInsets(EdgeInsets(top: AppSettings.shared.listDensity.verticalPadding, leading: 16,
                                  bottom: AppSettings.shared.listDensity.verticalPadding, trailing: 8))
        .listRowBackground(Color.clear)
    }
}

// MARK: - Cover photo picking

/// `PhotosPicker` needs iOS 16. The picker still opens on iOS 15, through the system's
/// image picker, and hands the view the same JPEG bytes.
private struct AuraCoverPhotoPickerModifier: ViewModifier {
    @Binding var isPresented: Bool
    let onData: (Data) -> Void

    func body(content: Content) -> some View {
        content.auraBackground {
            if #available(iOS 16.0, *) {
                ModernCoverPhotoPicker(isPresented: $isPresented, onData: onData)
            } else {
                LegacyCoverPhotoPicker(isPresented: $isPresented, onData: onData)
            }
        }
    }
}

extension View {
    func auraCoverPhotoPicker(isPresented: Binding<Bool>, onData: @escaping (Data) -> Void) -> some View {
        modifier(AuraCoverPhotoPickerModifier(isPresented: isPresented, onData: onData))
    }
}

@available(iOS 16.0, *)
private struct ModernCoverPhotoPicker: View {
    @Binding var isPresented: Bool
    let onData: (Data) -> Void
    @State private var item: PhotosPickerItem?

    var body: some View {
        Color.clear
            .photosPicker(isPresented: $isPresented, selection: $item, matching: .images)
            .auraOnChange(of: item) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        await MainActor.run { onData(data) }
                    }
                }
            }
    }
}

private struct LegacyCoverPhotoPicker: View {
    @Binding var isPresented: Bool
    let onData: (Data) -> Void

    var body: some View {
        Color.clear
            .sheet(isPresented: $isPresented) {
                CoverImagePicker(onData: onData) { isPresented = false }
            }
    }
}

private struct CoverImagePicker: UIViewControllerRepresentable {
    let onData: (Data) -> Void
    let dismiss: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onData: onData, dismiss: dismiss) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onData: (Data) -> Void
        let dismiss: () -> Void

        init(onData: @escaping (Data) -> Void, dismiss: @escaping () -> Void) {
            self.onData = onData
            self.dismiss = dismiss
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
            if let data = image?.jpegData(compressionQuality: 0.9) { onData(data) }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { dismiss() }
    }
}
