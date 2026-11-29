import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var serverManager: ServerManager
    @State private var showAddServer = false
    @AuraAppStorage(ServerManager.autoSwitchKey) private var autoSwitch = false
    @AuraStateObject private var appSettings = AppSettings.shared
    @AuraStateObject private var downloadManager = DownloadManager.shared
    @State private var scanStatus: ScanStatus?
    @State private var isScanning = false
    @State private var serverStats: ServerStats?
    @State private var showDeleteConfirmation = false
    @State private var musicFolders: [MusicFolder] = []

    /// "1.0.0 · build 181": the version the App Store shows, then the build — the number of
    /// commits it was made from (scripts/set-build-number.sh), so it grows with the work.
    static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        guard let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String else { return version }
        return auraLocalized("\(version) · build \(build)")
    }

    struct ServerStats {
        var songCount: Int = 0
        var albumCount: Int = 0
        var artistCount: Int = 0
        var playlistCount: Int = 0
    }

    @State private var showDownloadManager = false
    @State private var showDownloadAllConfirmation = false
    @State private var isClearingCache = false
    /// What clearing the cache would actually cost, measured when the button is pressed
    /// rather than guessed at in the warning's wording.
    @State private var pendingCacheClear: CacheAudit?
    @State private var isDownloadingLibrary = false
    @State private var libraryDownloadProgress: String?
    @State private var showFolderPicker = false

    // Last.fm config drafts — edits stay local until the Save button validates them.
    @State private var lfUser = ""
    @State private var lfKey = ""
    @State private var lfDraftLoaded = false
    @State private var lfEditing = false
    @State private var lfValidating = false
    @State private var lfResult: LastfmValidation?

    enum LastfmValidation: Equatable {
        case ok(username: String, scrobbles: Int?)
        case failed(String)
    }

    /// Accent color read through the tracked @State appSettings so SwiftUI
    /// observes changes and re-renders immediately (accentColor goes
    /// through AppSettings.shared which isn't tracked by this view).
    private var accentColor: Color { appSettings.activeTheme.accentColor }

    var body: some View {
        AuraPlainNavigationStack {
            settingsList
                // Grouped-list page: grey in light so the white section cards stand out.
                .tabRootGlass(scrollY: $scrollY, page: .themeGroupedPageBg)
                .sheet(isPresented: $showAddServer) { AddServerView() }
                .sheet(isPresented: $showDownloadManager) {
                    AuraPlainNavigationStack { DownloadManagerView() }
                }
                .auraTask {
                    await loadServerStats()
                    await loadMusicFolders()
                }
        }
        .auraTint(accentColor)
    }

    private var settingsList: some View {
        settingsListContent
            .onChangeSettings()
    }

    @State private var scrollToEqualizer = false
    @State private var scrollToDownloads = false
    @State private var scrollY: CGFloat = 0
    @State private var scrollToScan = false

    private var quickAccessGrid: some View {
        AuraSection {
            let columns = Array(repeating: AuraGridItem(.flexible(minimum: nil, maximum: nil), spacing: 12), count: 3)
            AuraLazyVGrid(columns: columns, spacing: 12) {
                // Row 1: Server Status | Equalizer | Downloads
                // Offline mode counts as offline here, or the two tiles told opposite stories.
                let online = serverManager.isConnected && !appSettings.offlineMode
                quickTile(
                    icon: online ? "checkmark.circle.fill" : "xmark.circle.fill",
                    label: online ? "Online" : "Offline",
                    color: online ? .green : .red
                ) {
                    // Disable offline mode if active, then try reconnecting
                    if appSettings.offlineMode {
                        appSettings.offlineMode = false
                        appSettings.save()
                    }
                    Task { await serverManager.testConnection() }
                }

                quickTile(icon: "slider.vertical.3", label: "Equalizer", color: .purple) {
                    showEqualizer = true
                }

                quickTile(icon: "arrow.down.circle.fill", label: "Downloads", color: .blue) {
                    showDownloadManager = true
                }

                // Row 2: Offline Mode | Scan | Clear Cache
                quickTile(
                    icon: appSettings.offlineMode ? "wifi.slash" : "wifi",
                    label: "Offline Mode",
                    color: appSettings.offlineMode ? .red : Color.auraTeal
                ) {
                    if appSettings.offlineMode {
                        serverManager.goBackOnline()
                    } else {
                        serverManager.goOfflineManually()
                    }
                }

                quickTile(icon: "arrow.triangle.2.circlepath", label: "Scan", color: Color.auraMint) {
                    Task { await quickScan() }
                }

                quickTile(icon: "xmark.bin.fill", label: "Clear Cache", color: .red) {
                    pendingCacheClear = CacheAudit.measure()
                }
            }
            .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }

    private func quickTile(icon: String, label: LocalizedStringKey, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 26 * Pad.scale, weight: .medium))
                    .auraForegroundColor(color)
                Text(label)
                    .font((BottomChrome.isPad ? Font.subheadline : .caption).weight(.medium))
                    .auraForegroundColor(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 84 * Pad.scale)
            // Same card colour as the grouped sections below (white in light), not a
            // material — a material over the grey page just reads as more grey.
            .background(Color.themeGroupedBg)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .auraButtonStyle(.plain)
    }

    private var settingsListContent: some View {
        List {
            // Title aligned to the grouped content inset (no extra padding) so it lines up
            // with the cards/tiles below and matches the other tabs' left edge.
            Text("settings")
                .auraSettingsTitleFont(Pad.titleSize)
                .auraForegroundColor(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .auraSettingsTitleSpacing()
                .scrollEnter()
                .listRowInsets(EdgeInsets())
                .auraListRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            quickAccessGrid
            EnterRows {
                customiseSection
                serversSection
                homeCustomiseSection
                lyricsSection
                playbackSection
                equalizerSection
                listeningHistorySection
                madeForYouSection
                wrappedSection
                radarSection
            }
            // The system's grouped rows are the canvas's own shade in dark mode; lift them.
            .listRowBackground(Color.themeGroupedBg)
            EnterRows {
                downloadsSection
                storageCacheSection
            }
            .listRowBackground(Color.themeGroupedBg)
            EnterRows {
                musicFolderSection
                libraryScanSection
            }
            .listRowBackground(Color.themeGroupedBg)
            EnterRows {
                #if !APPSTORE_BUILD
                betaFeaturesSection
                if appSettings.betaFeaturesEnabled {
                    externalServiceSection
                }
                #endif
                serverStatsSection
                aboutSection
                logOutSection
            }
            .listRowBackground(Color.themeGroupedBg)
            versionFooter
        }
        .auraListSectionSpacing(.compact)
        .auraScrollIndicatorsHidden()
        .auraSettingsRowHeight()
        .auraScrollContentBackgroundHidden()
        // A grouped list keeps its own side margin: on an iPad the cards and title stand
        // as far in as the other tabs' rows.
        .padding(.horizontal, BottomChrome.isPad ? 12 : 0)
        // Reserve room for the floating mini-player so the bottom version footer isn't
        // hidden behind it (matches LibraryView's convention).
        .auraSafeAreaInset(edge: .bottom) { ListEndSpacer() }
        // The page is painted by `tabRootGlass`, under its glow — see `body`.
        // Rebuilt on a theme change. Not on an accent change: the accent reaches every row
        // through the environment, and a rebuild would close the colour picker the moment
        // it first sets a custom colour.
        .id(appSettings.activeTheme.rawValue)
        .sheet(isPresented: $showEqualizer) {
            EqualizerView()
                .auraPresentationDetents([.large])
        }
        .confirmsCacheClear($pendingCacheClear, isClearing: $isClearingCache)
    }

    // MARK: - Sections

    /// One consolidated section: every server, the active one clearly marked with
    /// its live status (and tappable to open its details), the others tappable to
    /// switch. Swipe to remove, and an "Add Server" button.
    private var serversSection: some View {
        AuraSection {
            ForEach(serverManager.servers) { server in
                Group {
                    if server.id == serverManager.currentServer?.id {
                        auraNavigationLink { ServerDetailView(server: server) } label: {
                            serverRow(server, isActive: true)
                        }
                    } else {
                        Button {
                            serverManager.selectServer(server)
                            Task { await serverManager.testConnection() }
                        } label: {
                            serverRow(server, isActive: false)
                        }
                        .auraButtonStyle(.plain)
                    }
                }
                // On each row rather than `.onDelete` on the ForEach, which never offered
                // the swipe here (issue 9). A long press removes it too.
                .auraSwipeActions(edge: .trailing) {
                    Button("Remove", role: AuraButtonRole.destructive) { serverManager.removeServer(server) }
                }
                .contextMenu {
                    Button("Remove", systemImage: "trash", role: AuraButtonRole.destructive) { serverManager.removeServer(server) }
                }
            }

            if serverManager.servers.count > 1 {
                Toggle("Switch When Unreachable", isOn: $autoSwitch)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }

            Button { showAddServer = true } label: {
                AuraLabel("Add Server", systemImage: "plus.circle.fill")
                    .auraForegroundColor(accentColor)
            }
        } header: {
            Text("Servers")
        } footer: {
            Text(serverManager.servers.count > 1
                 ? "Tap another server to switch to it. Swipe left to remove. When the one in use stops answering, Aura can move to the next one that does."
                 : "Add another server to switch between libraries — you can also switch straight from the Home title.")
        }
    }

    private func serverRow(_ server: ServerConfig, isActive: Bool) -> some View {
        HStack(spacing: 12) {
            // Unselected rows read as an empty radio button, not a server glyph: these
            // rows are a single-choice list, so the control should say "pick me".
            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                .font(.auraTitle3)
                .auraForegroundColor(isActive ? accentColor : .secondary.opacity(0.5))
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(server.friendlyName).font(.subheadline.weight(.medium))
                Text(server.url).font(.caption).auraForegroundColor(.secondary).lineLimit(1)
            }
            Spacer()
            if isActive {
                Text(serverManager.isConnected ? "Online" : "Offline")
                    .font(.subheadline)
                    .auraForegroundColor(serverManager.isConnected ? .green : .red)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var musicFolderSection: some View {
        if !musicFolders.isEmpty {
            AuraSection {
                // Navidrome takes `musicFolderId` several times, so any subset of folders
                // can be shown at once. No tick, or every tick, means no filter at all.
                folderRow(auraLocalized("All Folders"), selected: appSettings.selectedMusicFolderIds.isEmpty) {
                    appSettings.selectedMusicFolderIds = []
                }
                ForEach(musicFolders) { folder in
                    folderRow(folder.name ?? auraLocalized("Folder \(folder.id)"),
                              selected: appSettings.selectedMusicFolderIds.contains(folder.id)) {
                        toggleMusicFolder(folder.id)
                    }
                }
            } header: {
                Text("Music Folders")
            } footer: {
                if appSettings.selectedMusicFolderIds.isEmpty {
                    Text("Every folder on the server is shown.")
                } else {
                    Text("Only the ticked folders are shown across the app.")
                }
            }
        }
    }

    private func folderRow(_ name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(name).auraForegroundColor(.primary)
                Spacer()
                if selected {
                    Image(systemName: "checkmark").auraForegroundColor(accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .auraButtonStyle(.plain)
    }

    private func toggleMusicFolder(_ id: Int) {
        var ids = appSettings.selectedMusicFolderIds
        if let i = ids.firstIndex(of: id) { ids.remove(at: i) } else { ids.append(id) }
        // Every folder ticked is the same as no filter, and reads as "All Folders".
        appSettings.selectedMusicFolderIds = ids.count == musicFolders.count ? [] : ids
    }

    private var libraryScanSection: some View {
        AuraSection {
            if isScanning {
                HStack {
                    AuraProgressView()
                        .padding(.trailing, 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scanning…")
                        if let count = scanStatus?.count {
                            Text("\(count) items scanned")
                                .font(.caption)
                                .auraForegroundColor(.secondary)
                        }
                    }
                }
            } else {
                Button {
                    Task { await quickScan() }
                } label: {
                    AuraLabel("Quick Scan", systemImage: "arrow.clockwise")
                }
                Button {
                    Task { await fullScan() }
                } label: {
                    AuraLabel("Full Scan", systemImage: "arrow.triangle.2.circlepath")
                }
            }
            if let made = MixGenerator.shared.generatedAt {
                auraLabeledContent {
                    Text("Updated \(Calendar.current.isDateInToday(made) ? made.auraFormattedHourMinute() : made.auraFormattedWeekdayHourMinute())")
                } label: {
                    AuraLabel("Made For You", systemImage: "sparkles")
                }
            }
        } header: {
            Text("Library Scan")
        } footer: {
            Text("Quick scan checks for new/changed files. Full scan re-reads all metadata.")
        }
    }


    private var playbackSection: some View {
        AuraSection {
            AuraSettingPicker(
                title: "Transcode Quality",
                options: StreamingQuality.allCases.map {
                    AuraSettingOption(value: $0, title: LocalizedStringKey($0.rawValue))
                },
                selection: $appSettings.streamingQuality
            )

            AuraSettingPicker(
                title: "On Cellular",
                options: [AuraSettingOption(value: StreamingQuality?.none, title: "Same as Wi-Fi")]
                    + StreamingQuality.allCases.map {
                        AuraSettingOption(value: StreamingQuality?.some($0),
                                          title: LocalizedStringKey($0.rawValue))
                    },
                selection: $appSettings.cellularQuality
            )

            Toggle("Scrobble", isOn: $appSettings.scrobbleEnabled)

            if appSettings.scrobbleEnabled {
                // A choice, where there used to be a line of text: the share was displayed
                // but could not be changed, and songs were scrobbled after 30 seconds
                // whatever it said. It is measured on the playback position now, so a
                // pause does not count as listening.
                AuraSettingPicker(
                    title: "Scrobble After",
                    options: [
                        AuraSettingOption(value: 0.5, title: "50%"),
                        AuraSettingOption(value: 0.75, title: "75%"),
                        AuraSettingOption(value: 0.9, title: "90%"),
                    ],
                    selection: $appSettings.scrobbleThreshold
                )
            }

            Toggle("ReplayGain", isOn: $appSettings.replayGain)

            // No Gapless switch: with Crossfade off the player lines the next song up
            // behind the current one.
            Toggle("Crossfade", isOn: Binding(
                get: { appSettings.crossfadeSeconds > 0 },
                set: { appSettings.crossfadeSeconds = $0 ? 6 : 0 }
            ))
            if appSettings.crossfadeSeconds > 0 {
                // One-second steps from 1 to 12, as the system's own music app.
                HStack(spacing: 12) {
                    Slider(value: $appSettings.crossfadeSeconds, in: 1...12, step: 1)
                        .auraTint(accentColor)
                    Text("\(Int(appSettings.crossfadeSeconds)) s")
                        .auraMonospacedDigit()
                        .auraForegroundColor(.secondary)
                        .frame(minWidth: 36, alignment: .trailing)
                }
            }

            Toggle("Landscape Clock", isOn: $appSettings.landscapeClockEnabled)

        } header: {
            Text("Playback")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if appSettings.streamingQuality == .lossless {
                    Text("Streams original files (FLAC/ALAC). Uses more data. Incompatible formats (OGG/Opus) are auto-transcoded.")
                } else {
                    Text("Lossless files will be transcoded to MP3 at \(appSettings.streamingQuality.bitRate ?? 320) kbps. Incompatible formats (OGG/Opus) are auto-transcoded.")
                }
                if appSettings.replayGain {
                    Text("ReplayGain turns loud tracks down to a common level, using the tags on your server. Quiet tracks are not boosted.")
                }
            }
        }
    }

    // Both are needed: the API key identifies the app to Last.fm, the username says whose
    // scrobbles to read. Editing an account keeps its saved key unless a new one is pasted.
    private var lfKeyToSave: String { lfKey.isEmpty ? appSettings.lastfmApiKey : lfKey }
    private var lastfmCanSave: Bool {
        !lfUser.trimmingCharacters(in: .whitespaces).isEmpty && !lfKeyToSave.isEmpty && !lfValidating
    }

    /// Connected and not being changed: one line saying so, instead of the form.
    private var lastfmShowsAccount: Bool { appSettings.lastfmConfigured && !lfEditing }

    /// Both services on one level, each set on its own page, so the forms don't sit among
    /// the rows of this list.
    private var listeningHistorySection: some View {
        AuraSection {
            auraNavigationLink {
                Form { lastfmSection }
                    .auraNavigationTitle("Last.fm")
                    .auraNavigationBarTitleDisplayMode(.inline)
            } label: {
                auraLabeledContent("Last.fm") {
                    if appSettings.lastfmConfigured {
                        AuraLabel(appSettings.lastfmUsername, systemImage: "checkmark.seal.fill")
                            .auraLabelStyle(SealLabelStyle())
                    } else {
                        Text("Off")
                    }
                }
            }
            auraNavigationLink {
                Form { listenbrainzSection }
                    .auraNavigationTitle("ListenBrainz")
                    .auraNavigationBarTitleDisplayMode(.inline)
            } label: {
                auraLabeledContent("ListenBrainz") {
                    if appSettings.listenbrainzUsername.isEmpty {
                        Text("Off")
                    } else {
                        AuraLabel(appSettings.listenbrainzUsername, systemImage: "checkmark.seal.fill")
                            .auraLabelStyle(SealLabelStyle())
                    }
                }
            }
        } header: {
            Text("Listening History")
        } footer: {
            Text("Your server sends your scrobbles itself; these accounts only feed your Wrapped. ListenBrainz is free and the better choice: from 1 December 2026, a Last.fm API key only works with a Last.fm Pro subscription, paid to Last.fm.")
        }
    }

    private var lastfmSection: some View {
        AuraSection {
            if lastfmShowsAccount {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill").auraForegroundColor(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appSettings.lastfmUsername)
                        if case .ok(_, let scrobbles?) = lfResult {
                            Text("\(scrobbles) scrobbles").font(.caption).auraForegroundColor(.secondary)
                        } else {
                            Text("Connected — powers your Wrapped").font(.caption).auraForegroundColor(.secondary)
                        }
                    }
                    Spacer()
                    Button("Change") {
                        lfUser = appSettings.lastfmUsername
                        lfKey = ""
                        lfResult = nil
                        lfEditing = true
                    }
                    .auraForegroundColor(accentColor)
                    .auraButtonStyle(.borderless)
                }
                Button("Disconnect", role: AuraButtonRole.destructive) {
                    appSettings.lastfmUsername = ""
                    appSettings.lastfmApiKey = ""
                    appSettings.save()
                    lfUser = ""
                    lfKey = ""
                    lfResult = nil
                }
            } else {
                TextField("Username", text: $lfUser)
                    .auraAutocorrectionDisabled()
                    .auraTextInputAutocapitalization(.never)
                // Hidden as it's typed, like any key. Changing an account leaves it empty, and
                // the saved key is kept unless another is pasted.
                SecureField("API Key", text: $lfKey)
                    .auraPrompt(Text(appSettings.lastfmConfigured ? "Keep the saved key" : "API Key"))
                    .auraAutocorrectionDisabled()
                    .auraTextInputAutocapitalization(.never)

                Button {
                    Task { await saveLastfm() }
                } label: {
                    HStack {
                        if lfValidating {
                            AuraProgressView().auraControlSize(.small)
                            Text("Checking…")
                        } else {
                            Text("Connect")
                        }
                        Spacer()
                    }
                    .auraForegroundColor(lastfmCanSave ? accentColor : .secondary)
                }
                .disabled(!lastfmCanSave)

                if case .failed(let message) = lfResult {
                    AuraLabel(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .auraForegroundColor(.orange)
                }
                if lfEditing {
                    Button("Cancel") { lfEditing = false; lfResult = nil }
                        .auraForegroundColor(.secondary)
                }
            }
        } header: {
            Text("Last.fm")
        } footer: {
            if !lastfmShowsAccount {
                Text("Both fields are required: the API key identifies the app, the username says whose scrobbles to read. Create a free API key at last.fm/api/account/create.")
            }
        }
        .onAppear {
            guard !lfDraftLoaded else { return }
            lfUser = appSettings.lastfmUsername
            lfDraftLoaded = true
        }
    }

    private var listenbrainzSection: some View {
        AuraSection {
            TextField("Username", text: $appSettings.listenbrainzUsername)
                .auraAutocorrectionDisabled()
                .auraTextInputAutocapitalization(.never)
        } header: {
            Text("ListenBrainz")
        } footer: {
            Text("No key needed: your Wrapped reads your ListenBrainz listens when Last.fm isn't connected. Your Last.fm history can be imported on listenbrainz.org.")
        }
    }

    private var madeForYouSection: some View {
        AuraSection {
            auraNavigationLink {
                MadeForYouSettingsView()
            } label: {
                AuraLabel("Choose Your Mixes", systemImage: "sparkles")
            }
        } header: {
            Text("Made For You")
        } footer: {
            Text("Which mixes Home makes, from which genres, and how many songs each.")
        }
    }

    // Wrapped's permanent home: reachable any time from here, independent of the Home
    // card. The card itself is opt-in (toggle) and, when on, only surfaces seasonally.
    private var wrappedSection: some View {
        AuraSection {
            auraNavigationLink {
                WrappedView()
            } label: {
                AuraLabel("Open your Wrapped", systemImage: "sparkles")
            }
            Toggle(isOn: $appSettings.wrappedShowOnHome) {
                AuraLabel("Show on Home", systemImage: "house")
            }
            if appSettings.wrappedShowOnHome {
                // Off its window the card is simply absent, which read as broken: say when.
                auraLabeledContent("Next on Home") {
                    if !WrappedAvailability.offeredPeriods().isEmpty {
                        Text("Now")
                    } else if let next = Calendar.current.dateInterval(of: .month, for: Date())?.end {
                        Text(verbatim: next.auraFormattedDayMonth())
                    }
                }
            }
        } header: {
            Text("Wrapped")
        } footer: {
            Text(appSettings.lastfmConfigured
                 ? "Your year & month in music, from your Last.fm scrobbles. When shown on Home, it appears around the end of each period."
                 : "Your year & month in music. Connect Last.fm above for full history, or it uses this device's play log. When shown on Home, it appears around the end of each period.")
        }
    }

    private var radarSection: some View {
        AuraSection {
            Toggle(isOn: $appSettings.radarEnabled) {
                AuraLabel("Show Radar on Home", systemImage: "dot.radiowaves.left.and.right")
            }
            if let watched = RadarService.shared.watched {
                auraLabeledContent {
                    Text("\(watched.count)")
                } label: {
                    AuraLabel("Followed with SoulSync", systemImage: "arrow.down.circle")
                }
            }
            if !RadarService.shared.unfollowed.isEmpty {
                auraNavigationLink { UnfollowedArtistsView() } label: {
                    auraLabeledContent {
                        Text("\(RadarService.shared.unfollowed.count)")
                    } label: {
                        AuraLabel("Unfollowed Artists", systemImage: "person.crop.circle.badge.minus")
                    }
                }
            }
        } header: {
            Text("Release Radar")
        } footer: {
            if RadarService.shared.watched != nil {
                Text("The radar follows SoulSync's watchlist, and adds your favourite and most-played artists to it. SoulSync downloads their new releases by itself once a day; Get It fetches one at once.")
            } else {
                Text("New releases from the artists you play most, found in Deezer's public catalogue. Only artist names are sent.")
            }
        }
    }

    private func saveLastfm() async {
        lfValidating = true
        lfResult = nil
        defer { lfValidating = false }
        do {
            let key = lfKeyToSave
            let account = try await LastfmService.shared.validate(username: lfUser, apiKey: key)
            // Persist only after Last.fm confirms the pair works.
            appSettings.lastfmUsername = account.username
            appSettings.lastfmApiKey = key
            appSettings.save()
            lfUser = account.username
            lfKey = ""
            lfEditing = false
            lfResult = .ok(username: account.username, scrobbles: account.scrobbles)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            lfResult = .failed(message)
        }
    }

    @State private var showEqualizer = false

    private var equalizerSection: some View {
        AuraSection("Equalizer") {
            Button {
                showEqualizer = true
            } label: {
                HStack {
                    AuraLabel("Equalizer", systemImage: "slider.vertical.3")
                    Spacer()
                    Text(LocalizedStringKey(appSettings.eqPreset.rawValue))
                        .auraForegroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .auraForegroundColor(Color.auraTertiary)
                }
            }
            .auraForegroundColor(.primary)
        }
    }

    @ViewBuilder
    private var downloadsSection: some View {
        AuraSection {
            auraNavigationLink {
                DownloadManagerView()
            } label: {
                AuraLabel("Download Manager", systemImage: "arrow.down.circle")
            }
        } header: {
            Text("Downloads")
        }
        AuraSection {
            AuraSettingPicker(
                title: "Download Quality",
                options: DownloadQuality.allCases.map {
                    AuraSettingOption(value: $0, title: LocalizedStringKey($0.rawValue))
                },
                selection: $appSettings.downloadQuality
            )

            HStack {
                Text("Downloaded Songs")
                Spacer()
                Text("\(downloadManager.downloadedSongs.count)")
                    .auraForegroundColor(.secondary)
            }

            HStack {
                Text("Storage Used")
                Spacer()
                Text(downloadManager.totalDownloadSize)
                    .auraForegroundColor(.secondary)
            }

            if isDownloadingLibrary {
                HStack(spacing: 12) {
                    AuraProgressView()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Downloading Library...")
                            .font(.subheadline.weight(.medium))
                        if let progress = libraryDownloadProgress {
                            Text(progress)
                                .font(.caption)
                                .auraForegroundColor(.secondary)
                        }
                    }
                    Spacer()
                }
                .auraForegroundColor(.secondary)
            } else {
                Button {
                    showDownloadAllConfirmation = true
                } label: {
                    AuraLabel("Download Entire Library", systemImage: "arrow.down.to.line")
                }
                .auraConfirmationDialog("Download Entire Library?", isPresented: $showDownloadAllConfirmation, titleVisibility: .visible) {
                    Button("Download to App Storage") {
                        Task { await downloadEntireLibrary() }
                    }
                    Button("Export to External Location...") {
                        showFolderPicker = true
                    }
                    Button("Cancel", role: AuraButtonRole.cancel) {}
                } message: {
                    Text("Download every song from your server. Choose \"Export to External Location\" to save to an external drive or custom folder.")
                }
                .sheet(isPresented: $showFolderPicker) {
                    FolderPicker { url in
                        showFolderPicker = false
                        Task { await exportEntireLibrary(to: url) }
                    }
                }
            }

            if !downloadManager.downloadedSongs.isEmpty {
                Button("Delete All Downloads", role: AuraButtonRole.destructive) {
                    showDeleteConfirmation = true
                }
                .auraConfirmationDialog("Delete All Downloads?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                    Button("Delete All", role: AuraButtonRole.destructive) {
                        downloadManager.deleteAll()
                    }
                    Button("Cancel", role: AuraButtonRole.cancel) {}
                } message: {
                    Text("This will permanently remove all \(downloadManager.downloadedSongs.count) downloaded songs from your device.")
                }
            }
        }
    }

    private var storageCacheSection: some View {
        AuraSection("Storage & Cache") {
            Toggle("Cache Enabled", isOn: $appSettings.cacheEnabled)

            if appSettings.cacheEnabled {
                Stepper("Max Cache: \(String(format: "%.1f", Double(appSettings.cacheMaxSize) / 1024.0)) GB",
                        value: $appSettings.cacheMaxSize, in: 512...8192, step: 512)

                HStack {
                    Text("Audio Cache")
                    Spacer()
                    Text(AudioCacheManager.shared.currentCacheSizeFormatted)
                        .auraForegroundColor(.secondary)
                }

                Button(role: AuraButtonRole.destructive) {
                    pendingCacheClear = CacheAudit.measure()
                } label: {
                    HStack {
                        Text("Clear Cache")
                        if isClearingCache {
                            Spacer()
                            AuraProgressView()
                        }
                    }
                }
                .disabled(isClearingCache)
            }

        }
    }

    private var customiseSection: some View {
        AuraSection("Appearance") {
            // Text, not Label: a Label renders its icon in the collapsed row too,
            // which crowds the value and squeezes the rows below.
            AuraSettingPicker(
                title: "Theme",
                options: AppearanceMode.allCases.map {
                    AuraSettingOption(value: $0, title: LocalizedStringKey($0.rawValue))
                },
                selection: $appSettings.appearanceMode
            )

            // iOS owns the per-app language: its page switches every string at once,
            // where a locale forced from inside reached SwiftUI text and nothing else.
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                auraLabeledContent("Language",
                               value: Bundle.main.preferredLocalizations.first
                                   .flatMap { Locale.current.localizedString(forLanguageCode: $0) }?
                                   .localizedCapitalized ?? "")
            }
            .auraForegroundColor(.primary)

            auraNavigationLink("Tab Bar Order") {
                TabOrderView()
            }

            auraNavigationLink("Player Buttons") {
                PlayerButtonsView()
            }

            AccentColourPicker(accent: $appSettings.appAccentColor,
                               customRGB: $appSettings.customAccentRGB)
        }
    }

    /// Lyrics behaviour. Out of Dev/Beta: word highlighting and the fuller lyrics layout
    /// both ship, so their controls belong where everyone can reach them.
    private var lyricsSection: some View {
        AuraSection {
            auraNavigationLink {
                LyricsTranslationSettingsView()
            } label: {
                auraLabeledContent("Translation", value: GeminiLyricsTranslator.isConfigured ? "Gemini" : auraLocalized("Off"))
            }
            Toggle("Word-by-Word Highlight", isOn: $appSettings.betaKaraokeLyrics)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Timing")
                    Spacer()
                    Text(String(format: "%+.0f ms", appSettings.lyricsOffset * 1000))
                        .font(.subheadline.auraMonospacedDigit())
                        .auraForegroundColor(.secondary)
                }
                Slider(value: $appSettings.lyricsOffset, in: -0.6...0.6, step: 0.025)
                Text("Positive shows the words earlier. Bluetooth headphones usually need a nudge.")
                    .font(.auraCaption2)
                    .auraForegroundColor(.secondary)
            }
            #if !APPSTORE_BUILD
            if appSettings.betaFeaturesEnabled {
                LyricsOnServerRows()
            }
            #endif
        } header: {
            Text("Lyrics")
        }
    }

    private var homeCustomiseSection: some View {
        AuraSection("Home Screen") {
            AuraSettingPicker(
                title: "Title",
                options: HomeTitleStyle.allCases.map {
                    AuraSettingOption(value: $0, title: LocalizedStringKey($0.rawValue))
                },
                selection: $appSettings.homeTitleStyle
            )
            if appSettings.homeTitleStyle == .custom {
                TextField("Your title", text: $appSettings.homeCustomTitle)
                    .auraAutocorrectionDisabled()
            }
            Toggle("Library Stats", isOn: $appSettings.showStatsOnHome)
            Toggle("Play Counts", isOn: $appSettings.showPlayCounts)
            auraNavigationLink("Section Order") {
                HomeSectionOrderView()
            }
        }
    }

    #if !APPSTORE_BUILD
    private var betaFeaturesSection: some View {
        AuraSection {
            Toggle("Developer Options", isOn: $appSettings.betaFeaturesEnabled)
            if appSettings.betaFeaturesEnabled {
                auraNavigationLink {
                    DevLogsView()
                } label: {
                    AuraLabel("View Logs", systemImage: "doc.text.magnifyingglass")
                }
                // Shown from the app's root, like on first launch: hung on this row it was
                // rebuilt with the list on coming back to the app, and started over.
                Button { NotificationCenter.default.post(name: .replayWelcome, object: nil) } label: {
                    AuraLabel("Replay Welcome", systemImage: "sparkles.rectangle.stack")
                }
            }
        } header: {
            AuraLabel("Developer", systemImage: "hammer.fill")
        } footer: {
            Text("The logs, and what only this build has: Soulseek, Get It and lyrics saved to the server.")
        }
    }

    /// Searching comes first; where slskd runs and how to sign in to it sit one level down,
    /// set once and rarely seen again.
    private var externalServiceSection: some View {
        AuraSection("Soulseek") {
            auraNavigationLink {
                ExternalServiceView()
            } label: {
                AuraLabel("Search Soulseek", systemImage: "magnifyingglass")
            }
            auraNavigationLink {
                slskdConnectionForm
            } label: {
                HStack {
                    AuraLabel("slskd Connection", systemImage: "server.rack")
                    Spacer()
                    Text(appSettings.externalServiceURL.isEmpty
                         ? auraLocalized("Not set")
                         : "\(appSettings.externalServiceURL):\(appSettings.externalServicePort)")
                        .auraForegroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var slskdConnectionForm: some View {
        Form {
            AuraSection {
                auraLabeledContent("Host") {
                    TextField("IP address", text: $appSettings.externalServiceURL)
                        .multilineTextAlignment(.trailing)
                        .auraAutocorrectionDisabled()
                        .auraTextInputAutocapitalization(.never)
                }
                auraLabeledContent("Port") {
                    TextField("Port", text: Binding(
                        get: { String(appSettings.externalServicePort) },
                        set: { appSettings.externalServicePort = Int($0) ?? appSettings.externalServicePort }
                    ))
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                }
            } header: {
                Text("Address")
            }
            AuraSection {
                auraLabeledContent("Username") {
                    TextField("slskd", text: $appSettings.slskdUsername)
                        .multilineTextAlignment(.trailing)
                        .auraAutocorrectionDisabled()
                        .auraTextInputAutocapitalization(.never)
                }
                auraLabeledContent("Password") {
                    SecureField("Password", text: $appSettings.slskdPassword)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Sign-In")
            } footer: {
                Text("slskd's own web sign-in, not your Soulseek account.")
            }
        }
        .auraNavigationTitle("slskd Connection")
        .auraNavigationBarTitleDisplayMode(.inline)
    }
    #endif

    @ViewBuilder
    private var serverStatsSection: some View {
        if let stats = serverStats {
            AuraSection("Server Statistics") {
                HStack {
                    AuraLabel("Songs", systemImage: "music.note")
                    Spacer()
                    Text("\(stats.songCount)").auraForegroundColor(.secondary).auraTextSelection(.enabled)
                }
                HStack {
                    AuraLabel("Albums", systemImage: "square.stack")
                    Spacer()
                    Text("\(stats.albumCount)").auraForegroundColor(.secondary).auraTextSelection(.enabled)
                }
                HStack {
                    AuraLabel("Artists", systemImage: "music.mic")
                    Spacer()
                    Text("\(stats.artistCount)").auraForegroundColor(.secondary).auraTextSelection(.enabled)
                }
                HStack {
                    AuraLabel("Playlists", systemImage: "music.note.list")
                    Spacer()
                    Text("\(stats.playlistCount)").auraForegroundColor(.secondary).auraTextSelection(.enabled)
                }
            }
        }
    }

    private var aboutSection: some View {
        AuraSection("About") {
            auraNavigationLink("About Aura") {
                AboutView()
            }
        }
    }

    /// Bottom-of-page version footer — the app's "signature" line, replacing the old
    /// App Version row and GitHub link (both moved into / removed from the About page).
    private var versionFooter: some View {
        AuraSection {
            VStack(spacing: 4) {
                Text("aura")
                    .font(AppTypography.display(20, relativeTo: .headline))
                    .auraForegroundColor(.secondary)
                Text("Version \(Self.appVersion)")
                    .font(.caption)
                    .auraForegroundColor(.secondary)
                Text("© 2026 · Crafted with care in Italy")
                    .font(.auraCaption2)
                    .auraForegroundColor(Color.auraTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .listRowBackground(Color.clear)
            .auraListRowSeparator(.hidden)
        }
    }

    private var logOutSection: some View {
        Group {
            AuraSection {
                Button("Log Out", role: AuraButtonRole.destructive) {
                    serverManager.currentServer = nil
                    serverManager.servers.removeAll()
                    serverManager.saveServers()
                    serverManager.saveCurrentServer()
                }
            }
            // (Removed the old 80pt clear spacer section — the List's bottom
            // safeAreaInset now reserves the mini-player room, and that spacer was
            // shoving the version footer far below Log Out.)
        }
    }

    private func loadServerStats() async {
        guard let server = serverManager.currentServer else { return }
        do {
            async let artists = SubsonicClient.shared.getArtists(server: server)
            async let playlists = SubsonicClient.shared.getPlaylists(server: server)
            async let scanResult = SubsonicClient.shared.getScanStatus(server: server)
            async let albumCount = SubsonicClient.shared.getAlbumCount(server: server)

            let (a, p, scan, albums) = try await (artists, playlists, scanResult, albumCount)
            await MainActor.run {
                serverStats = ServerStats(
                    songCount: scan.count ?? 0,
                    albumCount: albums,
                    artistCount: a.count,
                    playlistCount: p.count
                )
                scanStatus = scan
                isScanning = scan.scanning
            }
        } catch {
            AppLogger.shared.log("❌ Failed to load server stats: \(error.localizedDescription)")
        }
    }

    private func loadMusicFolders() async {
        guard let server = serverManager.currentServer else { return }
        do {
            let folders = try await SubsonicClient.shared.getMusicFolders(server: server)
            await MainActor.run {
                musicFolders = folders
                // A folder removed on the server would make Navidrome refuse every request.
                let known = Set(folders.map(\.id))
                let kept = appSettings.selectedMusicFolderIds.filter(known.contains)
                if kept != appSettings.selectedMusicFolderIds { appSettings.selectedMusicFolderIds = kept }
            }
        } catch {
            AppLogger.shared.log("❌ Failed to load music folders: \(error.localizedDescription)")
        }
    }

    private func downloadEntireLibrary() async {
        guard let server = serverManager.currentServer else { return }
        await downloadManager.downloadEntireLibrary(server: server, progress: showLibraryProgress)
    }

    private func exportEntireLibrary(to folderURL: URL) async {
        guard let server = serverManager.currentServer else { return }
        guard folderURL.startAccessingSecurityScopedResource() else {
            ToastManager.shared.show(auraLocalized("Cannot access selected folder"), icon: "xmark.circle")
            return
        }
        defer { folderURL.stopAccessingSecurityScopedResource() }
        await downloadManager.exportEntireLibrary(server: server, to: folderURL, progress: showLibraryProgress)
    }

    private func showLibraryProgress(_ progress: String?) {
        isDownloadingLibrary = progress != nil
        libraryDownloadProgress = progress
    }

    private func quickScan() async {
        guard let server = serverManager.currentServer else { return }
        isScanning = true
        do {
            let status = try await SubsonicClient.shared.startScan(server: server)
            await MainActor.run { scanStatus = status }
            await pollScanStatus()
        } catch {
            AppLogger.shared.log("❌ Quick scan failed: \(error.localizedDescription)")
            await MainActor.run { isScanning = false }
        }
    }

    private func fullScan() async {
        guard let server = serverManager.currentServer else { return }
        isScanning = true
        do {
            try await SubsonicClient.shared.startFullScan(server: server)
            await pollScanStatus()
        } catch {
            AppLogger.shared.log("❌ Full scan failed: \(error.localizedDescription)")
            await MainActor.run { isScanning = false }
        }
    }

    private func pollScanStatus() async {
        guard let server = serverManager.currentServer else { return }
        for _ in 0..<120 { // Poll up to 2 minutes
            try? await Task.auraSleep(seconds: 1)
            do {
                let status = try await SubsonicClient.shared.getScanStatus(server: server)
                await MainActor.run {
                    scanStatus = status
                    isScanning = status.scanning
                }
                if !status.scanning {
                    // Refresh stats after scan
                    await loadServerStats()
                    return
                }
            } catch {
                AppLogger.shared.log("❌ Scan status poll failed: \(error.localizedDescription)")
                break
            }
        }
        await MainActor.run { isScanning = false }
    }
}

// MARK: - Clearing the cache

/// What clearing the cache would cost, counted rather than described.
///
/// Cache and downloads live in different folders and only one of them is being emptied,
/// but nothing on screen said so — "Clear Cache" next to a library someone spent a night
/// downloading is an alarming button with no way to find out what it does except press it.
struct CacheAudit: Equatable {
    let songs: Int
    let audioBytes: Int64
    let artworkBytes: Int64

    var totalBytes: Int64 { audioBytes + artworkBytes }

    static func measure() -> CacheAudit {
        CacheAudit(
            songs: AudioCacheManager.shared.getCachedSongs().count,
            audioBytes: AudioCacheManager.shared.currentCacheSizeBytes,
            artworkBytes: ArtworkCache.shared.currentCacheSizeBytes
        )
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var total: String { size(totalBytes) }

    /// Spelled out line by line, and ending on what is *not* at stake — which is the
    /// thing anyone pressing this button actually wants to know.
    var summary: String {
        var lines: [String] = []
        lines.append(songs == 1
            ? auraLocalized("1 recently played song (\(size(audioBytes)))")
            : auraLocalized("\(songs) recently played songs (\(size(audioBytes)))"))
        lines.append(auraLocalized("Cover art (\(size(artworkBytes)))"))
        lines.append("")
        lines.append(auraLocalized("Your downloads are not touched, and anything cleared is fetched again next time you play it."))
        return lines.joined(separator: "\n")
    }
}

extension View {
    /// Asks before emptying the cache, and says what that costs.
    func confirmsCacheClear(_ audit: Binding<CacheAudit?>, isClearing: Binding<Bool>) -> some View {
        auraAlert("Clear cache?",
              isPresented: Binding(get: { audit.wrappedValue != nil },
                                   set: { if !$0 { audit.wrappedValue = nil } }),
              presenting: audit.wrappedValue) { _ in
            Button("Cancel", role: AuraButtonRole.cancel) { audit.wrappedValue = nil }
            Button("Clear", role: AuraButtonRole.destructive) {
                let freed = audit.wrappedValue?.total ?? ""
                audit.wrappedValue = nil
                isClearing.wrappedValue = true
                Task {
                    AudioCacheManager.shared.clearCache()
                    ArtworkCache.shared.clearAll()
                    URLCache.shared.removeAllCachedResponses()
                    try? await Task.auraSleep(milliseconds: 500)
                    isClearing.wrappedValue = false
                    ToastManager.shared.show(auraLocalized("Cache cleared — \(freed) freed"), icon: "trash")
                }
            }
        } message: { audit in
            Text("This frees \(audit.total):\n\n\(audit.summary)")
        }
    }
}

#if !APPSTORE_BUILD
/// Lyrics timed by hand, written to the server through File Browser as well.
private struct LyricsOnServerRows: View {
    @AuraAppStorage(LyricsOnServer.enabledKey) private var isOn = false
    @AuraAppStorage(LyricsOnServer.addressKey) private var address = ""
    @AuraAppStorage(LyricsOnServer.userKey) private var user = ""
    @State private var password = KeychainHelper.loadPassword(for: LyricsOnServer.passwordAccount) ?? ""

    /// The last Test Sign-In: nil while untested or under way, then whether it worked.
    @State private var testResult: Result<Void, Error>?
    @State private var isTesting = false

    var body: some View {
        Toggle("Save Synced Lyrics to the Server", isOn: $isOn)
        if isOn {
            // Navidrome only reads the music: the .lrc is written by File Browser, which runs
            // beside it. Its address and sign-in default to the server's, so there's nothing to
            // type when they match; the fields stay one tap away for when they don't.
            auraNavigationLink {
                Form {
                    AuraSection {
                        fields
                    } footer: {
                        Text("Navidrome can't write files, so the lyrics go through File Browser on the same machine. Aura uses your server's address and sign-in unless you set others.")
                    }
                    AuraSection { result }
                }
                .auraNavigationTitle("File Browser Sign-In")
                .auraNavigationBarTitleDisplayMode(.inline)
            } label: {
                auraLabeledContent("File Browser Sign-In") {
                    switch testResult {
                    case .success: Image(systemName: "checkmark.seal.fill").auraForegroundColor(.green)
                    case .failure: Image(systemName: "exclamationmark.triangle.fill").auraForegroundColor(.orange)
                    case nil: if isTesting { AuraProgressView() }
                    }
                }
            }
            // Tried as soon as it's on, so the server's own sign-in needs nothing typed;
            // a refusal shows on the row, and the fields are one tap away.
            .auraTask(id: isOn) { if testResult == nil { await test() } }
        }
    }

    @ViewBuilder
    private var result: some View {
        switch testResult {
        case .success:
            AuraLabel("File Browser accepted the sign-in.", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .auraForegroundColor(.green)
        case .failure(let error):
            AuraLabel(error.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .auraForegroundColor(.orange)
        case nil:
            EmptyView()
        }
    }

    private func test() async {
        isTesting = true
        testResult = nil
        do { try await LyricsOnServer.testSignIn(); testResult = .success(()) }
        catch { testResult = .failure(error) }
        isTesting = false
        if case .success = testResult { await LyricsOnServer.sendKeptOnce() }
    }

    @ViewBuilder
    private var fields: some View {
        TextField("File Browser", text: $address)
            .auraPrompt(Text(LyricsOnServer.suggestedAddress))
            .keyboardType(.URL)
            .auraTextInputAutocapitalization(.never)
            .auraAutocorrectionDisabled()
        TextField("Username", text: $user)
            .auraPrompt(Text(ServerManager.shared.currentServer?.username ?? "Username"))
            .textContentType(.username)
            .auraTextInputAutocapitalization(.never)
            .auraAutocorrectionDisabled()
        SecureField("Password", text: $password)
            .textContentType(.password)
            .auraOnChange(of: password) { _, value in
                if value.isEmpty {
                    KeychainHelper.delete(for: LyricsOnServer.passwordAccount)
                } else {
                    KeychainHelper.save(password: value, for: LyricsOnServer.passwordAccount)
                }
            }
        Button {
            Task { await test() }
        } label: {
            HStack {
                Text("Test Sign-In")
                Spacer()
                if isTesting { AuraProgressView() }
            }
        }
        .disabled(isTesting)
    }
}
#endif

/// iOS 15's classic List clips a row to its layout box. `auraDisplay` gives itself room
/// by removing that same amount from the bottom, which cut off descenders here. Keep the
/// face and the upward nudge, but leave the bottom layout intact on iOS 15.
private extension View {
    @ViewBuilder
    func auraSettingsTitleFont(_ size: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            auraDisplay(size)
        } else {
            font(AppTypography.display(size))
                .padding(.top, AppTypography.displayBaselineOffset(size))
        }
    }

    /// The newer floating top bar needs its large breathing room; iOS 15 keeps its tabs at
    /// the bottom and only needs this title's original 4/8 spacing.
    @ViewBuilder
    func auraSettingsTitleSpacing() -> some View {
        if #available(iOS 16.0, *) {
            padding(.top, Pad.titleTop)
                .padding(.bottom, Pad.titleBottom)
        } else {
            padding(.top, 4)
                .padding(.bottom, 8)
        }
    }
}

/// The account name with the green seal of a working connection after it.
private struct SealLabelStyle: AuraLabelStyle {
    func makeBody(_ configuration: AuraLabelConfiguration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon.auraForegroundColor(.green)
        }
    }
}

/// One choice of a settings picker. `LocalizedStringKey` keeps every option translated
/// without adding new catalog entries.
private struct AuraSettingOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: LocalizedStringKey
    var id: Value { value }
}

/// A settings choice. Newer systems keep the native picker. iOS 15's picker pushes its
/// options as a bare list with no title and rows that only take their padding into account
/// after a tap, so it gets an explicit page instead: same tap, same value, real chrome.
private struct AuraSettingPicker<Value: Hashable>: View {
    let title: LocalizedStringKey
    let options: [AuraSettingOption<Value>]
    @Binding var selection: Value

    var body: some View {
        if #available(iOS 16.0, *) {
            Picker(title, selection: $selection) {
                ForEach(options) { option in
                    Text(option.title).tag(option.value)
                }
            }
        } else {
            auraNavigationLink {
                AuraSettingOptionList(title: title, options: options, selection: $selection)
            } label: {
                HStack {
                    Text(title)
                    Spacer()
                    Text(options.first { $0.value == selection }?.title ?? "")
                        .auraForegroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// The iOS 15 side of `AuraSettingPicker`. Each row measures its own height with the
/// padding already inside it, so the list is right on the first layout rather than after
/// the first tap. The minimum is the same 56 pt iPhone / 64 pt iPad as the main list.
private struct AuraSettingOptionList<Value: Hashable>: View {
    let title: LocalizedStringKey
    let options: [AuraSettingOption<Value>]
    @Binding var selection: Value
    @Environment(\.appAccentColor) private var accentColor

    private static var rowHeight: CGFloat { BottomChrome.isPad ? 64 : 56 }

    var body: some View {
        List {
            ForEach(options) { option in
                Button {
                    selection = option.value
                } label: {
                    HStack(spacing: 8) {
                        Text(option.title)
                        Spacer(minLength: 8)
                        if option.value == selection {
                            Image(systemName: "checkmark")
                                .auraForegroundColor(accentColor)
                                .auraAccessibilityHidden(true)
                        }
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .auraButtonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.themeGroupedBg)
            }
        }
        .auraListStyle(.insetGrouped)
        .auraSettingsRowHeight()
        .auraScrollContentBackgroundHidden()
        // iPadOS 15 reflects the visible navigation title as the window title in the app
        // switcher. A principal toolbar item keeps the same inline title on this page
        // without renaming the app there.
        .auraToolbar {
            if #available(iOS 14.0, *) {
                AuraToolbarItem(placement: .principal) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
            }
            }
        }
    }
}

/// Each row of the sections it holds slides and fades in at the screen's edges, as the rows of
/// the other tabs do. Rebuilt section by section: wrapped whole, a section stops being one.
private struct EnterRows<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 18.0, *) {
            ForEach(sections: content) { section in
                AuraSection {
                    ForEach(section.content) { $0.scrollEnter() }
                } header: {
                    section.header
                } footer: {
                    section.footer
                }
            }
        } else {
            content
        }
    }
}
