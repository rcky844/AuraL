import SwiftUI
import UIKit

// MARK: - Tab-root big title (in-content, scrolls away — exactly like Home)

/// Chrome for a tab root whose big title is placed as the FIRST scrolling row (via
/// `TabTitleRow`). Hides the native nav bar (no large-title gap), lets content scroll under
/// the status bar — like Home.
/// Because the title is part of the scroll content, content can never overlap it and any
/// trailing control (e.g. a `Menu`) lives in the real hierarchy, so it works normally.
/// Shared top-inset metrics for tab roots.
///
/// Tab roots deliberately opt OUT of the top safe area (`.auraIgnoresSafeArea(.container,
/// edges: .top)`) so content dissolves under the glass strip, then re-add the space by
/// hand via `contentMargins`. A consequence that cost us two wrong fixes: a
/// `.safeAreaInset` for the ConnectionBanner — whether applied outside the TabView or
/// inside a tab — is simply ignored by these views. The banner floats as an overlay, so
/// tab roots must reserve its height HERE or it covers their big title.
///
/// Read these from a view body: they touch @Observable state, so the layout follows the
/// banner appearing/disappearing.
enum TabChrome {
    /// The window's own top safe area (status bar / island). An iPhone Duo keeps its status
    /// bar in a side column and reports none, which would set titles against the very edge.
    static var windowSafeTop: CGFloat {
        max(24, (UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.top) ?? 59)
    }

    /// The window's own bottom safe area (home indicator).
    static var windowSafeBottom: CGFloat {
        (UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.bottom) ?? 34
    }

    /// True when the tab bar stands in a side column (the iPhone Duo's wide screens), so
    /// nothing but the mini player sits along the foot of the screen.
    static var tabBarBeside: Bool {
        let insets = (UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets) ?? .zero
        return insets.left > 0 || insets.right > 0
    }

    /// Height to reserve for the floating ConnectionBanner (0 when it's hidden).
    static var bannerInset: CGFloat { ConnectionBanner.isVisible ? 44 : 0 }

    /// What a tab root should pass to `contentMargins(.top:)`.
    static var contentTop: CGFloat { windowSafeTop + bannerInset }
}

/// The fetch card's room above the mini player, 0 while it's hidden. Pages ignore a bottom
/// inset set around the tabs just as they ignore a top one, so each list ends this much
/// higher by itself, through `ListEndSpacer`.
@MainActor


final class BottomChrome: ObservableObject {
    static let shared = BottomChrome()
    @Published var cardInset: CGFloat = 0
    /// An iPad keeps its tabs at the top: the bottom holds only the mini player, drawn larger.
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad
}

/// Covers, circles and grid cells on an iPad: the phone's sizes, a third larger.
enum Pad {
    static let scale: CGFloat = BottomChrome.isPad ? 1.3 : 1
    /// A tab title's room above and below: only iPadOS 18+ floats the tab bar at the top.
    /// Older iPads keep their tabs at the bottom, so the extra clearance only adds a blank
    /// band above the first gallery.
    static var titleTop: CGFloat {
        guard BottomChrome.isPad else { return 4 }
        if #available(iOS 18.0, *) { return 64 }
        return 4
    }
    static let titleBottom: CGFloat = BottomChrome.isPad ? 24 : 8
    /// A tab title's size: on an iPad it holds its own in the room around it.
    static let titleSize: CGFloat = BottomChrome.isPad ? 54 : 40
    /// The text size every tab title reads at on an iPad, rows of text or not, so all five match.
    static let titleType: ClosedRange<DynamicTypeSize> =
        BottomChrome.isPad ? .xxxLarge ... .accessibility5 : .xSmall ... .accessibility5
    /// How much further in from the screen's sides an iPad's tab roots stand.
    static let side: CGFloat = BottomChrome.isPad ? 24 : 0
}

extension View {
    /// On an iPad a tab root stands further in from the screen's sides, title and rows alike,
    /// and its rows' icons stand further from their labels.
    @ViewBuilder
    func padRoom() -> some View {
        if BottomChrome.isPad {
            Group {
                if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
                    auraContentMargins(.horizontal, Pad.side)
                } else {
                    // Below iOS 17 `auraContentMargins` becomes real padding, which shrinks
                    // the tab root and leaves black gutters around its background. A clear
                    // safe-area inset still keeps rows off the edges but lets the canvas
                    // ignore the safe area and reach the screen's sides.
                    safeAreaInset(edge: .leading, spacing: 0) {
                        Color.clear.frame(width: Pad.side).allowsHitTesting(false)
                    }
                    .safeAreaInset(edge: .trailing, spacing: 0) {
                        Color.clear.frame(width: Pad.side).allowsHitTesting(false)
                    }
                }
            }
            .labelStyle(RoomyLabelStyle())
        } else {
            self
        }
    }
}

