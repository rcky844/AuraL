import AppIntents

// Live Activities are the phone's; the Mac gets the Shortcuts below.
#if os(iOS)
@available(iOS 17.0, iOSApplicationExtension 17.0, *)
struct PlayPauseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Play or Pause"
    static var description: IntentDescription = "Toggles playback"
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run { AudioPlayer.shared.togglePlayPause() }
        #endif
        return .result()
    }
}

@available(iOS 17.0, iOSApplicationExtension 17.0, *)
struct NextTrackIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Next Track"
    static var description: IntentDescription = "Skips to next track"
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run { AudioPlayer.shared.next() }
        #endif
        return .result()
    }
}

@available(iOS 17.0, iOSApplicationExtension 17.0, *)
struct PreviousTrackIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Previous Track"
    static var description: IntentDescription = "Goes to previous track"
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run { AudioPlayer.shared.previous() }
        #endif
        return .result()
    }
}

/// The widget's heart. Runs in the app, like the transport above.
@available(iOS 17.0, iOSApplicationExtension 17.0, *)
struct FavoriteIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Favourite Current Song"
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run { AudioPlayer.shared.toggleFavorite() }
        #endif
        return .result()
    }
}
#endif

// MARK: - Siri App Shortcuts (app target only)
//
// Discoverable AppIntents + an AppShortcutsProvider so playback can be driven
// hands-free: "Hey Siri, pause Aura", "next track in Aura", "shuffle Aura".
// Kept out of the widget target, which uses the LiveActivityIntents above.
#if !WIDGET_EXTENSION

// The intents that start audio from cold use `AudioStartingIntent`, the iOS 16 form of
// the audio intent protocol. The controls that only alter existing playback use plain
// `AppIntent`: `AudioPlaybackIntent` is iOS 17-only, and the single app shortcut provider
// must expose every phrase from iOS 16 onward.
//
// `openAppWhenRun` stays false throughout: bringing the app to the front to press play is
// exactly what asking out loud was meant to avoid.

/// The only one that can answer from cold, hence `AudioStartingIntent`.
@available(iOS 16.0, *)
struct SiriPlayIntent: AudioStartingIntent {
    static var title: LocalizedStringResource = "Play Music"
    static var description = IntentDescription("Resumes Aura, or starts something if nothing is loaded.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        await AudioPlayer.shared.playSomething()
        return .result()
    }
}

@available(iOS 16.0, *)
struct SiriPlayPauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Play or Pause"
    static var description = IntentDescription("Toggles playback in Aura.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        await MainActor.run { AudioPlayer.shared.togglePlayPause() }
        return .result()
    }
}

@available(iOS 16.0, *)
struct SiriNextTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Track"
    static var description = IntentDescription("Skips to the next track in Aura.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        await MainActor.run { AudioPlayer.shared.next() }
        return .result()
    }
}

@available(iOS 16.0, *)
struct SiriPreviousTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Track"
    static var description = IntentDescription("Goes to the previous track in Aura.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        await MainActor.run { AudioPlayer.shared.previous() }
        return .result()
    }
}

@available(iOS 16.0, *)
struct SiriShuffleIntent: AppIntent {
    static var title: LocalizedStringResource = "Shuffle"
    static var description = IntentDescription("Toggles shuffle in Aura.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        await MainActor.run { AudioPlayer.shared.toggleShuffle() }
        return .result()
    }
}

@available(iOS 16.0, *)
struct SiriRepeatIntent: AppIntent {
    static var title: LocalizedStringResource = "Repeat"
    static var description = IntentDescription("Cycles repeat in Aura: off, all, then one.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        await MainActor.run { AudioPlayer.shared.cycleRepeat() }
        return .result()
    }
}

/// Your favourite songs, shuffled — the one thing worth asking for by voice with no name
/// to give, at the wheel especially.
@available(iOS 16.0, *)
struct SiriPlayFavouritesIntent: AudioStartingIntent {
    static var title: LocalizedStringResource = "Play Favourites"
    static var description = IntentDescription("Shuffles your favourite songs in Aura.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        guard let server = ServerManager.shared.currentServer else { throw AuraIntentError.noServer }
        guard let starred = try? await SubsonicClient.shared.getStarred2(server: server) else {
            throw AuraIntentError.unreachable
        }
        let songs = starred.song ?? []
        guard !songs.isEmpty else { throw AuraIntentError.empty(NSLocalizedString("Favourites", comment: "")) }
        await MainActor.run { AudioPlayer.shared.playShuffled(songs, source: .favorites) }
        return .result()
    }
}

