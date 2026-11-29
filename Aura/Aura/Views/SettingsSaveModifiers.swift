import SwiftUI

// MARK: - Settings Save Modifier

private struct SettingsSaveModifier1: ViewModifier {
    @AuraStateObject private var s = AppSettings.shared
    func body(content: Content) -> some View {
        content
            .auraOnChange(of: s.streamingQuality) { _, _ in s.save() }
            .auraOnChange(of: s.cellularQuality) { _, _ in s.save() }
            .auraOnChange(of: s.scrobbleEnabled) { _, _ in s.save() }
            // Re-applied at once, so the toggle is heard on the song already playing.
            .auraOnChange(of: s.replayGain) { _, _ in s.save(); AudioPlayer.shared.applyOutputVolume() }
            .auraOnChange(of: s.scrobbleThreshold) { _, _ in s.save() }
            .auraOnChange(of: s.crossfadeSeconds) { _, _ in s.save() }
            .auraOnChange(of: s.cacheEnabled) { _, _ in s.save() }
            .auraOnChange(of: s.cacheMaxSize) { _, _ in s.save() }
    }
}

private struct SettingsSaveModifier2: ViewModifier {
    @AuraStateObject private var s = AppSettings.shared
    func body(content: Content) -> some View {
        content
            .auraOnChange(of: s.downloadQuality) { _, _ in s.save() }
            .auraOnChange(of: s.offlineMode) { _, _ in s.save() }
            .auraOnChange(of: s.betaFeaturesEnabled) { _, _ in s.save() }
            .auraOnChange(of: s.listenbrainzUsername) { _, _ in s.save() }
    }
}

private struct SettingsSaveModifier3: ViewModifier {
    @AuraStateObject private var s = AppSettings.shared
    func body(content: Content) -> some View {
        content
            .auraOnChange(of: s.externalServiceURL) { _, _ in s.save() }
            .auraOnChange(of: s.externalServicePort) { _, _ in s.save() }
            .auraOnChange(of: s.showStatsOnHome) { _, _ in s.save() }
            .auraOnChange(of: s.homeTitleStyle) { _, _ in s.save() }
            .auraOnChange(of: s.homeCustomTitle) { _, _ in s.save() }

            .auraOnChange(of: s.appLanguage) { _, _ in s.save() }
            .auraOnChange(of: s.appAccentColor) { _, _ in s.save() }
            .auraOnChange(of: s.customAccentRGB) { _, _ in s.save() }
            .auraOnChange(of: s.activeTheme) { _, _ in s.save() }
            .auraOnChange(of: s.eqPreset) { _, _ in s.save() }
            .auraOnChange(of: s.eqCustomBands) { _, _ in s.save() }
            .auraOnChange(of: s.showUpNext) { _, _ in s.save() }
            .auraOnChange(of: s.showPlayCounts) { _, _ in s.save() }
            .auraOnChange(of: s.homeSectionOrder) { _, _ in s.save() }
            .auraOnChange(of: s.selectedMusicFolderIds) { _, _ in
                s.save()
                // What was loaded belongs to the old folders.
                SongsCache.shared.invalidateAll()
                Task { await MixGenerator.shared.generate() }
            }
    }
}

private struct SettingsSaveModifier4: ViewModifier {
    @AuraStateObject private var s = AppSettings.shared
    func body(content: Content) -> some View {
        content
            .auraOnChange(of: s.appearanceMode) { _, _ in s.save() }
            .auraOnChange(of: s.landscapeClockEnabled) { _, _ in s.save() }
            .auraOnChange(of: s.displayFont) { _, _ in s.save() }
            .auraOnChange(of: s.betaKaraokeLyrics) { _, _ in s.save() }
            .auraOnChange(of: s.lyricsOffset) { _, _ in s.save() }
            .auraOnChange(of: s.alphaAutoHideToolbar) { _, _ in s.save() }
            .auraOnChange(of: s.wrappedShowOnHome) { _, _ in s.save() }
            .auraOnChange(of: s.radarEnabled) { _, _ in s.save() }
            // Last.fm username/key are NOT auto-saved here: the Last.fm section owns an
            // explicit Save button that validates the key before persisting.
    }
}

extension View {
    func onChangeSettings() -> some View {
        self.modifier(SettingsSaveModifier1())
            .modifier(SettingsSaveModifier2())
            .modifier(SettingsSaveModifier3())
            .modifier(SettingsSaveModifier4())
    }
}