private struct RoomyLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 20) {
            configuration.icon.frame(width: 36)
            configuration.title
                .auraListRowSeparatorLeading()
        }
    }
}

/// The end of a page's list: room for the mini player, and for the fetch card while it shows.
/// The rhythm of a page that opens on its artwork and lists songs — album, playlist, mix,
/// radar release: the first song sits as far below the buttons as the closing line sits
/// below the last song.
enum DetailListLayout {
    static let gap: CGFloat = 12
}

/// A page's header: on a phone the cover over the centred name and buttons; on a wide
/// screen (the open iPhone Duo) the cover at the left and the rest beside it, at its foot,
/// as on an album page. The playlist and album pages lay theirs out the same way inline.
struct DetailHeader<Cover: View, Titles: View, Controls: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ViewBuilder var cover: Cover
    @ViewBuilder var titles: (_ wide: Bool) -> Titles
    @ViewBuilder var controls: Controls

    var body: some View {
        let wide = horizontalSizeClass == .regular
        Group {
            if wide {
                HStack(alignment: .bottom, spacing: 24) { headerContent(wide: wide) }
            } else {
                VStack(spacing: 16) { headerContent(wide: wide) }
            }
        }
        .padding(.horizontal, wide ? 16 : 0)
        .scrollEnter()
    }

    @ViewBuilder
    private func headerContent(wide: Bool) -> some View {
        cover
        VStack(alignment: wide ? .leading : .center, spacing: 16) {
            VStack(alignment: wide ? .leading : .center, spacing: 4) { titles(wide) }
                .multilineTextAlignment(wide ? .leading : .center)
                .padding(.horizontal, wide ? 0 : 16)
            controls
                .frame(maxWidth: wide ? 360 : nil)
                .padding(.horizontal, wide ? 0 : 16)
        }
        .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
    }
}

/// The line that closes a page's list — "2026 · 9 songs · 40 min" — as the back of a record
/// sleeve does, `DetailListLayout.gap` below the last song.
///
/// A list row is at least 44 points tall and centres anything shorter, which let these
/// words drift down. Lowering the list's minimum row height fixed that but squashed every
/// song row on the page with it, so the list keeps its minimum and the words are pinned
/// to the top of their row instead.
struct ListSummaryRow: View {
    let text: String

    /// A plain list's default minimum row height.
    private static let listRowMinimum: CGFloat = 44

    /// "2024 · 12 songs · 48 min" — whichever of them is known. The same words close every
    /// list, online or not.
    static func text(year: Int? = nil, songs: [Song], seconds: Int? = nil) -> String {
        let length = seconds ?? songs.compactMap(\.duration).reduce(0, +)
        return [
            year.map(String.init),
            songs.count == 1 ? String(localized: "1 song") : String(localized: "\(songs.count) songs"),
            length > 0 ? auraDurationUnits(seconds: max(length, 60)) : nil,
        ].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .auraForegroundStyle(.secondary)
            .padding(.top, DetailListLayout.gap)
            .frame(maxWidth: .infinity, minHeight: Self.listRowMinimum, alignment: .topLeading)
            .scrollEnter()
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }
}

struct ListEndSpacer: View {
    var height: CGFloat = 80

    var body: some View {
        Color.clear.frame(height: height + BottomChrome.shared.cardInset + (BottomChrome.isPad ? 16 : 0))
    }
}

extension View {
    /// The same room as `ListEndSpacer`, for a page that can't end on a row of its own — a
    /// `List(data)`, a grouped settings list, a scroll view of cards.
    func endsAboveBottomChrome(_ height: CGFloat = 80) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { ListEndSpacer(height: height) }
    }
}

/// What every pull-to-refresh in the app does, so the gesture means the same thing on
/// every screen: re-check the server, let stuck artwork try again, reload the content,
/// then confirm with a haptic.
///
/// Order matters. Re-pinging comes first because it's what restores `isConnected` and
/// leaves auto-offline mode; the artwork retry and the reload both depend on the app
/// believing it's online. And the artwork retry has to be explicit — covers that failed
/// on a bad link are never re-requested on their own, so this gesture is the user's way
/// of saying "try again" without relaunching.
@MainActor
func refreshTabContent(_ reload: () async -> Void) async {
    await ServerManager.shared.testConnection()
    ArtworkRetry.shared.requestRetry()
    await reload()
    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
}

// MARK: - Tab-root glow

