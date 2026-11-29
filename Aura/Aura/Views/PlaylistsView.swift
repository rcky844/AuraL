import SwiftUI

struct PlaylistsView: View {
    /// Offline: the playlists with songs on this iPhone, from their saved copies, with the
    /// same sort, pins and layouts; what only the server can do is left out.
    var offline = false
    @EnvironmentObject private var serverManager: ServerManager
    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.appAccentColor) private var accentColor
    @State private var playlists: [Playlist] = []
    @State private var searchText = ""
    @State private var isLoading = true
    @AuraStateObject private var appSettings = AppSettings.shared
    @AuraAppStorage("playlists_sort") private var sortOrder: PlaylistSortOrder = .recentlyChanged
    @State private var showSearch = false
    @State private var showReorderPinned = false
    @State private var isSelecting = false
    @State private var selectedPlaylistIds: Set<String> = []
    @State private var showDeleteConfirmation = false
    @State private var recentlyDeletedPlaylists: [Playlist] = []
    @State private var showCreatePlaylist = false
    @State private var navPath = AuraNavPath()
    @State private var editingPlaylist: Playlist?
    @State private var isFindingDuplicates = false
    @State private var scrollY: CGFloat = 0
    @State private var filter: PlaylistFilter = .all
    @State private var downloadedIds: Set<String> = []
    /// The folder being browsed, as a name prefix ending in "/" ("" is the top).
    @State private var folder = ""
    /// Which way the last folder change went, so the page slides in from the right side.
    @State private var folderGoingDeeper = true
    /// The list is the default. The key is new with that change: the grid was the default
    /// before, and anyone still on it under the old key never chose it, so everyone starts
    /// on the list once and what they pick from here on is kept.
    /// On an iPhone Duo's wide screen the grid is the default instead: tiles fill it, a
    /// list leaves most of each row empty.
    @AuraAppStorage("musika_playlists_layout_v2") private var savedLayout: String?
    /// Off, the pinned playlists stay pinned but sit in the list like the others.
    @AuraAppStorage("playlists_pinned_on_top") private var pinnedOnTop = true
    @State private var unpinCandidate: Playlist?
    @State private var draggedPinId: String?
    /// The full path ("Mixes/") of the folder being renamed.
    @State private var renamingFolder: String?
    @State private var folderNewName = ""
    @State private var deletingFolder: String?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var layout: PlaylistLayout {
        get { savedLayout.flatMap(PlaylistLayout.init) ?? (horizontalSizeClass == .regular ? .grid : .list) }
        nonmutating set { savedLayout = newValue.rawValue }
    }
    let columns = [AuraGridItem(.adaptive(minimum: 160 * Pad.scale), spacing: 16)]

    private var filterContext: PlaylistFilterContext {
        PlaylistFilterContext(username: serverManager.currentServer?.username,
                              pinned: appSettings.pinnedPlaylistIds,
                              downloaded: downloadedIds)
    }

    /// Moves when a song lands on the device or the offline snapshots change — the two
    /// things the Downloaded filter reads.
    private var downloadSignature: Int {
        DownloadManager.shared.downloadedSongs.count
            &+ OfflinePlaylistsStore.shared.playlists.reduce(0) { $0 &+ $1.songs.count }
    }

    /// The floating selection bar and its pieces, kept apart so the type checker doesn't
    /// solve the label and both button labels at once.
    private var selectionTitle: String {
        selectedPlaylistIds.isEmpty ? "Select playlists" : "\(selectedPlaylistIds.count) selected"
    }

    private var selectionLabel: some View {
        Text(selectionTitle)
            .font(.subheadline.weight(.medium))
            .auraForegroundColor(selectedPlaylistIds.isEmpty ? .secondary : .primary)
    }

    private var selectionPinButton: some View {
        Button { pinSelectedPlaylists() } label: {
            VStack(spacing: 2) {
                Image(systemName: "pin.fill").font(.body)
                Text("Pin").font(.auraCaption2)
            }
            .auraForegroundColor(selectedPlaylistIds.isEmpty ? Color.auraTertiary : accentColor)
        }
        .disabled(selectedPlaylistIds.isEmpty)
    }

    private var selectionDeleteButton: some View {
        Button {
            if selectedPlaylistIds.isEmpty { return }
            showDeleteConfirmation = true
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "trash.fill").font(.body)
                Text("Delete").font(.auraCaption2)
            }
            .auraForegroundColor(selectedPlaylistIds.isEmpty ? Color.auraTertiary : Color.red)
        }
        .disabled(selectedPlaylistIds.isEmpty)
    }

    private var selectionBar: some View {
        HStack(spacing: 24) {
            selectionLabel
            Spacer()
            selectionPinButton
            selectionDeleteButton
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .auraMaterialBackground(AuraMaterial.regular, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// The folder's last path component, as the alert's title, out of the alert chain.
    private var deleteFolderAlertTitle: String {
        guard let deletingFolder else { return "" }
        let name = String(deletingFolder.dropLast().split(separator: "/").last ?? "")
        return auraLocalized("Delete the folder “\(name)”?")
    }

    /// The folder-delete alert's message, out of the alert chain so the type checker doesn't
    /// have to solve it alongside the title and buttons.
    private var keepPlaylistsMessage: Text {
        Text("Keeping them moves them out of the folder.")
    }

    /// The main playlist sections, kept out of the scroll view's branch chain.
    private var playlistSectionSpacing: CGFloat {
        layout == .grid ? 16 : 8
    }

    private var playlistSections: some View {
        VStack(alignment: .leading, spacing: playlistSectionSpacing) {
            if !folder.isEmpty {
                folderBackRow
            } else if !pinnedPlaylists.isEmpty {
                playlistCollection(pinnedPlaylists, reorderable: true, leadsWithFavorites: showsFavorites)
            }
            if !folders.isEmpty {
                folderList
            }
            playlistCollection(unpinnedPlaylists,
                               leadsWithFavorites: showsFavorites && pinnedPlaylists.isEmpty && folder.isEmpty)
        }
        .padding(.top, 8)
        .id(folder)
        // A folder slides in like a pushed page and back out the way it came.
        .transition(.asymmetric(
            insertion: .move(edge: folderGoingDeeper ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: folderGoingDeeper ? .leading : .trailing).combined(with: .opacity)))
    }

    /// The playlists the chosen filter keeps; search and the pinned split work on these.
    private var filteredPlaylists: [Playlist] {
        guard filter != .all else { return playlists }
        let context = filterContext
        return playlists.filter { context.matches($0, filter) }
    }

    var pinnedPlaylists: [Playlist] {
        guard pinnedOnTop else { return [] }
        let pinned = filteredPlaylists.filter { appSettings.isPinned($0.id) }
        let order = appSettings.pinnedPlaylistOrder
        return pinned.sorted { a, b in
            let ia = order.firstIndex(of: a.id) ?? Int.max
            let ib = order.firstIndex(of: b.id) ?? Int.max
            return ia < ib
        }
    }

    var unpinnedPlaylists: [Playlist] {
        let filtered = searchText.isEmpty ? filteredPlaylists : filteredPlaylists.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            ($0.comment ?? "").localizedCaseInsensitiveContains(searchText)
        }
        let unpinned = filtered.filter { !isOnTop($0) }
        return sortPlaylists(searchText.isEmpty ? folderLevel(unpinned).loose : unpinned)
    }

    /// The folders at this level, from playlists named "Folder/Name", as other apps do.
    var folders: [(name: String, count: Int)] {
        folderLevel(filteredPlaylists.filter { !isOnTop($0) }).folders
    }

    private func isOnTop(_ playlist: Playlist) -> Bool {
        pinnedOnTop && appSettings.isPinned(playlist.id)
    }

    /// Splits the playlists under `folder` into its subfolders and the playlists right in it.
    /// A folder needs two playlists, so a lone "AC/DC" stays a playlist.
    private func folderLevel(_ list: [Playlist]) -> (folders: [(name: String, count: Int)], loose: [Playlist]) {
        var groups: [String: [Playlist]] = [:]
        var loose: [Playlist] = []
        for playlist in list where playlist.name.hasPrefix(folder) {
            let rest = playlist.name.dropFirst(folder.count)
            if let slash = rest.firstIndex(of: "/"), slash != rest.startIndex {
                groups[String(rest[..<slash]), default: []].append(playlist)
            } else {
                loose.append(playlist)
            }
        }
        loose += groups.values.filter { $0.count == 1 }.flatMap { $0 }
        let folders = groups.filter { $0.value.count > 1 }
            .map { (name: $0.key, count: $0.value.count) }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        return (folders, loose)
    }

    /// A playlist's name inside the folder being browsed, without the folder's path.
    private func shownName(_ playlist: Playlist) -> String {
        guard !folder.isEmpty, playlist.name.hasPrefix(folder) else { return playlist.name }
        return String(playlist.name.dropFirst(folder.count))
    }

    /// When searching, return all matching playlists in a single sorted list (pinned badge preserved but not separated)
    var searchResultPlaylists: [Playlist] {
        let filtered = filteredPlaylists.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            ($0.comment ?? "").localizedCaseInsensitiveContains(searchText)
        }
        return sortPlaylists(filtered)
    }

    private func sortPlaylists(_ list: [Playlist]) -> [Playlist] {
        switch sortOrder {
        case .name:
            return list.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        case .songCount:
            return list.sorted { ($0.songCount ?? 0) > ($1.songCount ?? 0) }
        case .recentlyChanged:
            return list.sorted { ($0.changed ?? "") > ($1.changed ?? "") }
        case .created:
            return list.sorted { ($0.created ?? "") > ($1.created ?? "") }
        }
    }

    /// Header actions (moved out of the native toolbar since the big title hides the nav bar).
    @ViewBuilder private var playlistsActions: some View {
        HStack(spacing: 14) {
            if isSelecting {
                Button("Cancel") {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        isSelecting = false
                        selectedPlaylistIds.removeAll()
                    }
                }
                AuraMenu {
                    Button {
                        Task { await findAndSelectDuplicates() }
                    } label: {
                        AuraLabel(isFindingDuplicates ? "Scanning..." : "Select Duplicates", systemImage: "doc.on.doc")
                    }
                    .disabled(isFindingDuplicates)
                    Button { selectedPlaylistIds = Set(playlists.map { $0.id }) } label: {
                        AuraLabel("Select All", systemImage: "checkmark.circle.fill")
                    }
                    Button { selectedPlaylistIds.removeAll() } label: {
                        AuraLabel("Deselect All", systemImage: "circle")
                    }
                } label: {
                    if isFindingDuplicates { AuraProgressView() } else { Image(systemName: "checklist") }
                }
                // Pin/Delete now live in the floating bottom bar so they're reachable
                // without scrolling back up to the title.
            } else {
                // Beside the menu rather than at the end of the filters, where the chips
                // scrolled under it. Both in the secondary colour, as Library's options
                // button is: the accent made two utility icons the loudest thing on the page.
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { layout = layout.toggled }
                } label: {
                    Image(systemName: layout.toggleIcon)
                        .auraForegroundColor(.secondary)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .auraButtonStyle(.plain)
                // The 44pt tap areas overlap the gap, so the glyphs keep their old spacing.
                .padding(.trailing, -15)
                .auraAccessibilityLabel(layout == .grid ? "Show as List" : "Show as Grid")
                AuraMenu {
                    if !offline {
                        Button { showCreatePlaylist = true } label: {
                            AuraLabel("Create Playlist", systemImage: "plus")
                        }
                    }
                    if !appSettings.pinnedPlaylistIds.isEmpty {
                        Toggle(isOn: $pinnedOnTop.animation(.spring(response: 0.3, dampingFraction: 0.85))) {
                            AuraLabel("Pinned on Top", systemImage: "pin")
                        }
                    }
                    if !pinnedPlaylists.isEmpty {
                        Button { showReorderPinned = true } label: {
                            AuraLabel("Reorder Pinned", systemImage: "arrow.up.arrow.down")
                        }
                    }
                    if !offline {
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { isSelecting = true }
                        } label: {
                            AuraLabel("Select", systemImage: "checkmark.circle")
                        }
                    }
                    Divider()
                    Picker("Sort", selection: $sortOrder) {
                        ForEach(PlaylistSortOrder.allCases, id: \.self) { order in
                            AuraLabel(LocalizedStringKey(order.rawValue), systemImage: order.icon).tag(order)
                        }
                    }
                } label: {
                    // Rotating only turns the drawing: the tap area stayed the flat ellipsis's
                    // thin strip, so it gets a full 44pt frame.
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .auraForegroundColor(.secondary)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .padding(.trailing, -8)
                // A menu's label takes the tint, not its own style: without this the row's
                // accent won over the grey the grid button beside it has.
                .auraTint(Color.secondary)
            }
        }
        .auraTint(accentColor)
    }

    /// The rail indexes playlist names, so it only appears under the name sort — and
    /// only once the grid is long enough that scrolling it by hand is actually a chore.
    private var indexTitles: [String] {
        guard sortOrder == .name, searchText.isEmpty, unpinnedPlaylists.count > 25 else { return [] }
        return AlphabetIndex.titles(for: unpinnedPlaylists.map(\.name))
    }

    /// Kept out of the scroll-overlay closure so the type checker doesn't have to infer
    /// through the whole index-bar builder at once.
    private func firstPlaylist(for letter: String) -> Playlist? {
        unpinnedPlaylists.first { playlist in
            let key = AlphabetIndex.key(for: playlist.name)
            return key == letter
        }
    }

    /// No push animation: under the player sliding away, the radio is already in place
    /// rather than sliding in over the list it lands on.
    private func pushRadio() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { navPath.append(RadioNavLink()) }
    }

    /// The scroll area and its index rail, out of `body` so the type checker never has to
    /// solve the reader's closures alongside the navigation and sheet/alert chain.
    private var scrollArea: some View {
        AuraScrollViewReader { proxy in
            ScrollView {
                scrollContent
            }
            .auraScrollIndicatorsHidden()
            .auraScrollDismissesKeyboard(.immediately)
            .simultaneousGesture(backSwipeGesture)
            // No page colour here: `tabRootGlass` paints it, with the glow at its top.
            .auraOverlay(alignment: .trailing) {
                playlistIndexOverlay(proxy: proxy)
            }
        }
    }

    @ViewBuilder private var scrollContent: some View {
        TabTitleRow("playlists") { playlistsActions }
        SearchFieldBar(text: $searchText, prompt: "Search in Playlists")
            .padding(.top, 4)
            .padding(.bottom, 8)
        if !isLoading && !playlists.isEmpty {
            PlaylistFilterBar(filters: filterContext.offered(for: playlists, keeping: filter),
                              selection: $filter)
                .padding(.bottom, 6)
        }
        playlistBranch
        ListEndSpacer()
    }

    /// The loading/empty/search/normal branches, out of the scroll view's builder.
    @ViewBuilder private var playlistBranch: some View {
        if isLoading {
            loadingPlaceholder
        } else if playlists.isEmpty {
            auraContentUnavailable("No Playlists",
                systemImage: "music.note.list",
                description: Text("Create playlists on your server"))
                .padding(.top, 100)
        } else if filteredPlaylists.isEmpty {
            Text("No playlists here yet")
                .font(.subheadline)
                .auraForegroundColor(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
        } else if !searchText.isEmpty {
            // Search mode: single collection, no separate pinned section
            playlistCollection(searchResultPlaylists)
                .padding(.top, 8)
        } else {
            playlistSections
        }
    }

    /// Swipe right inside a folder to go back up, as the back gesture does elsewhere.
    private var backSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { value in
            guard !folder.isEmpty, !isSelecting,
                  value.translation.width > 80,
                  abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
            leaveFolder()
        }
    }

    /// The index rail and its jump, kept out of the scroll modifier chain.
    @ViewBuilder private func playlistIndexOverlay(proxy: AuraScrollProxy) -> some View {
        if !indexTitles.isEmpty {
            AlphabetIndexBar(titles: indexTitles, tint: accentColor) { letter in
                jumpPlaylists(to: letter, proxy: proxy)
            }
            .padding(.trailing, 2)
            .padding(.bottom, 64 + BottomChrome.shared.cardInset)
        }
    }

    private func jumpPlaylists(to letter: String, proxy: AuraScrollProxy) {
        guard let target = firstPlaylist(for: letter) else { return }
        proxy.scrollTo(target.id, anchor: .top)
    }

    /// The page itself, before navigation and modal modifiers are applied.
    private var baseContent: some View {
        ZStack(alignment: .bottom) {
            scrollArea

            // Floating selection bar — Pin/Delete stay reachable no matter how far
            // you've scrolled (mirrors the Photos multi-select toolbar).
            if isSelecting {
                selectionBar
            }
        }
        .tabRootGlass(scrollY: $scrollY)
        .auraRefreshable { await refreshTabContent { await loadPlaylists() } }
    }

    /// Destinations and the state read when the tab appears.
    private var navigatedContent: some View {
        baseContent
            .auraSettledNavigationDestination(for: Playlist.self) { detail(for: $0.id) }
            .auraSettledNavigationDestination(for: DeepLinkFavorites.self) { _ in
                SongsListView(title: "Favorite Songs", fetchType: .starred)
            }
            .auraSettledNavigationDestination(for: PlaylistDeepLink.self) { detail(for: $0.id) }
            .offlineDestinations()
            .auraOnChange(of: downloadSignature, initial: true) { _, _ in
                downloadedIds = PlaylistFilterContext.downloadedPlaylistIds()
            }
            .onAppear { handleAppear() }
    }

    private func handleAppear() {
        // Pick up pending values set BEFORE this view mounted (e.g. tab switch)
        if player.isShowingRadioPlaylist {
            player.isShowingRadioPlaylist = false
            pushRadio()
        }
        if let id = player.pendingPlaylistId {
            player.pendingPlaylistId = nil
            Task { @MainActor in
                try? await Task.auraSleep(milliseconds: 300)
                navPath.append(PlaylistDeepLink(id: id))
            }
        }
    }

    /// Deep-link changes, kept out of the sheet and alert chains.
    private var deepLinkContent: some View {
        navigatedContent
            .auraOnChange(of: player.pendingPlaylistId) { _, newId in
                handlePendingPlaylist(newId)
            }
            .auraSettledNavigationDestination(for: RadioNavLink.self) { _ in
                RadioPlaylistView()
            }
            .auraOnChange(of: player.isShowingRadioPlaylist) { _, newValue in
                if newValue {
                    player.isShowingRadioPlaylist = false
                    // Push onto current navPath so back returns to wherever the user was
                    pushRadio()
                }
            }
    }

    private func handlePendingPlaylist(_ newId: String?) {
        guard let id = newId else { return }
        player.pendingPlaylistId = nil
        // Pop to root first so tapping the source doesn't stack a duplicate when
        // the playlist is already open in the background.
        if !navPath.isEmpty { navPath = AuraNavPath() }
        // Delay to ensure NavigationStack is active after tab switch / fullScreenCover dismiss
        Task { @MainActor in
            try? await Task.auraSleep(milliseconds: 500)
            navPath.append(PlaylistDeepLink(id: id))
        }
    }

    /// Each sheet, out of the long modifier chain in `body`.
    private var sheetContent: some View {
        deepLinkContent
            .sheet(isPresented: $showReorderPinned) {
                ReorderPinnedView(playlists: playlists)
            }
            .sheet(item: $editingPlaylist) { playlist in editPlaylistSheet(playlist) }
            .sheet(isPresented: $showCreatePlaylist) { createPlaylistSheet }
    }

    private func editPlaylistSheet(_ playlist: Playlist) -> some View {
        PlaylistEditView(playlistId: playlist.id, currentName: playlist.name, currentComment: playlist.comment ?? "", coverArt: playlist.coverArt) {
            await loadPlaylists()
        }
    }

    private var createPlaylistSheet: some View {
        PlaylistFormSheet(startFolder: folder) { name, comment in
            guard let server = serverManager.currentServer,
                  let created = try? await SubsonicClient.shared.createPlaylist(server: server, name: name, songIds: [])
            else { return false }
            // Open it right away; the description and the list catch up behind.
            navPath.append(created)
            Task {
                if !comment.isEmpty {
                    try? await SubsonicClient.shared.updatePlaylist(server: server, id: created.id, comment: comment)
                }
                await loadPlaylists()
            }
            return true
        }
    }

    /// Alert bindings and titles, so each alert only has to solve its own actions.
    private var unpinBinding: Binding<Bool> {
        Binding(get: { unpinCandidate != nil }, set: { if !$0 { unpinCandidate = nil } })
    }

    private var deletingFolderBinding: Binding<Bool> {
        Binding(get: { deletingFolder != nil }, set: { if !$0 { deletingFolder = nil } })
    }

    private var renamingFolderBinding: Binding<Bool> {
        Binding(get: { renamingFolder != nil }, set: { if !$0 { renamingFolder = nil } })
    }

    private var unpinAlertTitle: String {
        unpinCandidate.map { auraLocalized("Unpin “\($0.name)”?") } ?? ""
    }

    @ViewBuilder private var deleteConfirmationActions: some View {
        Button("Delete", role: AuraButtonRole.destructive) { deletePlaylists() }
        Button("Cancel", role: AuraButtonRole.cancel) {}
    }

    private var deleteConfirmationMessage: Text {
        Text("This will permanently delete the selected playlists from the server. You can undo this briefly after deletion.")
    }

    @ViewBuilder private func unpinActions(_ playlist: Playlist) -> some View {
        Button("Cancel", role: AuraButtonRole.cancel) {}
        Button("Unpin", role: AuraButtonRole.destructive) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                appSettings.togglePin(playlistId: playlist.id)
            }
        }
    }

    @ViewBuilder private func deleteFolderActions(_ path: String) -> some View {
        Button("Keep the Playlists") { Task { await ungroupFolder(path) } }
        Button("Delete the Playlists Too", role: AuraButtonRole.destructive) {
            selectPlaylists(in: path)
            deletePlaylists()
        }
        Button("Cancel", role: AuraButtonRole.cancel) {}
    }

    @ViewBuilder private var renameFolderActions: some View {
        TextField("Folder Name", text: $folderNewName)
        Button("OK") {
            guard let path = renamingFolder else { return }
            Task { await renameFolder(path, to: folderNewName) }
        }
        Button("Cancel", role: AuraButtonRole.cancel) {}
    }

    /// Alerts, centred: a confirmation dialog floats as a popover off the whole list.
    private var alertContent: some View {
        sheetContent
            .auraAlert("Delete \(selectedPlaylistIds.count) Playlist(s)?", isPresented: $showDeleteConfirmation) {
                deleteConfirmationActions
            } message: {
                deleteConfirmationMessage
            }
            .auraAlert(unpinAlertTitle, isPresented: unpinBinding, presenting: unpinCandidate) { playlist in
                unpinActions(playlist)
            }
            .auraAlert(deleteFolderAlertTitle, isPresented: deletingFolderBinding, presenting: deletingFolder) { path in
                deleteFolderActions(path)
            } message: { _ in
                keepPlaylistsMessage
            }
            .auraAlert("Rename Folder", isPresented: renamingFolderBinding) {
                renameFolderActions
            }
    }

    var body: some View {
        AuraNavigationStack(path: $navPath) {
            alertContent
        }
        .auraTask { await loadPlaylists() }
    }

    @ViewBuilder private func detail(for id: String) -> some View {
        if offline { OfflineRouteView(route: .playlist(id)) } else { PlaylistDetailView(playlistId: id) }
    }

    @ViewBuilder private var loadingPlaceholder: some View {
        switch layout {
        case .grid:
            AuraLazyVGrid(columns: columns, spacing: 16) {
                ForEach(0..<8, id: \.self) { _ in
                    SkeletonPlaylistCard()
                }
            }
            .padding()
        case .list:
            VStack(spacing: 8) {
                ForEach(0..<10, id: \.self) { _ in
                    SkeletonPlaylistRow()
                }
            }
            .padding()
        }
    }

    /// Favorite Songs leads the playlists, first of the pinned ones, where the whole list shows.
    private var showsFavorites: Bool { !offline && filter == .all && folder.isEmpty }

    /// The playlists as a grid of covers or a list of rows, as chosen in the filter bar.
    @ViewBuilder private func playlistCollection(_ list: [Playlist], reorderable: Bool = false, leadsWithFavorites: Bool = false) -> some View {
        switch layout {
        case .grid:
            AuraLazyVGrid(columns: columns, spacing: 16) {
                if leadsWithFavorites { favoritesCell }
                ForEach(list) { playlist in
                    playlistCell(playlist, isPinned: appSettings.isPinned(playlist.id))
                        .modifier(PinDragModifier(id: playlist.id, enabled: reorderable && !isSelecting,
                                                  dragged: $draggedPinId))
                        .id(playlist.id)
                }
            }
            .padding(.horizontal)
        case .list:
            AuraLazyVStack(spacing: 0) {
                if leadsWithFavorites { favoritesCell }
                ForEach(list) { playlist in
                    playlistCell(playlist, isPinned: appSettings.isPinned(playlist.id))
                        .modifier(PinDragModifier(id: playlist.id, enabled: reorderable && !isSelecting,
                                                  dragged: $draggedPinId))
                        .id(playlist.id)
                }
            }
            .padding(.leading)
            // Clear of the alphabet rail when it shows.
            .padding(.trailing, indexTitles.isEmpty ? 16 : 28)
        }
    }

    /// Back up one folder level, with the folder's name as the heading.
    private var folderBackRow: some View {
        Button {
            leaveFolder()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.headline)
                Text(folder.split(separator: "/").last.map(String.init) ?? "")
                    .font(.auraTitle3.weight(.semibold))
                    .lineLimit(1)
            }
            .auraForegroundColor(.primary)
        }
        .auraButtonStyle(.plain)
        .padding(.horizontal)
    }

    private var folderList: some View {
        VStack(spacing: 0) {
            ForEach(folders, id: \.name) { entry in
                Button {
                    openFolder(folder + entry.name + "/")
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "folder.fill")
                            .font(.auraTitle2)
                            .auraForegroundColor(accentColor)
                            .frame(width: 56, height: 56)
                            .auraBackground(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name)
                                .font(.subheadline.weight(.medium))
                                .auraForegroundColor(.primary)
                                .lineLimit(1)
                            Text("\(entry.count) playlists")
                                .font(.caption)
                                .auraForegroundColor(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .auraForegroundColor(Color.auraTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .auraButtonStyle(.plain)
                .padding(.vertical, appSettings.listDensity.verticalPadding + 2)
                .contextMenu { if !offline { folderMenu(path: folder + entry.name + "/", name: entry.name) } }
            }
        }
        .padding(.horizontal)
    }

    private func openFolder(_ path: String) {
        folderGoingDeeper = true
        withAnimation(.spring(response: 0.35, dampingFraction: 1)) { folder = path }
    }

    private func leaveFolder() {
        guard !folder.isEmpty else { return }
        let parts = folder.split(separator: "/").dropLast()
        folderGoingDeeper = false
        withAnimation(.spring(response: 0.35, dampingFraction: 1)) {
            folder = parts.isEmpty ? "" : parts.joined(separator: "/") + "/"
        }
    }

    @ViewBuilder
    private func folderMenu(path: String, name: String) -> some View {
        let inside = playlists.filter { $0.name.hasPrefix(path) }
        Button { openFolder(path) } label: { AuraLabel("Open", systemImage: "folder") }
        if inside.contains(where: { !appSettings.isPinned($0.id) }) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    for playlist in inside where !appSettings.isPinned(playlist.id) {
                        appSettings.togglePin(playlistId: playlist.id)
                    }
                }
            } label: { AuraLabel("Pin All", systemImage: "pin") }
        }
        Button {
            folderNewName = name
            renamingFolder = path
        } label: { AuraLabel("Rename Folder", systemImage: "pencil") }
        Button {
            selectedPlaylistIds = Set(inside.map(\.id))
            isSelecting = true
        } label: { AuraLabel("Select Playlists", systemImage: "checkmark.circle") }
        Button(role: AuraButtonRole.destructive) { deletingFolder = path } label: {
            AuraLabel("Delete Folder", systemImage: "trash")
        }
    }

    /// The folder's playlists move up one level, the folder itself gone.
    private func ungroupFolder(_ path: String) async {
        guard let server = serverManager.currentServer else { return }
        for playlist in playlists where playlist.name.hasPrefix(path) {
            let renamed = parentPath(of: path) + playlist.name.dropFirst(path.count)
            try? await SubsonicClient.shared.updatePlaylist(server: server, id: playlist.id, name: renamed)
        }
        await loadPlaylists()
    }

    private func parentPath(of path: String) -> String {
        String(path.dropLast().split(separator: "/").dropLast().map { $0 + "/" }.joined())
    }

    /// Renames every playlist under the folder, which is what moving the folder means here.
    private func renameFolder(_ oldPath: String, to newName: String) async {
        let name = newName.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-")
        guard !name.isEmpty, let server = serverManager.currentServer else { return }
        let newPath = parentPath(of: oldPath) + name + "/"
        guard newPath != oldPath else { return }
        for playlist in playlists where playlist.name.hasPrefix(oldPath) {
            let renamed = newPath + playlist.name.dropFirst(oldPath.count)
            try? await SubsonicClient.shared.updatePlaylist(server: server, id: playlist.id, name: renamed)
        }
        await loadPlaylists()
    }

    private func selectionMark(_ playlist: Playlist, onCover: Bool) -> some View {
        let isSelected = selectedPlaylistIds.contains(playlist.id)
        return Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.auraTitle3)
            .auraForegroundColor(isSelected ? accentColor
                                        : onCover ? Color.white.opacity(0.7) : Color.secondary)
            .shadow(radius: onCover ? 2 : 0)
    }

    @ViewBuilder
    private func playlistItem(_ playlist: Playlist, isPinned: Bool) -> some View {
        switch layout {
        case .grid:
            PlaylistCardView(playlist: playlist, title: shownName(playlist), isPinned: isPinned, showSongCount: isSelecting)
                .auraOverlay(alignment: .topLeading) {
                    if isSelecting { selectionMark(playlist, onCover: true).padding(8) }
                }
        case .list:
            HStack(spacing: 12) {
                if isSelecting { selectionMark(playlist, onCover: false) }
                PlaylistRowView(playlist: playlist, title: shownName(playlist), isPinned: isPinned,
                                onTogglePin: isSelecting ? nil : {
                                    // Pinning is a tap; unpinning asks first, a pin being slow to set back.
                                    if isPinned {
                                        unpinCandidate = playlist
                                    } else {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                            appSettings.togglePin(playlistId: playlist.id)
                                        }
                                    }
                                })
            }
            .padding(.vertical, appSettings.listDensity.verticalPadding + 2)
            .scrollEnter()
        }
    }

    @ViewBuilder private var favoritesCell: some View {
        let favorites = Playlist.favorites
        let content = Group {
            switch layout {
            case .grid:
                PlaylistCardView(playlist: favorites, title: favorites.name, isPinned: false, showSongCount: false)
            case .list:
                PlaylistRowView(playlist: favorites, title: favorites.name)
                    .padding(.vertical, appSettings.listDensity.verticalPadding + 2)
                    .scrollEnter()
            }
        }
        Group {
            if isSelecting {
                content.opacity(0.4)
            } else {
                auraNavigationLink(value: DeepLinkFavorites(),
                                   destination: { _ in SongsListView(title: "Favorite Songs", fetchType: .starred) }) {
                    content
                }
                .auraButtonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .id(Playlist.favoritesId)
    }

    @ViewBuilder
    private func playlistCell(_ playlist: Playlist, isPinned: Bool) -> some View {
        let content = playlistItem(playlist, isPinned: isPinned)
        Group {
            if isSelecting {
                content
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if selectedPlaylistIds.contains(playlist.id) {
                            selectedPlaylistIds.remove(playlist.id)
                        } else {
                            selectedPlaylistIds.insert(playlist.id)
                        }
                    }
            } else {
                auraNavigationLink(value: playlist, destination: { detail(for: $0.id) }) { content }
                    .auraButtonStyle(.plain)
                    .contentShape(Rectangle())
            }
        }
        .contextMenu {
            if !isSelecting {
                playlistContextMenu(playlist)
            }
        }
    }

    private func selectPlaylists(in folder: String) {
        selectedPlaylistIds = Set(playlists.filter { $0.name.hasPrefix(folder) }.map(\.id))
    }

    private func deletePlaylists() {
        let toDelete = playlists.filter { selectedPlaylistIds.contains($0.id) }
        recentlyDeletedPlaylists = toDelete
        // Remove from local list immediately
        playlists.removeAll { selectedPlaylistIds.contains($0.id) }
        let idsToDelete = selectedPlaylistIds
        isSelecting = false
        selectedPlaylistIds.removeAll()
        ToastManager.shared.show(auraLocalized("\(toDelete.count) playlist(s) deleted"), icon: "trash.fill",
                                 duration: 5, action: (auraLocalized("Undo"), undoDelete))

        // Actually delete from server after a delay (undo window)
        Task {
            try? await Task.auraSleep(seconds: 5)
            // If not undone, actually delete
            if !recentlyDeletedPlaylists.isEmpty {
                guard let server = serverManager.currentServer else { return }
                for id in idsToDelete {
                    try? await SubsonicClient.shared.deletePlaylist(server: server, id: id)
                }
                await MainActor.run { recentlyDeletedPlaylists = [] }
            }
        }
    }

    private func undoDelete() {
        // Re-add to local list
        playlists.append(contentsOf: recentlyDeletedPlaylists)
        recentlyDeletedPlaylists = []
    }

    private func pinSelectedPlaylists() {
        let count = selectedPlaylistIds.count
        for id in selectedPlaylistIds {
            if !appSettings.isPinned(id) {
                appSettings.pinnedPlaylistIds.insert(id)
                appSettings.pinnedPlaylistOrder.append(id)
            }
        }
        appSettings.save()
        isSelecting = false
        selectedPlaylistIds.removeAll()
        ToastManager.shared.show(auraLocalized("Pinned \(count) playlist(s)"), icon: "pin.fill")
    }

    private func findAndSelectDuplicates() async {
        guard let server = serverManager.currentServer else { return }
        isFindingDuplicates = true
        defer { Task { @MainActor in isFindingDuplicates = false } }

        // 1. Group playlists by normalized name
        var groups: [String: [Playlist]] = [:]
        for pl in playlists {
            let key = pl.name.lowercased().trimmingCharacters(in: .whitespaces)
            groups[key, default: []].append(pl)
        }

        // Only care about names that appear more than once
        let duplicateGroups = groups.filter { $0.value.count > 1 }
        guard !duplicateGroups.isEmpty else {
            await MainActor.run {
                ToastManager.shared.show(auraLocalized("No duplicates found"), icon: "checkmark")
            }
            return
        }

        // 2. For each group, fetch song lists and compare
        var idsToSelect: Set<String> = []

        await withTaskGroup(of: (String, [String])?.self) { group in
            // Fetch all candidate playlists' song IDs concurrently (batched)
            let allCandidates = duplicateGroups.values.flatMap { $0 }
            for pl in allCandidates {
                group.addTask {
                    guard let detail = try? await SubsonicClient.shared.getPlaylist(server: server, id: pl.id) else {
                        return (pl.id, [])
                    }
                    let songIds = (detail.entry ?? []).map { $0.id }
                    return (pl.id, songIds)
                }
            }

            var songIdsByPlaylist: [String: [String]] = [:]
            for await result in group {
                if let (plId, songIds) = result {
                    songIdsByPlaylist[plId] = songIds
                }
            }

            // 3. Within each name-group, find true duplicates by comparing song content
            for (_, group) in duplicateGroups {
                // Sort: prefer the one with most songs, then oldest created date
                let sorted = group.sorted { a, b in
                    let aSongs = songIdsByPlaylist[a.id]?.count ?? 0
                    let bSongs = songIdsByPlaylist[b.id]?.count ?? 0
                    if aSongs != bSongs { return aSongs > bSongs }
                    return (a.created ?? "") < (b.created ?? "")
                }

                // The first one is the "keeper" — compare others against it
                guard let keeper = sorted.first else { continue }
                let keeperSongIds = Set(songIdsByPlaylist[keeper.id] ?? [])

                for candidate in sorted.dropFirst() {
                    let candidateSongIds = Set(songIdsByPlaylist[candidate.id] ?? [])

                    // It's a duplicate if:
                    // - Both empty
                    // - Candidate is a subset of keeper (same songs or fewer)
                    // - >80% overlap in song IDs
                    let isDuplicate: Bool
                    if candidateSongIds.isEmpty && keeperSongIds.isEmpty {
                        isDuplicate = true
                    } else if candidateSongIds.isEmpty {
                        isDuplicate = true  // Empty copy vs populated original
                    } else if keeperSongIds.isEmpty {
                        isDuplicate = false // Keeper is empty but candidate has songs — don't delete candidate
                    } else {
                        let overlap = candidateSongIds.intersection(keeperSongIds).count
                        let overlapRatio = Double(overlap) / Double(max(candidateSongIds.count, 1))
                        isDuplicate = overlapRatio >= 0.8
                    }

                    if isDuplicate {
                        idsToSelect.insert(candidate.id)
                    }
                }
            }
        }

        await MainActor.run {
            selectedPlaylistIds = idsToSelect
            if idsToSelect.isEmpty {
                ToastManager.shared.show(auraLocalized("No true duplicates found"), icon: "checkmark")
            } else {
                ToastManager.shared.show(auraLocalized("Selected \(idsToSelect.count) duplicate(s)"), icon: "doc.on.doc")
            }
        }
    }

    /// A playlist's songs: from the server, or offline those on this iPhone.
    private func songs(of playlist: Playlist) async -> [Song] {
        if offline {
            return await MainActor.run {
                OfflineLibrary.shared.playlists.first { $0.snapshot.id == playlist.id }?.available ?? []
            }
        }
        guard let server = serverManager.currentServer else { return [] }
        return (try? await SubsonicClient.shared.getPlaylist(server: server, id: playlist.id))?.entry ?? []
    }

    @ViewBuilder
    private func playlistContextMenu(_ playlist: Playlist) -> some View {
        Button {
            Task {
                let songs = await songs(of: playlist)
                if !songs.isEmpty {
                    await MainActor.run { player.playSong(songs[0], fromQueue: songs, source: .playlist(id: playlist.id, name: playlist.name)) }
                }
            }
        } label: { AuraLabel("Play", systemImage: "play.fill") }

        Button {
            Task {
                let songs = await songs(of: playlist)
                if !songs.isEmpty {
                    await MainActor.run {
                        player.playShuffled(songs, source: .playlist(id: playlist.id, name: playlist.name))
                    }
                }
            }
        } label: { AuraLabel("Shuffle", systemImage: "shuffle") }

        Button {
            Task {
                let songs = await songs(of: playlist)
                if !songs.isEmpty {
                    var shuffled = songs; shuffled.shuffle()
                    await MainActor.run { player.addToQueue(shuffled) }
                }
            }
        } label: { AuraLabel("Add to Queue", systemImage: "text.append") }

        Divider()

        Button {
            appSettings.togglePin(playlistId: playlist.id)
        } label: {
            AuraLabel(appSettings.isPinned(playlist.id) ? "Unpin" : "Pin",
                  systemImage: appSettings.isPinned(playlist.id) ? "pin.slash" : "pin")
        }

        if !offline {
            Button {
                editingPlaylist = playlist
            } label: {
                AuraLabel("Edit", systemImage: "pencil")
            }

            Divider()

            Button {
                selectedPlaylistIds = [playlist.id]
                isSelecting = true
            } label: {
                AuraLabel("Select", systemImage: "checkmark.circle")
            }

            Divider()

            Button(role: AuraButtonRole.destructive) {
                selectedPlaylistIds = [playlist.id]
                showDeleteConfirmation = true
            } label: {
                AuraLabel("Delete Playlist", systemImage: "trash")
            }
        }
    }

    private func loadPlaylists() async {
        if offline {
            await MainActor.run {
                OfflineLibrary.shared.refresh()
                // Counts what plays here, not what the server holds.
                playlists = OfflineLibrary.shared.playlists.map { item in
                    let p = item.snapshot.asPlaylist
                    return Playlist(id: p.id, name: p.name, songCount: item.available.count, duration: nil,
                                    coverArt: p.coverArt, owner: p.owner, created: p.created, changed: p.changed,
                                    comment: nil, public: nil)
                }
                isLoading = false
            }
            return
        }
        // The playlists saved on the device show at once; the server's list replaces them.
        if playlists.isEmpty {
            let saved = OfflinePlaylistsStore.shared.playlists.map(\.asPlaylist)
            if !saved.isEmpty {
                playlists = saved
                isLoading = false
            }
        }
        guard let server = serverManager.currentServer else { return }
        do {
            let result = try await SubsonicClient.shared.getPlaylists(server: server)
            // Deduplicate by ID (server scans can create duplicates from .m3u files)
            var seen = Set<String>()
            let unique = result.filter { seen.insert($0.id).inserted }
            await MainActor.run {
                playlists = unique
                isLoading = false
                // Opportunistically snapshot playlists (with songs) for the offline library.
                OfflinePlaylistsStore.shared.refresh(from: unique)
            }
            // Warm the grid covers ahead of scroll. Updated covers are picked up via the
            // `changed` cache token — no cache clearing needed.
            ArtworkCache.shared.prefetch(
                unique.compactMap { p in p.coverArt.map { ($0, p.changed) } },
                pointSize: 180
            )
            // Kept for offline while the network is here, one at a time so the server's
            // artwork queue never fills. Already-saved covers cost nothing.
            // ponytail: a playlist's cover id changes with its songs, so old copies stay behind; a sweep if the store ever grows.
            Task.detached(priority: .background) {
                for coverArt in unique.compactMap(\.coverArt) {
                    await ArtworkCache.shared.cacheOfflineArtwork(forCoverArt: coverArt, server: server)
                }
            }
        } catch {
            isLoading = false
        }
    }
}