/// Favouriting touches the library, not the audio session, so a plain `AppIntent` is the
/// honest conformance — claiming playback rights it does not need would be worse, not safer.
@available(iOS 16.0, *)
struct SiriFavouriteIntent: AppIntent {
    static var title: LocalizedStringResource = "Favourite Current Song"
    static var description = IntentDescription("Adds the song playing in Aura to your favourites.")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        await MainActor.run { AudioPlayer.shared.toggleFavorite() }
        return .result()
    }
}

/// App Shortcuts arrived in iOS 16, and the metadata extractor allows only one provider
/// with a literal list of `AppShortcut(...)` calls. The playback controls use the iOS 16
/// `AppIntent` conformance so every shortcut here is available from the same OS.
@available(iOS 16.0, *)
struct AuraAppShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SiriFavouriteIntent(),
            phrases: [
                "Favourite this in \(.applicationName)",
                "Favorite this song in \(.applicationName)",
                "Like this in \(.applicationName)"
            ],
            shortTitle: "Favourite",
            systemImageName: "heart.fill"
        )
        AppShortcut(
            intent: SiriPlayIntent(),
            phrases: [
                "Play \(.applicationName)",
                "Play music on \(.applicationName)",
                "Start \(.applicationName)"
            ],
            shortTitle: "Play",
            systemImageName: "play.fill"
        )
        // A spoken phrase resolves its parameter only against the values supplied
        // beforehand, which is why playlists and recent albums work by voice while
        // the library at large does not.
        AppShortcut(
            intent: PlayPlaylistIntent(),
            phrases: [
                "Play \(\.$playlist) in \(.applicationName)",
                "Play the \(\.$playlist) playlist in \(.applicationName)"
            ],
            shortTitle: "Play Playlist",
            systemImageName: "music.note.list"
        )
        AppShortcut(
            intent: PlayAlbumIntent(),
            phrases: [
                "Play the album \(\.$album) in \(.applicationName)",
                "Play \(\.$album) album in \(.applicationName)"
            ],
            shortTitle: "Play Album",
            systemImageName: "square.stack"
        )
        AppShortcut(
            intent: SiriPlayFavouritesIntent(),
            phrases: [
                "Play my favourites in \(.applicationName)",
                "Play my favorites in \(.applicationName)",
                "Shuffle my favourites in \(.applicationName)",
                "Shuffle my favorites in \(.applicationName)"
            ],
            shortTitle: "Favourites",
            systemImageName: "heart.circle.fill"
        )
        AppShortcut(
            intent: SiriPlayPauseIntent(),
            phrases: [
                "Play or pause \(.applicationName)",
                "Pause \(.applicationName)",
                "Resume \(.applicationName)"
            ],
            shortTitle: "Play / Pause",
            systemImageName: "playpause.fill"
        )
        AppShortcut(
            intent: SiriNextTrackIntent(),
            phrases: [
                "Skip in \(.applicationName)",
                "Next track in \(.applicationName)",
                "Play the next song in \(.applicationName)"
            ],
            shortTitle: "Next Track",
            systemImageName: "forward.fill"
        )
        AppShortcut(
            intent: SiriPreviousTrackIntent(),
            phrases: [
                "Previous track in \(.applicationName)",
                "Go back a track in \(.applicationName)"
            ],
            shortTitle: "Previous Track",
            systemImageName: "backward.fill"
        )
        AppShortcut(
            intent: SiriShuffleIntent(),
            phrases: [
                "Shuffle \(.applicationName)",
                "Toggle shuffle in \(.applicationName)"
            ],
            shortTitle: "Shuffle",
            systemImageName: "shuffle"
        )
        AppShortcut(
            intent: SiriRepeatIntent(),
            phrases: [
                "Repeat in \(.applicationName)",
                "Change repeat in \(.applicationName)"
            ],
            shortTitle: "Repeat",
            systemImageName: "repeat"
        )
    }
}

#endif