/// The top of a tab root in colour, and alive.
///
/// Album, playlist and mix pages open in the light of their artwork (`TintedCanvas`); the
/// tab roots have no artwork of their own and opened on the bare canvas, which made the
/// app's front doors its dullest screens. This gives them the same wash — colour at the
/// top, gone into the page well before the middle of the screen — made of three
/// neighbouring hues that slowly trade places and breathe, so the page reads as lit
/// rather than switched off.
///
/// The hues follow the time of day (`DayHue`): violet in the small hours, rose at dawn,
/// amber through the morning, orange into a red sunset, magenta at dusk, back to violet.
/// They used to come from the cover playing, which could turn the front doors green or
/// brown on a song's say; the warm end was the one worth keeping, so the day keeps to it
/// and never passes through green. The colour moves with the clock, a few degrees an
/// hour, so nothing is ever seen changing.
///
/// Kept quiet on purpose: dark and only moderately saturated behind white text, a pale
/// wash in light mode, one slow swing every eighteen seconds, nothing that flashes. It
/// holds still under Reduce Motion, and stops drawing whenever nobody can see it — another
/// tab, a page pushed over it, Now Playing on top, or scrolled out of sight.
struct TabRootGlow: View {
    /// How far the page has scrolled from rest. The glow travels up with the content, as
    /// the title in front of it does, and leaves the top veil to darken whatever remains.
    let scrolled: CGFloat

    /// Behind the title, the search field and the first rows, and faded out well before the
    /// middle of the screen: about the depth of a playlist page's tint.
    /// iOS 15's flat gradient has no mesh transparency behind it, so an iPad needs a taller
    /// field to dissolve over the same share of its bigger canvas.
    static var height: CGFloat {
        #if os(iOS)
        if #available(iOS 18.0, *) { return 420 }
        return UIDevice.current.userInterfaceIdiom == .pad ? 620 : 420
        #else
        return 420
        #endif
    }
    /// Thirty frames a second on modern devices. The motion is measured in seconds, so
    /// sixty would spend power on a difference nobody can see. iPadOS 16/17 gets eight;
    /// iOS 15 draws the field once instead, because even eight full-screen repaints a second
    /// made the Air 2 stutter while music played.
    private static var frameInterval: Double {
        #if os(iOS)
        if #available(iOS 18.0, *) { return 1.0 / 30 }
        return 1.0 / 8
        #else
        return 1.0 / 30
        #endif
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOnScreen = false
    /// The one moment whose colours iOS 15 keeps until the view appears again.
    @State private var stillDate = Date()
    /// Time spent paused, taken off the clock so the field resumes where it stopped
    /// instead of jumping ahead when Now Playing closes.
    @State private var pausedAt: Date?
    @State private var lost: TimeInterval = 0

    private var player: AudioPlayer { AudioPlayer.shared }

    var body: some View {
        let paused = reduceMotion || !isOnScreen || player.isShowingNowPlaying || scrolled >= Self.height
        Group {
            if #available(iOS 16.0, *) {
                TimelineView(.animation(minimumInterval: Self.frameInterval, paused: paused)) { context in
                    // Paused, the timeline hands back the moment it stopped; the hour is read afresh.
                    let now = paused ? Date() : context.date
                    GlowField(hue: DayHue.hue(at: now),
                              time: reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate - lost,
                              isDark: scheme == .dark)
                }
            } else {
                // iOS 15 keeps the day's colour and the same fade, but does not put a
                // full-screen gradient on a display link: that was still too costly here.
                GlowField(hue: DayHue.hue(at: stillDate),
                          time: 0,
                          isDark: scheme == .dark)
            }
        }
        .frame(height: Self.height)
        .offset(y: -scrolled)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .auraOnChange(of: paused, initial: true) { _, isPaused in
            if isPaused { pausedAt = pausedAt ?? Date() }
            else if let start = pausedAt { lost += Date().timeIntervalSince(start); pausedAt = nil }
        }
        .onAppear { isOnScreen = true; stillDate = Date() }
        .onDisappear { isOnScreen = false }
    }
}

/// The ground of a tab root: the page colour, `TabRootGlow` over its top and, on Home, the
/// cutting mat over both, so the grid runs through the glow rather than being washed out.
struct TabRootCanvas: ViewModifier {
    let page: Color
    let grid: Bool
    /// How far the page has scrolled from rest, held between zero and the glow's height:
    /// pulling down leaves the glow where it is, and once it has scrolled out of sight
    /// further scrolling stops redrawing it.
    @State private var scrolled: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Offset plus inset, as the artist hero reads it, so rest is zero whatever top
            // margin the page keeps for the status bar, the banner or a pinned search field.
            .auraOnScrollGeometryChange(for: CGFloat.self) { geometry in
                min(max(geometry.contentOffset.y + geometry.contentInsets.top, 0), TabRootGlow.height)
            } action: { _, distance in
                scrolled = distance
            }
            .background {
                ZStack(alignment: .top) {
                    page
                    TabRootGlow(scrolled: scrolled)
                    if grid { WorkshopGrid() }
                }
                // `padRoom` now uses a safe-area inset below iOS 17, so the scroll content
                // keeps its iPad margin while this canvas reaches the screen's edges.
                .auraIgnoresSafeArea()
            }
    }
}