struct PlaylistCardView: View {
    let playlist: Playlist
    var title: String? = nil
    var isPinned: Bool = false
    var showSongCount: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topTrailing) {
                PlaylistCoverView(playlistId: playlist.id, coverArt: playlist.coverArt,
                                  cacheToken: playlist.changed, size: 180 * Pad.scale, cornerRadius: 12,
                                  placeholderName: playlist.name)
                if isPinned {
                    // A quiet badge, not a sticker: in the accent, every pinned cover carried a
                    // bright dot that outshouted the artwork. A small white pin on a dark,
                    // see-through disc reads on any cover and says no more than it has to.
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .auraForegroundColor(Color.white.opacity(0.85))
                        .padding(5)
                        .auraBackground(Color.black.opacity(0.35), in: Circle())
                        .padding(6)
                }
            }
            Text(title ?? playlist.name).font(.caption.weight(.medium)).lineLimit(1).auraForegroundColor(.primary)
            if showSongCount {
                Text("\(playlist.songCount ?? 0) songs")
                    .font(.auraCaption2)
                    .auraForegroundColor(.secondary)
            }
        }
        .scrollEnter()
    }
}

/// Hold a pinned playlist and drag it: the order follows the finger, row by row.
private struct PinDragModifier: ViewModifier {
    let id: String
    let enabled: Bool
    @Binding var dragged: String?

