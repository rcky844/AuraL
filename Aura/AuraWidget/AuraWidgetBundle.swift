import SwiftUI
import WidgetKit

@main
struct AuraWidgetBundle: WidgetBundle {
    var body: some Widget {
        NowPlayingWidget()
        if #available(iOS 16.1, *) {
            MusicLiveActivity()
            ReleaseFetchLiveActivity()
        }
    }
}
