import ActivityKit
import Foundation
import SwiftUI
import UIKit

@available(iOS 16.1, iOSApplicationExtension 16.1, *)
struct MusicPlaybackAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var isPlaying: Bool
        var songTitle: String
        var artist: String
        var album: String
        var elapsed: Double
        var duration: Double
        var coverArtURL: String?
    }

    var songId: String
}

/// What the Home Screen widget shows: the app writes it, the widget reads it, through the
/// App Group both share (group.<app bundle id>).
struct NowPlayingSnapshot: Codable, Equatable {
    var songId: String
    var title: String
    var artist: String
    var isPlaying: Bool
    /// Optional so a snapshot saved by an older build still decodes.
    var isFavorite: Bool? = nil

    static let widgetKind = "NowPlayingWidget"

    private static var groupID: String {
        var id = Bundle.main.bundleIdentifier ?? ""
        if id.hasSuffix(".widget") { id.removeLast(".widget".count) }
        return "group." + id
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: groupID) }

    static var coverURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("nowplaying-cover.jpg")
    }

    /// The app's accent for the Live Activities, which can't read the app's settings.
    static var accent: Color {
        guard let c = defaults?.array(forKey: "accentRGB") as? [Double], c.count == 3 else { return .pink }
        return Color(.sRGBLinear, red: c[0], green: c[1], blue: c[2])
    }

    static func saveAccent(_ color: Color) {
        // Widgets start on iOS 14; there is nothing on iOS 13 to write the accent for.
        guard #available(iOS 14.0, iOSApplicationExtension 14.0, *) else { return }
        // This file is shared with the widget target, which does not compile the app's
        // LegacyGlass helpers.
        let ui = UIColor(color)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        ui.getRed(&red, green: &green, blue: &blue, alpha: nil)
        defaults?.set([Double(red), Double(green), Double(blue)], forKey: "accentRGB")
    }

    static func load() -> NowPlayingSnapshot? {
        guard let data = defaults?.data(forKey: "nowPlaying") else { return nil }
        return try? JSONDecoder().decode(NowPlayingSnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults?.set(data, forKey: "nowPlaying")
    }
}
