import SwiftUI

/// Settings ▸ Made For You: which mixes the Home shelf makes, from which genres, and how
/// long they run. Leaving the page rebuilds the shelf if anything changed.
struct MadeForYouSettingsView: View {
    @EnvironmentObject private var serverManager: ServerManager
    @AuraAppStorage(MixPreferences.timeOfDayKey) private var timeOfDay = true
    @AuraAppStorage(MixPreferences.genreMixesKey) private var genreMixes = true
    @AuraAppStorage(MixPreferences.discoverKey) private var discover = true
    @AuraAppStorage(MixPreferences.genresKey) private var genresRaw = ""
    @AuraAppStorage(MixPreferences.lengthKey) private var length = 50
    @AuraAppStorage(MixPreferences.excludedGenresKey) private var excludedRaw = ""
    @AuraAppStorage(MixPreferences.moodKey(.chill)) private var chill = true
    @AuraAppStorage(MixPreferences.moodKey(.focus)) private var focus = true
    @AuraAppStorage(MixPreferences.moodKey(.feelGood)) private var feelGood = true
    @AuraAppStorage(MixPreferences.moodKey(.energy)) private var energy = true
    @State private var serverGenres: [GenreEntry] = []
    @State private var allGenres: [String] = []
    @State private var signatureOnAppear = ""
    @AuraStateObject private var generator = MixGenerator.shared
    private var accentColor: Color { AppSettings.shared.activeTheme.accentColor }

    private var pickedGenres: [String] {
        genresRaw.split(separator: "\n").map(String.init)
    }

    private var excludedGenres: [String] {
        excludedRaw.split(separator: "\n").map(String.init)
    }

    var body: some View {
        List {
            AuraSection {
                Toggle("Time of Day Mix", isOn: $timeOfDay)
                ForEach(MixGenerator.Mood.allCases, id: \.self) { mood in
                    Toggle(mood.title, isOn: moodBinding(mood))
                }
                Toggle("Genre Mixes", isOn: $genreMixes)
                Toggle("New Discoveries", isOn: $discover)
            } header: {
                Text("Mixes")
            } footer: {
                Text("The time of day mix follows the hour: morning, afternoon, evening or late night.")
            }

            if genreMixes {
                AuraSection {
                    row(auraLocalized("Automatic"), selected: pickedGenres.isEmpty) { genresRaw = "" }
                    ForEach(serverGenres, id: \.value) { genre in
                        row(genre.value, selected: pickedGenres.contains(genre.value)) { toggle(genre.value) }
                    }
                } header: {
                    Text("Genres")
                } footer: {
                    Text("Automatic makes a mix for each of the four genres you play and like most. Tick genres to choose them yourself.")
                }
            }

            AuraSection {
                ForEach(excludedGenres, id: \.self) { genre in
                    HStack {
                        Text(genre)
                        Spacer()
                        Button { setExcluded(genre, false) } label: {
                            Image(systemName: "xmark.circle.fill").auraForegroundColor(.secondary)
                        }
                        .auraButtonStyle(.plain)
                        .auraAccessibilityLabel(Text("Remove"))
                    }
                }
                AuraMenu {
                    ForEach(allGenres.filter { !excludedGenres.contains($0) }, id: \.self) { genre in
                        Button(genre) { setExcluded(genre, true) }
                    }
                } label: {
                    AuraLabel("Leave Out a Genre", systemImage: "minus.circle")
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .disabled(allGenres.isEmpty)
            } header: {
                Text("Left Out of Mixes")
            } footer: {
                Text("Songs in these genres never play in a mix.")
            }

            AuraSection {
                Picker("Songs per Mix", selection: $length) {
                    Text(verbatim: "25").tag(25)
                    Text(verbatim: "50").tag(50)
                    Text(verbatim: "100").tag(100)
                }
                .auraPickerStyle(.segmented)
            } header: {
                Text("Songs per Mix")
            }

            AuraSection {
                Button {
                    Task { await generator.generate() }
                } label: {
                    HStack {
                        AuraLabel("Make New Mixes Now", systemImage: "arrow.clockwise")
                        Spacer()
                        if generator.isGenerating { AuraProgressView() }
                    }
                }
                .disabled(generator.isGenerating)
            } footer: {
                Text("Mixes are made again every eight hours, and when the time of day changes.")
            }
        }
        .endsAboveBottomChrome()
        .auraScrollIndicatorsHidden()
        .auraSettingsRowHeight()
        .auraNavigationTitle("made for you")
        .auraNavigationBarTitleDisplayMode(.inline)
        .auraTint(accentColor)
        .auraTask { await loadGenres() }
        .onAppear { signatureOnAppear = MixPreferences.signature }
        .onDisappear {
            guard MixPreferences.signature != signatureOnAppear else { return }
            Task { await MixGenerator.shared.generate() }
        }
    }

    private func moodBinding(_ mood: MixGenerator.Mood) -> Binding<Bool> {
        switch mood {
        case .chill: return $chill
        case .focus: return $focus
        case .feelGood: return $feelGood
        case .energy: return $energy
        }
    }

    private func row(_ name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(name).auraForegroundColor(.primary)
                Spacer()
                if selected { Image(systemName: "checkmark").auraForegroundColor(accentColor) }
            }
            .contentShape(Rectangle())
        }
        .auraButtonStyle(.plain)
    }

    private func toggle(_ genre: String) {
        var picked = pickedGenres
        if let i = picked.firstIndex(of: genre) { picked.remove(at: i) } else { picked.append(genre) }
        genresRaw = picked.joined(separator: "\n")
    }

    private func setExcluded(_ genre: String, _ excluded: Bool) {
        let kept = excludedGenres.filter { $0 != genre }
        excludedRaw = (excluded ? kept + [genre] : kept).joined(separator: "\n")
    }

    /// The server's genres, biggest first, so the ones worth a mix are at the top; every
    /// genre, A to Z, to leave out.
    private func loadGenres() async {
        // The library read at launch lists them at once; the server then has the last word.
        if allGenres.isEmpty, let local = LibraryIndex.shared.genres { show(local) }
        guard let server = serverManager.currentServer,
              let genres = try? await SubsonicClient.shared.getGenres(server: server) else { return }
        show(genres)
    }

    private func show(_ genres: [GenreEntry]) {
        allGenres = genres.map(\.value).filter { !$0.isEmpty }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        serverGenres = genres
            .filter { ($0.songCount ?? 0) >= 8 && !$0.value.isEmpty }
            .sorted { ($0.songCount ?? 0) > ($1.songCount ?? 0) }
    }
}
