import SwiftUI
import WidgetKit

/// WidgetKit starts on iOS 14. Nesting the `@main` bundle inside an unavailable holder lets
/// the iOS 13 build compile without changing the widget target's deployment target, while
/// WidgetKit still finds the entry point on every system that can run it.
@available(iOS 14.0, iOSApplicationExtension 14.0, *)
struct AuraWidgetBundleHolder {
    @main
    struct AuraWidgetBundle: WidgetBundle {
        var body: some Widget {
            NowPlayingWidget()
            if #available(iOS 16.1, iOSApplicationExtension 16.1, *) {
                MusicLiveActivity()
                ReleaseFetchLiveActivity()
            }
        }
    }
}
