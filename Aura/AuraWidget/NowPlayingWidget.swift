import SwiftUI
import WidgetKit
import AppIntents

/// Home Screen widget: the song Aura is on, its cover, and (medium size) the transport.
/// The app writes the song to the App Group and reloads this widget at each change.
@available(iOS 14.0, iOSApplicationExtension 14.0, *)
struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: NowPlayingSnapshot.widgetKind, provider: NowPlayingProvider()) { entry in
            NowPlayingWidgetView(entry: entry)
        }
        .configurationDisplayName("Now Playing")
        .description("The song playing in Aura.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@available(iOS 14.0, iOSApplicationExtension 14.0, *)
struct NowPlayingEntry: TimelineEntry {
    let date: Date
    let snapshot: NowPlayingSnapshot?
    let cover: UIImage?
}

@available(iOS 14.0, iOSApplicationExtension 14.0, *)
struct NowPlayingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(date: Date(), snapshot: nil, cover: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        completion(Timeline(entries: [currentEntry()], policy: .never))
    }

    private func currentEntry() -> NowPlayingEntry {
        let cover = NowPlayingSnapshot.coverURL.flatMap { UIImage(contentsOfFile: $0.path) }
        return NowPlayingEntry(date: Date(), snapshot: NowPlayingSnapshot.load(), cover: cover)
    }
}

@available(iOS 14.0, iOSApplicationExtension 14.0, *)
struct NowPlayingWidgetView: View {
    let entry: NowPlayingEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemMedium {
                medium
            } else {
                small
            }
        }
        .auraWidgetBackground {
            ZStack {
                Color.black
                if let cover = entry.cover {
                    Image(uiImage: cover)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .blur(radius: 30)
                        .opacity(0.6)
                }
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                coverView(size: 64)
                Spacer(minLength: 0)
                heart.font(.title3)
            }
            Spacer(minLength: 0)
            titles
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            coverView(size: 120)
            VStack(alignment: .leading, spacing: 10) {
                titles
                Spacer(minLength: 0)
                transport
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.snapshot?.title ?? NSLocalizedString("Nothing playing", comment: ""))
                .font(.subheadline.bold())
                .lineLimit(2)
            if let artist = entry.snapshot?.artist {
                Text(artist)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .foregroundColor(.white)
    }

    @ViewBuilder
    private var transport: some View {
        if #available(iOS 17.0, iOSApplicationExtension 17.0, *) {
            HStack(spacing: 22) {
                Button(intent: PreviousTrackIntent()) {
                    Image(systemName: "backward.fill").font(.title3)
                }
                Button(intent: PlayPauseIntent()) {
                    Image(systemName: entry.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                        .font(.title)
                }
                Button(intent: NextTrackIntent()) {
                    Image(systemName: "forward.fill").font(.title3)
                }
                heart.font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundColor(.white)
            .disabled(entry.snapshot == nil)
        } else {
            HStack(spacing: 22) {
                Image(systemName: "backward.fill").font(.title3)
                Image(systemName: entry.snapshot?.isPlaying == true ? "pause.fill" : "play.fill")
                    .font(.title)
                Image(systemName: "forward.fill").font(.title3)
                heart.font(.title3)
            }
            .foregroundColor(.white)
            .opacity(entry.snapshot == nil ? 0.5 : 1)
        }
    }

    @ViewBuilder
    private var heart: some View {
        let on = entry.snapshot?.isFavorite == true
        if #available(iOS 17.0, iOSApplicationExtension 17.0, *) {
            Button(intent: FavoriteIntent()) {
                Image(systemName: on ? "heart.fill" : "heart")
                    .foregroundColor(on ? NowPlayingSnapshot.accent : .white)
            }
            .buttonStyle(.plain)
            .disabled(entry.snapshot == nil)
            .accessibilityLabel("Favourite")
        } else {
            Image(systemName: on ? "heart.fill" : "heart")
                .foregroundColor(on ? NowPlayingSnapshot.accent : .white)
                .opacity(entry.snapshot == nil ? 0.5 : 1)
                .accessibilityLabel("Favourite")
        }
    }

    @ViewBuilder
    private func coverView(size: CGFloat) -> some View {
        Group {
            if let cover = entry.cover {
                Image(uiImage: cover).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.1)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.35))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size > 80 ? 12 : 8))
    }
}


extension View {
    /// Widget container backgrounds start on iOS 17. Older widgets keep the same picture
    /// as an ordinary background.
    @ViewBuilder
    func auraWidgetBackground<Background: View>(
        @ViewBuilder content: () -> Background
    ) -> some View {
        if #available(iOS 17.0, iOSApplicationExtension 17.0, *) {
            containerBackground(for: .widget, content: content)
        } else {
            background(content())
        }
    }
}
