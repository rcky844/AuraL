import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - Song Share Sheet

struct SongShareSheet: View {
    let song: Song
    @EnvironmentObject private var player: AudioPlayer
    @Environment(\.auraDismiss) private var dismiss
    @Environment(\.appAccentColor) private var accentColor
    @State private var songLinks: SongLinkService.SongLinks?
    @State private var isLoading = true
    @State private var copiedPlatform: String?
    @State private var shareURL: URL?
    @State private var isRefreshing = false
    /// Measured height of the content, so the sheet fits it exactly instead of
    /// relying on a hard-coded detent that goes stale whenever a row changes.
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        #if os(iOS)
        AuraPlainNavigationStack {
            links
            .auraOnGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { contentHeight = $0 }
            .auraNavigationTitle("")
            .auraNavigationBarTitleDisplayMode(.inline)
            .auraToolbar {
                if #available(iOS 14.0, *) {
                    AuraToolbarItem(placement: .auraTopBarLeading) {
                    Button {
                        refreshForCurrentSong()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline)
                    }
                    .disabled(isRefreshing || isLoading)
                    .opacity(isRefreshing ? 0.5 : 1)
                }
                }
                if #available(iOS 14.0, *) {
                    AuraToolbarItem(placement: .principal) {
                    Text("Share").font(.headline)
                }
                }
                if #available(iOS 14.0, *) {
                    AuraToolbarItem(placement: .auraTopBarTrailing) {
                    Button("Done") { dismiss() }
                }
                }
            }
            .sheet(item: $shareURL) { url in
                ShareSheet(activityItems: [url])
            }
        }
        // Chrome around the measured content: inline nav bar, drag indicator, and
        // the home-indicator inset the sheet reserves at the bottom.
        .auraPresentationDetents([.height(max(320, contentHeight + 94))])
        .auraPresentationDragIndicator(.visible)
        .auraPresentationBackground(.ultraThin)
        #else
        // The Mac's sheet: the same rows, with the title above and Done below.
        VStack(spacing: 0) {
            Text("Share").font(.headline).padding(.top, 16)
            links
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 440)
        #endif
    }

    private var links: some View {
        VStack(spacing: 8) {
            if isLoading {
                VStack(spacing: 12) {
                    AuraProgressView()
                    Text("Finding links...")
                        .font(.subheadline)
                        .auraForegroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            } else if let links = songLinks {
                VStack(spacing: 10) {
                    sharePlatformRow(
                        name: "Spotify",
                        icon: "play.circle.fill",
                        iconColor: Color(red: 0.114, green: 0.725, blue: 0.329),
                        link: links.spotify,
                        platform: "spotify"
                    )
                    sharePlatformRow(
                        name: "Apple Music",
                        icon: "music.note",
                        iconColor: .pink,
                        link: links.appleMusic,
                        platform: "appleMusic"
                    )
                    sharePlatformRow(
                        name: "YouTube Music",
                        icon: "play.rectangle.fill",
                        iconColor: .red,
                        link: links.youtubeMusic,
                        platform: "youtubeMusic"
                    )
                    sharePlatformRow(
                        name: "Deezer",
                        icon: "waveform",
                        iconColor: .purple,
                        link: links.deezer,
                        platform: "deezer"
                    )
                    sharePlatformRow(
                        name: "Yandex Music",
                        icon: "y.circle.fill",
                        iconColor: .red,
                        link: links.yandex,
                        platform: "yandex"
                    )

                    Divider().padding(.horizontal, 4)

                    sharePlatformRow(
                        name: auraLocalized("Universal Link"),
                        icon: "link.circle.fill",
                        iconColor: .blue,
                        link: links.pageUrl.map { SongLinkService.PlatformLink(url: $0, isSearch: false) },
                        platform: "universal"
                    )
                }
                .padding(.horizontal)
                .padding(.top, 16)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.title)
                        .auraForegroundColor(.secondary)
                    Text("Song not found on streaming platforms")
                        .font(.subheadline)
                        .auraForegroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            }
        }
        .auraTask {
            let artist = song.artist ?? ""
            songLinks = await SongLinkService.shared.fetchLinks(title: song.title, artist: artist)
            isLoading = false
        }
    }

    /// Open a destination, preferring the platform's own URI scheme when it has one.
    /// Falls back to the web URL if that app isn't installed — `openURL`'s completion
    /// reports whether the system could handle it, so no Info.plist query entry is needed.
    private func open(_ link: SongLinkService.PlatformLink) {
        if let appURL = link.appURL, let scheme = URL(string: appURL) {
            auraOpen(scheme) { accepted in
                if !accepted, let web = URL(string: link.url) { auraOpen(web) }
            }
        } else if let web = URL(string: link.url) {
            auraOpen(web)
        }
    }

    private func refreshForCurrentSong() {
        guard let current = player.currentSong else { return }
        isRefreshing = true
        isLoading = true
        copiedPlatform = nil
        songLinks = nil
        Task {
            songLinks = await SongLinkService.shared.fetchLinks(title: current.title, artist: current.artist ?? "")
            isLoading = false
            isRefreshing = false
        }
    }

    private func sharePlatformRow(name: String, icon: String, iconColor: Color, link: SongLinkService.PlatformLink?, platform: String) -> some View {
        HStack(spacing: 14) {
            // Tapping the row opens the destination itself. The copy and share
            // buttons stay for when you want the URL rather than the page.
            Button {
                if let link { open(link) }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: icon)
                        .font(.auraTitle3)
                        .auraForegroundColor(iconColor)
                        .frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name)
                            .font(.subheadline.weight(.medium))
                        // These platforms have no key-less lookup, so the link opens a
                        // search rather than the song itself — say so instead of implying
                        // we resolved it.
                        if link?.isSearch == true {
                            Text("Opens a search")
                                .font(.auraCaption2)
                                .auraForegroundColor(Color.auraTertiary)
                        }
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .auraButtonStyle(.plain)
            .disabled(link == nil)

            if let link {
                // Copy button
                Button {
                    #if os(iOS)
                    UIPasteboard.general.string = link.url
                    #else
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(link.url, forType: .string)
                    #endif
                    copiedPlatform = platform
                    ToastManager.shared.show(auraLocalized("Copied \(name) link"), icon: "doc.on.doc")
                } label: {
                    Image(systemName: copiedPlatform == platform ? "checkmark.circle.fill" : "doc.on.doc")
                        .font(.subheadline)
                        .auraForegroundColor(copiedPlatform == platform ? .green : accentColor)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                // Native iOS share button
                #if os(iOS)
                Button {
                    if let url = URL(string: link.url) {
                        shareURL = url
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.subheadline)
                        .auraForegroundColor(accentColor)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                #else
                if let url = URL(string: link.url) {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline)
                            .auraForegroundColor(accentColor)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .auraButtonStyle(.plain)
                }
                #endif
            } else {
                Text("Not available")
                    .font(.caption)
                    .auraForegroundColor(Color.auraTertiary)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        #if os(iOS)
        .background(Color(.systemGray6).opacity(0.5))
        #else
        .background(Color.auraQuinary)
        #endif
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .opacity(link == nil ? 0.4 : 1.0)
    }
}

/// Items for the iOS 15 share sheet, which takes UIKit objects rather than `Transferable`.
struct AuraShareItems: Identifiable {
    let id = UUID()
    let items: [Any]
}

#if os(iOS)
// UIKit share sheet wrapper
struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
