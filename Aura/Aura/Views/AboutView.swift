import StoreKit
import SwiftUI
import UIKit

// MARK: - About

struct AboutView: View {
    private var accent: Color { Color.appAccent }

    /// Single source of truth for outbound links — edit here when the repo goes public.
    fileprivate enum Links {
        static let github = URL(string: "https://github.com/adrbn/aura")!
        static let review = URL(string: "https://apps.apple.com/app/id6818241470?action=write-review")!
        static let kofi = URL(string: "https://ko-fi.com/adrbn")!
        static let site = URL(string: "https://aura.adrbn.dev")!
        static let privacy = URL(string: "https://aura.adrbn.dev/privacy")!
    }

    /// "1.0.0 · build 181" — marketing version + build, read live from the bundle (never hardcoded).
    private var versionString: String { SettingsView.appVersion }

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                hero
                descriptionCard
                featureCard
                linksCard
                supportersCard
                contributorsCard
                footer
            }
            .padding(.horizontal, 20)
            // Clear the floating mini-player + tab bar so the footer can scroll fully
            // into view and be read — otherwise the last line sits under the now-playing bar.
            .padding(.bottom, 150 + BottomChrome.shared.cardInset)
        }
        .auraScrollIndicatorsHidden()
        .auraScrollContentBackgroundHidden()
        .background(Color.themeBg)
        .auraNavigationTitle("about")
        .auraNavigationBarTitleDisplayMode(.inline)
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 10) {
            // Use the loadable 1024px asset — NOT UIImage(named: "AppIcon"), which asserts
            // (crashes) when you try to instantiate the app-icon set directly. Mirrors Onboarding.
            if let icon = UIImage(named: "AppIconLarge") ?? Bundle.main.icon {
                Image(uiImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 104, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 23, style: .continuous)
                            .strokeBorder(.white.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                    // Soft accent halo — echoes the splash's aurora. As a *background* it
                    // glows behind the icon without inflating the layout box (the old ZStack
                    // was 150pt tall, leaving a dead gap under the icon). Keeps the icon
                    // tucked close to the wordmark below.
                    .background(
                        Circle()
                            .fill(accent.opacity(0.22))
                            .frame(width: 150, height: 150)
                            .blur(radius: 42)
                    )
                    .padding(.top, 24)
            }

            Text("aura")
                .font(AppTypography.display(44, relativeTo: .largeTitle))
                .auraForegroundColor(.primary)

            Text("Your music. Your server.")
                .font(.subheadline)
                .auraForegroundColor(.secondary)

            // Tap to copy — makes it trivial to paste the exact build into a bug report.
            Button {
                UIPasteboard.general.string = "Aura \(versionString)"
                ToastManager.shared.show(auraLocalized("Version copied"), icon: "doc.on.doc")
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").font(.auraCaption2)
                    Text("Version \(versionString)").font(.caption.weight(.medium))
                }
                .auraForegroundColor(accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .auraBackground(accent.opacity(0.12), in: Capsule())
            }
            .auraButtonStyle(.plain)
            .padding(.top, 2)
        }
    }

    // MARK: Description

    private var descriptionCard: some View {
        card {
            Text("Aura is a native SwiftUI client for the Navidrome or Subsonic library you host yourself. No ads, no tracking, no cloud in between.")
                .font(.subheadline)
                .auraForegroundColor(.secondary)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Features

    private var featureCard: some View {
        card(padding: 4) {
            VStack(spacing: 0) {
                featureRow(icon: "swift", title: "Native & fast",
                           subtitle: "Built entirely in SwiftUI for iOS 26.")
                rowDivider
                featureRow(icon: "externaldrive.connected.to.line.below", title: "Your server, your rules",
                           subtitle: "Streams straight from your Navidrome / Subsonic.")
                rowDivider
                featureRow(icon: "quote.bubble", title: "Synced lyrics",
                           subtitle: "Time-synced from your server, LRCLIB as backup.")
                rowDivider
                featureRow(icon: "car.fill", title: "CarPlay",
                           subtitle: "Your mixes, playlists and albums in the car.")
                rowDivider
                featureRow(icon: "arrow.down.circle", title: "Offline downloads",
                           subtitle: "Keep your music for the road, no signal needed.")
                rowDivider
                featureRow(icon: "waveform", title: "Siri",
                           subtitle: "Ask for an artist, an album, a song or a playlist by name.")
            }
        }
    }

    // MARK: Links

    private var linksCard: some View {
        card(padding: 4) {
            VStack(spacing: 0) {
                linkRow(icon: .symbol("star.fill"),
                        title: "Rate Aura", detail: "App Store", url: Links.review)
                rowDivider
                linkRow(icon: .asset("GitHubMark"),
                        title: "Source & updates", detail: "GitHub", url: Links.github)
                rowDivider
                linkRow(icon: .symbol("cup.and.saucer.fill"),
                        title: "Support Aura", detail: "Ko-fi", url: Links.kofi)
                rowDivider
                linkRow(icon: .symbol("globe"),
                        title: "Website", detail: "aura.adrbn.dev", url: Links.site)
                rowDivider
                linkRow(icon: .symbol("hand.raised.fill"),
                        title: "Privacy Policy", detail: nil, url: Links.privacy)
            }
        }
    }

    // MARK: Supporters

    /// Ko-fi supporters who gave for Aura, under the name they chose to show there.
    private static let supporters = ["Greg", "DummyHead"]

    private var supportersCard: some View {
        card {
            VStack(alignment: .leading, spacing: 6) {
                AuraLabel("Supporters", systemImage: "heart.fill")
                    .font(.subheadline.weight(.semibold))
                    .auraForegroundColor(accent)
                Text("Their coffees keep Aura going.")
                    .font(.caption)
                    .auraForegroundColor(.secondary)
                Text(Self.supporters.joined(separator: " · "))
                    .font(.subheadline.weight(.medium))
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Contributors

    /// People whose pull requests are in Aura, under their GitHub name.
    private static let contributors = ["Wai Han (waihankan)"]

    private var contributorsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 6) {
                AuraLabel("Contributors", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .auraForegroundColor(accent)
                Text("Their code is part of Aura.")
                    .font(.caption)
                    .auraForegroundColor(.secondary)
                Text(Self.contributors.joined(separator: " · "))
                    .font(.subheadline.weight(.medium))
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 4) {
            Text("Crafted with care in Italy")
                .font(.caption)
                .auraForegroundColor(.secondary)
            // The OFL requires the licence to travel with the software. Vavin-OFL.txt ships
            // in the bundle; this is the visible acknowledgement that goes with it.
            Text("Typeset in Vavin — SIL Open Font License 1.1")
                .font(.auraCaption2)
                .auraForegroundColor(Color.auraTertiary)
            Text("© 2026 · Made for people who own their music")
                .font(.auraCaption2)
                .auraForegroundColor(Color.auraTertiary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: Building blocks

    private var rowDivider: some View {
        Divider()
            .overlay(Color.primary.opacity(0.06))
            .padding(.leading, 58)
    }

    private func featureRow(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            iconBadge(icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).auraForegroundColor(.primary)
                Text(subtitle).font(.caption).auraForegroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
    }

    /// A row's glyph: an SF Symbol, or an image of the catalog for a mark the system lacks.
    private enum Glyph {
        case symbol(String)
        case asset(String)
    }

    private func linkRow(icon: Glyph, title: LocalizedStringKey, detail: String?, url: URL) -> some View {
        AuraLink(destination: url) {
            HStack(spacing: 14) {
                switch icon {
                case .symbol(let name): iconBadge(name)
                case .asset(let name): iconBadge(image: Image(name))
                }
                Text(title).font(.subheadline.weight(.medium)).auraForegroundColor(.primary)
                Spacer(minLength: 0)
                if let detail {
                    Text(detail).font(.caption).auraForegroundColor(.secondary)
                }
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .auraForegroundColor(Color.auraTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .auraButtonStyle(.plain)
    }

    private func iconBadge(_ systemName: String) -> some View {
        iconBadge(image: Image(systemName: systemName))
    }

    private func iconBadge(image: Image) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(accent.opacity(0.15))
                .frame(width: 34, height: 34)
            image
                .resizable()
                .scaledToFit()
                .frame(width: 17, height: 17)
                .font(.system(size: 15, weight: .semibold))
                .auraForegroundColor(accent)
        }
    }

    private func card<Content: View>(padding: CGFloat = 18, @ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .auraMaterialBackground(AuraMaterial.ultraThin, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }
}

// MARK: - Support prompt

/// Asks for a coffee on Ko-fi once 50 songs have been listened to, then at most every 60
/// days, or a year later once the coffee button was tapped. App Review lets a free app point
/// to an outside payment only on the US storefront, so the App Store build asks there alone
/// and everywhere else keeps to the About page's link. Builds outside the App Store ask
/// everyone, as the Mac app does.
@MainActor final class SupportPrompt: ObservableObject {
    static let shared = SupportPrompt()
    @Published var isShown = false
    /// One ask per launch at most, the rating prompt included.
    @Published var askedThisLaunch = false

    var isShownBinding: Binding<Bool> {
        Binding(get: { self.isShown }, set: { self.isShown = $0 })
    }

    private static let nextKey = "supportPromptNext"

    func showIfDue() {
        let defaults = UserDefaults.standard
        guard !askedThisLaunch, !isShown,
              defaults.integer(forKey: "reviewPromptPlays") >= 50,
              Date() >= (defaults.object(forKey: Self.nextKey) as? Date ?? .distantPast)
        else { return }
        askedThisLaunch = true
        Task {
            #if APPSTORE_BUILD
            guard await Storefront.current?.countryCode == "USA" else { return }
            #endif
            // The sheet can become due while the full-screen player is opening; asking
            // over it on iOS 15 can leave both presentations fighting for the window.
            guard !AudioPlayer.shared.isShowingNowPlaying else { return }
            isShown = true
        }
    }

    func postpone(days: Int) {
        UserDefaults.standard.set(Date().addingTimeInterval(Double(days) * 86_400), forKey: Self.nextKey)
    }
}

struct SupportCard: View {
    @Environment(\.auraDismiss) private var dismiss
    @State private var height: CGFloat = 320

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enjoying Aura?")
                .font(.auraTitle2.bold())
            Text("Aura is free, with no ads, no tracking and no subscription, and made by one person. Just keeping it on the App Store costs $99 a year. If it has become your music player, a coffee keeps it going.")
                .font(.subheadline)
                .auraForegroundColor(.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 4) {
                Button {
                    SupportPrompt.shared.postpone(days: 365)
                    auraOpen(AboutView.Links.kofi)
                    dismiss()
                } label: {
                    AuraLabel("Buy a Coffee on Ko-fi", systemImage: "cup.and.saucer.fill")
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .auraForegroundColor(.black)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .auraBackground(Color.appAccent, in: Capsule())
                        .contentShape(Capsule())
                }
                .auraButtonStyle(.plain)
                Button { dismiss() } label: {
                    Text("Later")
                        .font(.body.weight(.medium))
                        .auraForegroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .auraButtonStyle(.plain)
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraOnGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .auraPresentationDetents([.height(height)])
        .auraPresentationSizingFitted()
        .auraPresentationBackground(Color.themeBg)
        // Counted from when it shows: a sheet that could not open does not cost two months.
        .onAppear { SupportPrompt.shared.postpone(days: 60) }
    }
}