struct TabRootGlass: ViewModifier {
    @Binding var scrollY: CGFloat
    /// The page under the glow: the canvas, or Settings' grouped grey.
    var page: Color = .themeBg

    func body(content: Content) -> some View {
        content
            .auraIgnoresSafeArea(.container, edges: .top)
            .auraContentMargins(.top, TabChrome.contentTop, for: .scrollContent)
            .auraOnScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in
                scrollY = y
            }
            .tabRootCanvas(page)
            .auraToolbarHidden()
    }
}

extension View {
    func tabRootGlass(scrollY: Binding<CGFloat>, page: Color = .themeBg) -> some View {
        modifier(TabRootGlass(scrollY: scrollY, page: page))
    }

    /// The page colour with the tab-root glow at its top, behind a tab root's scroll view.
    /// For tab roots that draw their own chrome instead of using `tabRootGlass`; the view
    /// it's applied to must not paint an opaque background of its own, or it hides the glow.
    func tabRootCanvas(_ page: Color = .themeBg, grid: Bool = false) -> some View {
        modifier(TabRootCanvas(page: page, grid: grid))
    }

    /// A `List` row with no insets, no separator and a clear background — for custom
    /// rows (titles, search fields, grids, footnotes) inside a tab-root `List`.
    func clearRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// The big, left-aligned title to drop in as the FIRST row of a tab root's List/ScrollView.
/// Being part of the scroll content, it scrolls away naturally (no overlap, no gap), and its
/// optional `trailing` control sits in the normal hierarchy so menus/buttons work.
struct TabTitleRow<Trailing: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: LocalizedStringKey, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Text(title)
                .auraDisplay(Pad.titleSize)
                .auraForegroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.top, Pad.titleTop)
        .padding(.bottom, Pad.titleBottom)
        .scrollEnter()
    }
}

// MARK: - Reusable search field (for tabs with a custom big title)

/// A styled search box used where the native `.searchable` can't live (custom
/// headers hide the nav bar). Binds to a query string.
struct SearchFieldBar: View {
    @Binding var text: String
    var prompt: LocalizedStringKey = "Search"

    /// The whole box focuses the field, not just the glyphs in it — see `body`.
    @AuraFocusState private var isFocused: Bool
    /// One height, typing or not. Sized by padding, the box grew by a third as soon as the
    /// Clear button — taller than a line of text — appeared with the first letter.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 46

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .auraForegroundStyle(.secondary)
                TextField(prompt, text: $text)
                    .auraFocused($isFocused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
            }
            .padding(.horizontal, 12)
            .frame(height: height)
            .auraGlass(in: RoundedRectangle(cornerRadius: 12))
            // Only the text itself used to take a tap: the magnifier, the padding and every
            // gap between them were dead, so aiming at the box could leave the keyboard shut.
            // The whole box is one target, focused or not, and it clears 44pt tall.
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .onTapGesture { isFocused = true }

            if isFocused || !text.isEmpty {
                // One button, a full-height circle beside the box: words in the field clear
                // and the keyboard stays for the next search; an empty field puts it away.
                Button {
                    if text.isEmpty { isFocused = false } else { text = ""; isFocused = true }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .medium))
                        .auraForegroundStyle(.primary)
                        .frame(width: height, height: height)
                        .auraGlass(in: Circle(), interactive: true)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text.isEmpty ? "Cancel" : "Clear search")
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .auraAnimation(.easeInOut(duration: 0.2), value: isFocused || !text.isEmpty)
        .padding(.horizontal, 16)
    }
}

// MARK: - Sheets

/// A sheet's big title, in the tabs' display face and at their left edge.
struct SheetTitle: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .auraDisplay(34)
            .auraForegroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// A sheet in the app's look: the page's canvas under the list instead of the system's
    /// grey, so grouped rows read as the same cards as in Settings. Goes on the list.
    func auraSheet() -> some View {
        auraScrollContentBackgroundHidden()
            .background(Color.themeBg)
            .auraPresentationBackground(Color.themeBg)
            .auraSettleTopBar()
    }
}
