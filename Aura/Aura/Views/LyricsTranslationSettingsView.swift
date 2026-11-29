import SwiftUI

/// Lyrics translation: the reader's own Gemini key, set up in a minute, then checked.
///
/// Gemini is the only translator. Without a key nothing is translated, so this screen is
/// mostly a setup: what it gives, three steps to a free key, a field that takes a paste.
struct LyricsTranslationSettingsView: View {
    #if os(macOS)
    private static let onMac = true
    #else
    private static let onMac = false
    #endif

    private enum Check: Equatable {
        case idle, checking, works
        case failed(String)
    }

    @State private var key = ""
    @State private var hasKey = GeminiLyricsTranslator.isConfigured
    @State private var check: Check = .idle
    @Environment(\.appAccentColor) private var accentColor

    private static let keyPage = URL(string: "https://aistudio.google.com/apikey")!

    /// "French": the language translations are written in, the iPhone's own.
    private var targetName: String {
        let target = LyricsTranslator.target
        return Locale.current.localizedString(forLanguageCode: target.code)?
            .localizedCapitalized ?? target.identifier
    }

    var body: some View {
        Form {
            AuraSection {
                header
            }
            .listRowBackground(Color.clear)

            if hasKey {
                keySection
            } else {
                setupSection
            }

            AuraSection {
                auraLabeledContent("Translated Into", value: targetName)
            } footer: {
                Text(Self.onMac ? LocalizedStringKey("Your Mac's language. Songs already in it aren't translated.") : LocalizedStringKey("Your iPhone's language. Songs already in it aren't translated."))
            }

            AuraSection {
                AuraLabel("Only the lyrics you translate go to Google, with the song's title and artist.",
                      systemImage: "text.quote")
                AuraLabel(Self.onMac ? LocalizedStringKey("A song translated once is kept on this Mac, and comes back offline.") : LocalizedStringKey("A song translated once is kept on this iPhone, and comes back offline."),
                      systemImage: "arrow.down.circle")
                AuraLabel(Self.onMac ? LocalizedStringKey("The key stays in this Mac's Keychain.") : LocalizedStringKey("The key stays in this iPhone's Keychain."), systemImage: "key")
            } header: {
                Text("Privacy")
            } footer: {
                Text("On Google's free tier, what you send may be used to improve Google's products.")
            }
        }
        #if os(iOS)
        .endsAboveBottomChrome()
        .auraSettingsRowHeight()
        .auraNavigationBarTitleDisplayMode(.inline)
        #else
        .formStyle(.grouped)
        #endif
        .auraNavigationTitle("Lyrics Translation")
    }

    // MARK: What it is

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "translate")
                .font(.system(size: 30, weight: .semibold))
                .auraForegroundColor(.white)
                .frame(width: 64, height: 64)
                .background(headerBackground)
            Text("Every Line, Understood")
                .font(.auraTitle3.weight(.semibold))
            Text("Gemini reads the whole song before translating it, so the meaning comes through: idioms, double negatives, slang and creoles. Each translation sits under its sung line.")
                .font(.subheadline)
                .auraForegroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    /// `Color.gradient` starts on iOS 16; the flat accent keeps the same badge below that.
    @ViewBuilder
    private var headerBackground: some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(accentColor.gradient)
        } else {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(accentColor)
        }
    }

    // MARK: No key yet

    private var setupSection: some View {
        AuraSection {
            step(1) {
                AuraLink(destination: Self.keyPage) {
                    HStack {
                        Text("Open Google AI Studio")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.footnote.weight(.semibold))
                    }
                }
            }
            step(2) {
                Text(Self.onMac ? LocalizedStringKey("Sign in, click **Create API key**, then copy it.") : LocalizedStringKey("Sign in, tap **Create API key**, then copy it."))
            }
            step(3) {
                HStack(spacing: 10) {
                    SecureField("Paste the key", text: $key)
                        #if os(iOS)
                        .auraTextInputAutocapitalization(.never)
                        #endif
                        .auraAutocorrectionDisabled()
                        .auraOnSubmit(save)
                    // Pastes without the system's "Allow Paste" prompt, and saves at once.
                    AuraPasteButton { pasted in
                        Task { @MainActor in
                            key = pasted
                            save()
                        }
                    }
                }
            }
            Button("Save the Key", action: save)
                .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } header: {
            Text("Set Up — Free, About a Minute")
        } footer: {
            Text("A Google account is all it takes: no card, no subscription.")
        }
    }

    /// A numbered step of the setup.
    private func step<Content: View>(_ number: Int, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.footnote.weight(.bold))
                .auraForegroundColor(accentColor)
                .frame(width: 22, height: 22)
                .auraBackground(accentColor.opacity(0.15), in: Circle())
            content()
        }
    }

    // MARK: With a key

    private var keySection: some View {
        AuraSection {
            checkRow
            Button("Check the Key") { Task { await runCheck() } }
                .disabled(check == .checking)
            Button("Remove the Key", role: AuraButtonRole.destructive) {
                GeminiLyricsTranslator.removeKey()
                hasKey = false
                check = .idle
            }
        } header: {
            Text("Gemini")
        } footer: {
            Text(Self.onMac ? LocalizedStringKey("Click the translate button beside the lyrics to show or hide the translation.") : LocalizedStringKey("Tap the translate button above the lyrics to show or hide the translation."))
        }
    }

    @ViewBuilder
    private var checkRow: some View {
        switch check {
        case .idle:
            AuraLabel("Key saved", systemImage: "key.fill")
        case .checking:
            HStack {
                Text("Checking…")
                Spacer()
                AuraProgressView()
            }
        case .works:
            AuraLabel("Ready: lyrics will be translated", systemImage: "checkmark.circle.fill")
                .auraForegroundColor(.green)
        case .failed(let reason):
            AuraLabel(reason, systemImage: "exclamationmark.triangle.fill")
                .auraForegroundColor(.orange)
        }
    }

    private func save() {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        GeminiLyricsTranslator.save(key: trimmed)
        key = ""
        hasKey = GeminiLyricsTranslator.isConfigured
        Task { await runCheck() }
    }

    private func runCheck() async {
        check = .checking
        do {
            try await GeminiLyricsTranslator.check()
            check = .works
        } catch {
            check = .failed(error.localizedDescription)
        }
    }
}