    func body(content: Content) -> some View {
        if enabled {
            if #available(iOS 15.0, *) {
                content
                    .onDrag {
                        dragged = id
                        return NSItemProvider(object: id as NSString)
                    }
                    .onDrop(of: [.text], delegate: PinDropDelegate(target: id, dragged: $dragged))
            } else {
                content
            }
        } else {
            content
        }
    }
}

@available(iOS 13.4, *)
private struct PinDropDelegate: DropDelegate {
    let target: String
    @Binding var dragged: String?

    func dropEntered(info: DropInfo) {
        let settings = AppSettings.shared
        guard let dragged, dragged != target,
              let from = settings.pinnedPlaylistOrder.firstIndex(of: dragged),
              let to = settings.pinnedPlaylistOrder.firstIndex(of: target) else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            settings.movePinnedPlaylist(from: IndexSet(integer: from), to: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragged = nil
        return true
    }
}

struct ReorderPinnedView: View {
    let playlists: [Playlist]
    @AuraStateObject private var appSettings = AppSettings.shared
    @Environment(\.auraDismiss) private var dismiss

    var orderedPinned: [Playlist] {
        let pinned = playlists.filter { appSettings.isPinned($0.id) }
        let order = appSettings.pinnedPlaylistOrder
        return pinned.sorted { a, b in
            let ia = order.firstIndex(of: a.id) ?? Int.max
            let ib = order.firstIndex(of: b.id) ?? Int.max
            return ia < ib
        }
    }

    var body: some View {
        AuraPlainNavigationStack {
            List {
                ForEach(orderedPinned) { playlist in
                    HStack(spacing: 12) {
                        PlaylistCoverView(playlistId: playlist.id, coverArt: playlist.coverArt, size: 40 * Pad.scale, cornerRadius: 6,
                                          placeholderName: playlist.name)
                        Text(playlist.name)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                    }
                }
                .onMove { source, dest in
                    appSettings.movePinnedPlaylist(from: source, to: dest)
                }
            }
            .auraScrollIndicatorsHidden()
            .environment(\.editMode, .constant(.active))
            .auraSheet()
            .auraNavigationTitle("reorder pinned")
            .auraNavigationBarTitleDisplayMode(.inline)
            .auraToolbar {
                if #available(iOS 14.0, *) {
                    AuraToolbarItem(placement: .auraTopBarTrailing) {
                    Button("Done") { dismiss() }
                }
                }
            }
        }
    }
}

/// Hashable wrapper for programmatic playlist deep-link navigation via AuraNavPath
struct PlaylistDeepLink: Hashable {
    let id: String
}

/// Hashable wrapper for pushing RadioPlaylistView onto navPath (preserves back stack)
struct RadioNavLink: Hashable {
    let id = UUID()
}

