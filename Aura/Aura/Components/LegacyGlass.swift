import Foundation
import SwiftUI
#if os(iOS) || os(tvOS)
import UIKit
#endif
#if os(macOS)
import AppKit
#endif

/// Liquid Glass has no exact pre-26 counterpart. These helpers keep the call sites in one
/// shape: on 26 they use the real effect; on iOS and tvOS 18, and macOS 15, they fall back to a
/// translucent material with a hairline edge, so the same chrome still reads as a floating surface.
extension View {
    @ViewBuilder
    func auraGlass<S: Shape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        #if compiler(>=6.2)
        #if os(iOS)
        if #available(iOS 26.0, *) {
            glass(in: shape, tint: tint, interactive: interactive)
        } else {
            legacyGlass(in: shape, tint: tint)
        }
        #elseif os(tvOS)
        if #available(tvOS 26.0, *) {
            glass(in: shape, tint: tint, interactive: interactive)
        } else {
            legacyGlass(in: shape, tint: tint)
        }
        #elseif os(macOS)
        if #available(macOS 26.0, *) {
            glass(in: shape, tint: tint, interactive: interactive)
        } else {
            legacyGlass(in: shape, tint: tint)
        }
        #endif
        #else
        legacyGlass(in: shape, tint: tint)
        #endif
    }

    /// The 26 glass button style, with a plain material-backed button on 18 and 15.
    /// `padding` is only applied to the fallback, where the system style no longer supplies it.
    @ViewBuilder
    func auraGlassButton<S: Shape>(
        in shape: S,
        padding: EdgeInsets = EdgeInsets()
    ) -> some View {
        #if compiler(>=6.2)
        #if os(iOS)
        if #available(iOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            legacyGlassButton(in: shape, padding: padding)
        }
        #elseif os(tvOS)
        if #available(tvOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            legacyGlassButton(in: shape, padding: padding)
        }
        #elseif os(macOS)
        if #available(macOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            legacyGlassButton(in: shape, padding: padding)
        }
        #endif
        #else
        legacyGlassButton(in: shape, padding: padding)
        #endif
    }

    /// Settings rows are tighter on iOS 18 than on 26. Give the entries vertical room
    /// without changing the section spacing or the 26 layout; the environment reaches the
    /// pages pushed from Settings as well.
    @ViewBuilder
    func auraSettingsRowHeight() -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            self
        } else {
            environment(\.defaultMinListRowHeight,
                        UIDevice.current.userInterfaceIdiom == .pad ? 64 : 56)
        }
        #else
        self
        #endif
    }

    #if os(iOS)
    /// iOS 26 can hide the system's top scroll edge effect; older systems simply keep theirs.
    @ViewBuilder
    func auraScrollEdgeEffectHidden(_ hidden: Bool) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(hidden, for: .top)
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// iOS 26 gives each toolbar button its own glass, so there's no bar-wide backdrop
    /// to re-lay out. iPadOS 18 puts the tab bar at the top and blurs the whole bar; after
    /// a push that backdrop can be laid out before the bar settles, landing over the page.
    /// One immediate layout pass puts it back behind the buttons, with no visible delay.
    @ViewBuilder
    func auraSettleTopBar() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else if #available(iOS 18.0, *), UIDevice.current.userInterfaceIdiom == .pad {
            background {
                TopBarSettler()
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .auraAccessibilityHidden(true)
            }
        } else {
            self
        }
    }

    /// Every pushed page gets the same immediate top-bar nudge, whether it is registered
    /// by value, by item, or with a direct `NavigationLink`.
    func auraNavigationLink<Destination: View, Label: View>(
        @ViewBuilder destination: () -> Destination,
        @ViewBuilder label: () -> Label
    ) -> some View {
        NavigationLink {
            destination().auraSettleTopBar()
        } label: {
            label()
        }
    }

    func auraNavigationLink<Destination: View>(
        _ titleKey: LocalizedStringKey,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(titleKey) { destination().auraSettleTopBar() }
    }
    #endif

    #if compiler(>=6.2)
    @available(iOS 26.0, tvOS 26.0, macOS 26.0, *)
    @ViewBuilder
    private func glass<S: Shape>(
        in shape: S,
        tint: Color?,
        interactive: Bool
    ) -> some View {
        if interactive {
            if let tint {
                glassEffect(.regular.tint(tint).interactive(), in: shape)
            } else {
                glassEffect(.regular.interactive(), in: shape)
            }
        } else if let tint {
            glassEffect(.regular.tint(tint), in: shape)
        } else {
            glassEffect(.regular, in: shape)
        }
    }
    #endif

    @ViewBuilder
    private func legacyGlass<S: Shape>(in shape: S, tint: Color?) -> some View {
        background {
            shape.auraFill(AuraMaterial.ultraThin)
            if let tint {
                shape.fill(tint.opacity(0.14))
            }
            shape.stroke(.white.opacity(0.16), lineWidth: 0.5)
        }
    }

    @ViewBuilder
    private func legacyGlassButton<S: Shape>(in shape: S, padding: EdgeInsets) -> some View {
        buttonStyle(.plain)
            .padding(padding)
            .auraBackground {
                shape.auraFill(AuraMaterial.ultraThin)
                shape.stroke(.white.opacity(0.16), lineWidth: 0.5)
            }
    }
}

#if os(iOS)
/// A zero-sized hook for `auraSettleTopBar()`. SwiftUI owns the enclosing view controller,
/// so this controller re-lays out the tab and navigation controllers that own the top
/// material as soon as the pushed page appears. Laying out only the bar leaves its effect
/// view's frame stale. There is deliberately no delayed pass: it was late enough to be seen.
private struct TopBarSettler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> TopBarSettlerController {
        TopBarSettlerController()
    }

    func updateUIViewController(_ uiViewController: TopBarSettlerController, context: Context) {}
}

private final class TopBarSettlerController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        settleTopBar()
    }

    private func settleTopBar() {
        guard view.window != nil else { return }
        let chrome: [UIView?] = [
            view,
            tabBarController?.view,
            tabBarController?.tabBar,
            navigationController?.view,
            navigationController?.navigationBar.superview,
            navigationController?.navigationBar,
        ]
        UIView.performWithoutAnimation {
            for view in chrome.compactMap({ $0 }) {
                view.setNeedsLayout()
                view.layoutIfNeeded()
            }
        }
    }
}
#endif

// MARK: - Older-iOS compatibility shims

extension View {
    /// The two-parameter and `initial:` forms of `onChange` are iOS 17. On older systems the
    /// old one-parameter form is used, with the previous value held locally.
    @ViewBuilder
    func auraOnChange<Value: Equatable>(
        of value: Value,
        initial: Bool = false,
        perform: @escaping (Value, Value) -> Void
    ) -> some View {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *) {
            onChange(of: value, initial: initial) { oldValue, newValue in
                perform(oldValue, newValue)
            }
        } else {
            AuraLegacyOnChange(value: value, initial: initial, perform: perform, content: self)
        }
    }

    /// The one-value closure was also reintroduced in iOS 17; keep the old spelling usable.
    @ViewBuilder
    func auraOnChange<Value: Equatable>(
        of value: Value,
        perform: @escaping (Value) -> Void
    ) -> some View {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *) {
            onChange(of: value) { newValue in perform(newValue) }
        } else {
            AuraLegacyOnChange(value: value, initial: false,
                               perform: { _, newValue in perform(newValue) }, content: self)
        }
    }

    /// List backgrounds need iOS 16; older systems keep the system background.
    @ViewBuilder
    func auraScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            scrollContentBackground(.hidden)
        } else {
            self
        }
    }

    /// The `toolbar(_:for:)` hiding form needs iOS 16; older systems use the bar's own flag.
    @ViewBuilder
    func auraToolbarHidden() -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            toolbar(.hidden, for: .navigationBar)
        } else {
            #if os(iOS)
            navigationBarHidden(true)
            #else
            self
            #endif
        }
    }

    /// A root may hide its bar on iOS 15, but pushed pages must get theirs back: unlike
    /// `.toolbar(.hidden)`, `navigationBarHidden(true)` leaks into classic-link destinations.
    @ViewBuilder
    func auraToolbarShownOnIOS15() -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            self
        } else {
            #if os(iOS)
            navigationBarHidden(false)
            #else
            self
            #endif
        }
    }

    /// Off-screen rasterisation keeps newer players steady, but the iPad Air 2 cannot afford
    /// a full-screen bitmap rebuilt on every playback tick. Older systems keep the cheap view.
    @ViewBuilder
    func auraModernDrawingGroup() -> some View {
        if #available(iOS 16.0, *) {
            drawingGroup()
        } else {
            self
        }
    }

    /// A horizontal shelf on iOS 15 proposes a short height to its lazy rows, compressing
    /// captions until they clip. Keep the card's ideal height on that system only.
    @ViewBuilder
    func auraLegacyShelfCard() -> some View {
        if #available(iOS 16.0, *) {
            self
        } else {
            fixedSize(horizontal: false, vertical: true)
        }
    }

    /// `AnyShape` starts on iOS 16; spell the two shapes out below that.
    @ViewBuilder
    func auraClipShape(circle: Bool, cornerRadius: CGFloat) -> some View {
        if circle {
            clipShape(Circle())
        } else {
            clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
    }

    /// Multiline `TextField(axis:)` and ranged `lineLimit` start on iOS 16.
    @ViewBuilder
    func auraMultilineTextField(
        _ title: LocalizedStringKey,
        text: Binding<String>,
        maxLines: Int
    ) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            TextField(title, text: text, axis: .vertical)
                .lineLimit(1...maxLines)
        } else {
            TextField(title, text: text)
                .lineLimit(maxLines)
        }
    }

    /// `View.fontWeight` starts on iOS 16; set the body font's weight below that.
    @ViewBuilder
    func auraFontWeight(_ weight: Font.Weight) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            fontWeight(weight)
        } else {
            font(.body.weight(weight))
        }
    }

    /// `View.tracking` starts on iOS 16; older systems keep the system spacing.
    @ViewBuilder
    func auraTracking(_ points: CGFloat) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            tracking(points)
        } else {
            self
        }
    }
}

private struct AuraLegacyOnChange<Value: Equatable, Content: View>: View {
    let value: Value
    let initial: Bool
    let perform: (Value, Value) -> Void
    let content: Content

    @State private var previous: Value?

    var body: some View {
        content
            .onAppear {
                if initial { perform(value, value) }
                previous = value
            }
            .onChange(of: value) { newValue in
                guard let old = previous else {
                    previous = newValue
                    return
                }
                perform(old, newValue)
                previous = newValue
            }
    }
}

extension Task where Success == Never, Failure == Never {
    /// `Task.sleep(for:)` and `Duration` need iOS 16. The app only sleeps in seconds and
    /// milliseconds, so these cover every call site on older systems too.
    static func auraSleep(seconds: Double) async throws {
        try await sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }

    static func auraSleep(milliseconds: Double) async throws {
        try await sleep(nanoseconds: UInt64(max(0, milliseconds) * 1_000_000))
    }
}

/// The animation completion callback starts on iOS 17. Older systems run the changes and
/// call the completion as soon as the transaction is installed.
func auraWithAnimation<Result>(
    _ animation: Animation? = .default,
    _ changes: () throws -> Result,
    completion: @escaping () -> Void
) rethrows -> Result {
    if #available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *) {
        return try withAnimation(animation) {
            try changes()
        } completion: {
            completion()
        }
    } else {
        let result = try withAnimation(animation, changes)
        completion()
        return result
    }
}

private struct AuraEmptyState<Label: View, Description: View, Actions: View>: View {
    let label: Label
    let description: Description
    let actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            label
            description
            actions
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
        .auraForegroundColor(.secondary)
    }
}

@ViewBuilder
func auraContentUnavailable<Label: View, Description: View, Actions: View>(
    @ViewBuilder label: () -> Label,
    @ViewBuilder description: () -> Description,
    @ViewBuilder actions: () -> Actions
) -> some View {
    AuraEmptyState(label: label(), description: description(), actions: actions())
}

@ViewBuilder
func auraContentUnavailable<Label: View, Description: View>(
    @ViewBuilder label: () -> Label,
    @ViewBuilder description: () -> Description
) -> some View {
    auraContentUnavailable(label: label, description: description) { EmptyView() }
}

@ViewBuilder
func auraContentUnavailable<Label: View>(@ViewBuilder label: () -> Label) -> some View {
    auraContentUnavailable(label: label) { EmptyView() } actions: { EmptyView() }
}

@ViewBuilder
func auraContentUnavailable(_ title: LocalizedStringKey, systemImage: String, description: Text? = nil) -> some View {
    auraContentUnavailable {
        AuraLabel(title, systemImage: systemImage)
            .font(.auraTitle2)
            .auraForegroundColor(.primary)
    } description: {
        if let description { description }
    } actions: {
        EmptyView()
    }
}

@ViewBuilder
func auraContentUnavailableSearch(text: String) -> some View {
    auraContentUnavailable {
        Image(systemName: "magnifyingglass")
            .font(.largeTitle)
    } description: {
        Text("No results for “\(text)”")
    } actions: {
        EmptyView()
    }
}

private struct AuraLabeledRow<Label: View, Content: View>: View {
    let label: Label
    let content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            label
            Spacer(minLength: 12)
            content
        }
    }
}

extension View {
    @ViewBuilder
    func auraLabeledContent<Content: View>(
        _ titleKey: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            LabeledContent(titleKey, content: content)
        } else {
            AuraLabeledRow(label: Text(titleKey), content: content())
        }
    }

    @ViewBuilder
    func auraLabeledContent(_ titleKey: LocalizedStringKey, value: String) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            LabeledContent(titleKey, value: value)
        } else {
            AuraLabeledRow(label: Text(titleKey), content: Text(value).auraForegroundColor(.secondary))
        }
    }

    @ViewBuilder
    func auraLabeledContent(_ title: String, value: String) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            LabeledContent(title, value: value)
        } else {
            AuraLabeledRow(label: Text(title), content: Text(value).auraForegroundColor(.secondary))
        }
    }

    @ViewBuilder
    func auraLabeledContent<Content: View, Label: View>(
        @ViewBuilder content: () -> Content,
        @ViewBuilder label: () -> Label
    ) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            LabeledContent(content: content, label: label)
        } else {
            AuraLabeledRow(label: label(), content: content())
        }
    }

    /// `onGeometryChange` arrived in iOS 16. Older systems get the same value through a
    /// zero-sized geometry reader behind the content, reported as a preference.
    func auraOnGeometryChange<Value: Equatable>(
        for type: Value.Type,
        of transform: @escaping (GeometryProxy) -> Value,
        action: @escaping (Value, Value) -> Void
    ) -> some View {
        AuraGeometryChange(content: self, transform: transform, action: action)
    }

    /// Some call sites only care about the new value, as the iOS 16 API's single-parameter
    /// closure did.
    func auraOnGeometryChange<Value: Equatable>(
        for type: Value.Type,
        of transform: @escaping (GeometryProxy) -> Value,
        action: @escaping (Value) -> Void
    ) -> some View {
        auraOnGeometryChange(for: type, of: transform) { _, new in action(new) }
    }

    #if os(iOS)
    /// Scroll geometry drives the top glow and the list fades on iOS 18. Older systems keep
    /// their static treatment rather than installing a scroll delegate behind every list.
    @ViewBuilder
    func auraOnScrollGeometryChange<Value: Equatable>(
        for type: Value.Type,
        transform: @escaping (AuraScrollGeometry) -> Value,
        action: @escaping (Value, Value) -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            onScrollGeometryChange(for: type) { proxy in
                transform(AuraScrollGeometry(contentOffset: proxy.contentOffset,
                                             contentInsets: proxy.contentInsets))
            } action: { old, new in
                action(old, new)
            }
        } else {
            self
        }
    }
    #endif
}

#if os(iOS)
extension View {
    /// Keeping a menu open after an action starts on iOS 16.4.
    @ViewBuilder
    func auraMenuActionDismissDisabled() -> some View {
        if #available(iOS 16.4, *) {
            menuActionDismissBehavior(.disabled)
        } else {
            self
        }
    }
}

/// `PasteButton` with a typed payload starts on iOS 16. The old button reads the
/// general pasteboard and turns the first string into the same key.
struct AuraPasteButton: View {
    let onPaste: (String) -> Void

    var body: some View {
        if #available(iOS 16.0, *) {
            PasteButton(payloadType: String.self) { strings in
                guard let pasted = strings.first else { return }
                onPaste(pasted)
            }
            .auraLabelStyle(AuraIconOnlyLabelStyle())
            .buttonBorderShape(.capsule)
        } else {
            Button {
                guard let pasted = UIPasteboard.general.string else { return }
                onPaste(pasted)
            } label: {
                AuraLabel("Paste", systemImage: "doc.on.clipboard")
                    .labelStyle(.iconOnly)
            }
            .auraButtonStyle(.bordered)
        }
    }
}

/// Toolbar backgrounds start on iOS 16. On older systems the classic bar uses UIKit's
/// appearance instead, so a dark editor still gets its black bar.
struct AuraToolbarBackground: ViewModifier {
    let style: AuraToolbarStyle
    let visibility: AuraVisibility

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            switch visibility {
            case .hidden:
                content.toolbarBackground(.hidden, for: .navigationBar)
            case .visible:
                switch style {
                case .black: content.toolbarBackground(.black, for: .navigationBar)
                case .clear: content.toolbarBackground(.clear, for: .navigationBar)
                }
            }
        } else if visibility == .hidden {
            // Nothing to paint: the bar is hidden by auraToolbarHidden(). Writing the
            // default appearance here used to clobber the app-wide themed bar globally.
            content
        } else {
            content
                .onAppear { AuraLegacyToolbar.apply(style: style, visible: true) }
        }
    }
}

enum AuraToolbarStyle { case black, clear }

private enum AuraLegacyToolbar {
    static func apply(style: AuraToolbarStyle, visible: Bool) {
        let appearance = UINavigationBarAppearance()
        if visible {
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = style == .black ? .black : .clear
        } else {
            appearance.configureWithDefaultBackground()
            appearance.backgroundColor = .clear
        }
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }
}

extension View {
    /// `.presentationSizing` starts on iOS 18; a fitted sheet keeps its natural size below.
    @ViewBuilder
    func auraPresentationSizingFitted() -> some View {
        if #available(iOS 18.0, *) {
            presentationSizing(.fitted)
        } else {
            self
        }
    }

    /// Hiding the classic list's disclosure chevron starts on iOS 17.
    @ViewBuilder
    func auraNavigationLinkIndicatorHidden() -> some View {
        if #available(iOS 17.0, *) {
            navigationLinkIndicatorVisibility(.hidden)
        } else {
            self
        }
    }

    /// Corner radius for sheets starts on iOS 16.4; let the system choose below that.
    @ViewBuilder
    func auraPresentationCornerRadius(_ radius: CGFloat) -> some View {
        if #available(iOS 16.4, *) {
            presentationCornerRadius(radius)
        } else {
            self
        }
    }

    /// Disabling a scroll view starts on iOS 16. iOS 15 keeps the scroll view live:
    /// the only call sites are short nested shelves and forms, where a little scrolling
    /// is harmless, and touching the backing `UIScrollView` proved able to freeze Home.
    @ViewBuilder
    func auraScrollDisabled(_ disabled: Bool) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            scrollDisabled(disabled)
        } else {
            self
        }
        #else
        scrollDisabled(disabled)
        #endif
    }

    /// Repeatedly firing a pressed button starts on iOS 17.
    @ViewBuilder
    func auraButtonRepeatBehavior() -> some View {
        if #available(iOS 17.0, *) {
            buttonRepeatBehavior(.enabled)
        } else {
            self
        }
    }

    /// `.circle` button border shape needs iOS 17; iOS 16 takes the capsule.
    @ViewBuilder
    func auraCircleButtonBorderShape() -> some View {
        if #available(iOS 17.0, *) {
            buttonBorderShape(.circle)
        } else if #available(iOS 16.0, *) {
            buttonBorderShape(.capsule)
        } else {
            self
        }
    }

    /// Palette control-group style starts on iOS 17.
    @ViewBuilder
    func auraPaletteControlGroup() -> some View {
        if #available(iOS 17.0, *) {
            controlGroupStyle(.palette)
        } else {
            self
        }
    }

    /// The compact-menu control-group style starts on iOS 16.4.
    @ViewBuilder
    func auraCompactMenuControlGroup() -> some View {
        if #available(iOS 16.4, *) {
            controlGroupStyle(.compactMenu)
        } else {
            self
        }
    }

    /// The separator alignment guide starts on iOS 16.
    @ViewBuilder
    func auraListRowSeparatorLeading() -> some View {
        if #available(iOS 16.0, *) {
            alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        } else {
            self
        }
    }
}
    #endif

extension View {
    @ViewBuilder
    func auraContentMargins(
        _ edges: Edge.Set,
        _ length: CGFloat?,
        for placement: AuraContentMarginPlacement = .scrollContent
    ) -> some View {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
            contentMargins(edges, length, for: .scrollContent)
        } else {
            padding(edges, length ?? 0)
        }
    }

    @ViewBuilder
    func auraListSectionSpacing(_ spacing: AuraListSectionSpacing) -> some View {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
            listSectionSpacing(spacing == .compact ? .compact : .default)
        } else {
            self
        }
    }

    @ViewBuilder
    func auraScrollDismissesKeyboard(_ behaviour: AuraKeyboardDismissBehaviour) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            scrollDismissesKeyboard(behaviour == .immediately ? .immediately : .interactively)
        } else {
            self
        }
    }

    @ViewBuilder
    func auraPresentationDetents(
        _ detents: [AuraDetent],
        selection: Binding<AuraDetent>? = nil
    ) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            if let selection {
                presentationDetents(Set(detents.map(\.native)), selection: Binding(
                    get: { selection.wrappedValue.native },
                    set: { native in selection.wrappedValue = AuraDetent(native: native) }
                ))
            } else {
                presentationDetents(Set(detents.map(\.native)))
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func auraPresentationDragIndicator(_ visibility: AuraVisibility) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            presentationDragIndicator(visibility == .hidden ? .hidden : .visible)
        } else {
            self
        }
    }

    @ViewBuilder
    func auraPresentationBackground<S: ShapeStyle>(_ style: S) -> some View {
        if #available(iOS 16.4, macOS 13.3, tvOS 16.4, *) {
            presentationBackground(style)
        } else {
            self
        }
    }

    @ViewBuilder
    func auraPresentationContentInteraction(_ interaction: AuraContentInteraction) -> some View {
        if #available(iOS 16.4, macOS 13.3, tvOS 16.4, *) {
            presentationContentInteraction(interaction == .resizes ? .resizes : .scrolls)
        } else {
            self
        }
    }

    @ViewBuilder
    func auraContentTransition(_ transition: AuraContentTransition) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            switch transition {
            case .opacity:
                contentTransition(.opacity)
            case .numericText:
                contentTransition(.numericText())
            case .numericTextValue(let value):
                if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
                    contentTransition(.numericText(value: value))
                } else {
                    contentTransition(.numericText())
                }
            case .symbolEffectReplace:
                if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
                    contentTransition(.symbolEffect(.replace))
                } else {
                    contentTransition(.opacity)
                }
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func auraSymbolEffect(
        _ effect: AuraSymbolEffect,
        options: AuraSymbolEffectOptions = [],
        isActive: Bool? = nil
    ) -> some View {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
            switch effect {
            case .pulse:
                if let isActive {
                    if options.contains(.repeating) {
                        symbolEffect(.pulse, options: .repeating, isActive: isActive)
                    } else {
                        symbolEffect(.pulse, isActive: isActive)
                    }
                } else if options.contains(.repeating) {
                    symbolEffect(.pulse, options: .repeating)
                } else {
                    symbolEffect(.pulse)
                }
            case .variableColorIterative:
                if let isActive {
                    if options.contains(.repeating) {
                        symbolEffect(.variableColor.iterative, options: .repeating, isActive: isActive)
                    } else {
                        symbolEffect(.variableColor.iterative, isActive: isActive)
                    }
                } else if options.contains(.repeating) {
                    symbolEffect(.variableColor.iterative, options: .repeating)
                } else {
                    symbolEffect(.variableColor.iterative)
                }
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func auraSensoryFeedback<T: Equatable>(
        _ feedback: AuraSensoryFeedback,
        trigger: T
    ) -> some View {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
            switch feedback {
            case .selection: sensoryFeedback(.selection, trigger: trigger)
            case .success: sensoryFeedback(.success, trigger: trigger)
            case .impactLight: sensoryFeedback(.impact(weight: .light), trigger: trigger)
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func auraSensoryFeedback<T: Equatable>(
        _ feedback: AuraSensoryFeedback,
        trigger: T,
        condition: @escaping (T, T) -> Bool
    ) -> some View {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) {
            switch feedback {
            case .selection: sensoryFeedback(.selection, trigger: trigger, condition: condition)
            case .success: sensoryFeedback(.success, trigger: trigger, condition: condition)
            case .impactLight: sensoryFeedback(.impact(weight: .light), trigger: trigger, condition: condition)
            }
        } else {
            self
        }
    }
}

private struct AuraGeometryChange<Value: Equatable, Content: View>: View {
    let content: Content
    let transform: (GeometryProxy) -> Value
    let action: (Value, Value) -> Void
    @State private var last: Value?
    /// One id per reader. Otherwise every CGFloat geometry reader in a view shares a
    /// preference key, and a nested reader can overwrite the value its parent is waiting for.
    @State private var id = UUID()

    var body: some View {
        content
            .auraBackground {
                GeometryReader { geometry in
                    Color.clear.preference(key: AuraGeometryPreference<Value>.self,
                                           value: [id: transform(geometry)])
                }
            }
            .onPreferenceChange(AuraGeometryPreference<Value>.self) { newValue in
                guard let newValue = newValue[id] else { return }
                guard newValue != last else { return }
                action(last ?? newValue, newValue)
                last = newValue
            }
    }
}

private struct AuraGeometryPreference<Value: Equatable>: PreferenceKey {
    static var defaultValue: [UUID: Value] { [:] }
    static func reduce(value: inout [UUID: Value], nextValue: () -> [UUID: Value]) {
        value.merge(nextValue()) { _, new in new }
    }
}

#if os(iOS)
struct AuraScrollGeometry {
    var contentOffset: CGPoint
    var contentInsets: EdgeInsets
}
#endif

enum AuraContentMarginPlacement {
    case scrollContent
}

enum AuraListSectionSpacing {
    case compact, `default`
}

enum AuraKeyboardDismissBehaviour {
    case immediately, interactively
}

enum AuraDetent: Equatable {
    case medium, large
    case height(CGFloat)

    #if os(iOS) || os(macOS) || os(tvOS)
    @available(iOS 16.0, macOS 13.0, tvOS 16.0, *)
    var native: PresentationDetent {
        switch self {
        case .medium: return .medium
        case .large: return .large
        case .height(let height): return .height(height)
        }
    }

    @available(iOS 16.0, macOS 13.0, tvOS 16.0, *)
    init(native: PresentationDetent) {
        if native == .medium { self = .medium }
        else if native == .large { self = .large }
        else { self = .height(320) }
    }
    #endif
}

enum AuraVisibility {
    case visible, hidden
}

enum AuraContentInteraction {
    case scrolls, resizes
}

enum AuraContentTransition {
    case opacity
    case numericText
    case numericTextValue(Double)
    case symbolEffectReplace
}

struct AuraSymbolEffectOptions: OptionSet {
    let rawValue: Int
    static let repeating = AuraSymbolEffectOptions(rawValue: 1)
}

enum AuraSymbolEffect {
    case pulse, variableColorIterative
}

enum AuraSensoryFeedback {
    case selection, success, impactLight
}

#if os(iOS)
// MARK: - iOS 15 navigation

/// A path that works with `NavigationStack` on iOS 16+ and with a chain of classic
/// `NavigationLink`s below that. Call sites keep one API on every system.
struct AuraNavPath {
    private var values: [AnyHashable] = []
    private var appenders: [any AuraNavAppender] = []

    var isEmpty: Bool { values.isEmpty }
    var count: Int { values.count }

    var first: AnyHashable? { values.first }

    var tail: AuraNavPath {
        var result = self
        if !result.values.isEmpty {
            result.values.removeFirst()
            result.appenders.removeFirst()
        }
        return result
    }

    mutating func append<Value: Hashable>(_ value: Value) {
        values.append(AnyHashable(value))
        appenders.append(AuraNavAppenderValue(value: value))
    }

    mutating func trim(to count: Int) {
        let remove = max(0, values.count - count)
        values.removeLast(remove)
        appenders.removeLast(remove)
    }

    mutating func withTail(_ tail: AuraNavPath) {
        guard let head = values.first, let headAppender = appenders.first else {
            self = tail
            return
        }
        values = [head] + tail.values
        appenders = [headAppender] + tail.appenders
    }

    func all<Route: Hashable>(as type: Route.Type) -> [Route] {
        values.compactMap { $0.base as? Route }
    }

    @available(iOS 16.0, *)
    var native: NavigationPath {
        var path = NavigationPath()
        for appender in appenders { appender.auraAppend(to: &path) }
        return path
    }
}

private protocol AuraNavAppender {
    @available(iOS 16.0, *)
    func auraAppend(to path: inout NavigationPath)
}

private struct AuraNavAppenderValue<Value: Hashable>: AuraNavAppender {
    let value: Value

    @available(iOS 16.0, *)
    func auraAppend(to path: inout NavigationPath) { path.append(value) }
}

private final class AuraNavRegistry {
    private var builders: [ObjectIdentifier: (AnyHashable) -> AnyView] = [:]

    func register<D: Hashable, C: View>(_ type: D.Type, destination: @escaping (D) -> C) {
        builders[ObjectIdentifier(type)] = { value in
            guard let base = value.base as? D else { return AnyView(EmptyView()) }
            return AnyView(destination(base).auraSettleTopBar().auraToolbarShownOnIOS15())
        }
    }

    func view(for value: AnyHashable) -> AnyView? {
        builders[ObjectIdentifier(type(of: value.base))]?(value)
    }
}

private final class AuraNavContext: ObservableObject {
    let registry = AuraNavRegistry()
    let path: Binding<AuraNavPath>

    init(path: Binding<AuraNavPath>) { self.path = path }
}

/// The iOS 15 stand-in for `NavigationStack(path:)`. The same context and registry serve both
/// paths, so destinations registered once work with either system.
struct AuraNavigationStack<Content: View>: View {
    @Binding private var path: AuraNavPath
    @AuraStateObject private var context: AuraNavContext
    private let content: Content

    init(path: Binding<AuraNavPath>, @ViewBuilder content: () -> Content) {
        _path = path
        _context = StateObject(wrappedValue: AuraNavContext(path: path))
        self.content = content()
    }

    init<Route: Hashable>(path: Binding<[Route]>, @ViewBuilder content: @escaping () -> Content) {
        let converted = Binding<AuraNavPath>(
            get: {
                var result = AuraNavPath()
                for route in path.wrappedValue { result.append(route) }
                return result
            },
            set: { path.wrappedValue = $0.all(as: Route.self) }
        )
        _path = converted
        _context = StateObject(wrappedValue: AuraNavContext(path: converted))
        self.content = content()
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack(path: Binding(get: { path.native },
                                              set: { path.trim(to: $0.count) })) {
                    content.environmentObject(context)
                }
            } else {
                NavigationView {
                    content
                        .environmentObject(context)
                        // A background is a sibling, not a child of the modified content, so
                        // it needs the same context explicitly. Without it the first value
                        // link traps in AuraNavChain when it tries to read the environment.
                        .auraBackground { AuraNavChain(context: context, path: $path) }
                }
                .navigationViewStyle(.stack)
            }
        }
    }
}

struct AuraPlainNavigationStack<Content: View>: View {
    @State private var path = AuraNavPath()
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        AuraNavigationStack(path: $path) { content }
    }
}

private struct AuraNavChain: View {
    let context: AuraNavContext
    @Binding var path: AuraNavPath

    var body: some View {
        // The link must exist before the tap. iOS 15 does not push a link that appears
        // already active, so keep it in the hierarchy and derive activation from the path.
        // Its destination resolves the path in its OWN body: resolving it here captured an
        // empty page when the link was first built, before the tap appended a value.
        let active = !path.isEmpty
        return NavigationLink(
            destination: AuraNavResolvedDestination(context: context, path: $path),
            isActive: Binding(get: { active },
                              set: { if !$0 { path = AuraNavPath() } })
        ) {
            EmptyView()
        }
    }
}

/// A stable destination value for iOS 15's classic links. The link owns this view early;
/// reading the path in its body makes the pushed page reflect the value appended by the tap.
private struct AuraNavResolvedDestination: View {
    let context: AuraNavContext
    @Binding var path: AuraNavPath

    var body: some View {
        Group {
            if let first = path.first, let destination = context.registry.view(for: first) {
                destination
                    .environmentObject(context)
                    .auraBackground {
                        AuraNavChain(context: context,
                                     path: Binding(get: { path.tail },
                                                   set: { path.withTail($0) }))
                    }
            }
        }
    }
}

private struct AuraNavDestinationRegistrar<D: Hashable, C: View>: ViewModifier {
    @EnvironmentObject private var context: AuraNavContext
    let type: D.Type
    let destination: (D) -> C

    func body(content: Content) -> some View {
        context.registry.register(type, destination: destination)
        return content
    }
}

private struct AuraItemNavDestination<D: Hashable, C: View>: ViewModifier {
    @Binding var item: D?
    let destination: (D) -> C

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.navigationDestination(item: $item) { value in
                destination(value).auraSettleTopBar()
            }
        } else {
            content.auraBackground {
                NavigationLink(destination: Group {
                    if let item { destination(item).auraSettleTopBar().auraToolbarShownOnIOS15() }
                }, isActive: Binding(get: { item != nil },
                                     set: { if !$0 { item = nil } })) {
                    EmptyView()
                }
            }
        }
    }
}

private struct AuraValueLink<D: Hashable, Label: View>: View {
    @EnvironmentObject private var context: AuraNavContext
    let value: D
    let label: Label

    var body: some View {
        if #available(iOS 16.0, *) {
            Button { context.path.wrappedValue.append(value) } label: { label }
        } else {
            // Registry-backed links are only a fallback for call sites that have no
            // concrete destination. A registry lookup here can run before its registrar,
            // and the empty AnyView it builds is then owned by the link for good.
            NavigationLink {
                AuraLazyRegisteredDestination(context: context, value: value)
            } label: {
                label
            }
        }
    }
}

/// Resolves a registry destination when the link's body is displayed, not when the link
/// is first built. Newer systems keep the stable path push used by `auraNavigationLink`.
private struct AuraLazyRegisteredDestination<D: Hashable>: View {
    let context: AuraNavContext
    let value: D

    var body: some View {
        if let destination = context.registry.view(for: AnyHashable(value)) {
            destination.environmentObject(context)
        }
    }
}

/// A classic link with a real destination, independent of registration order. iOS 15
/// keeps a navigation link whose destination cannot turn into an empty page; newer
/// systems keep the same path push as every other value link.
private struct AuraConcreteValueLink<D: Hashable, Destination: View, Label: View>: View {
    @EnvironmentObject private var context: AuraNavContext
    let value: D
    let destination: (D) -> Destination
    let onTap: () -> Void
    let label: Label

    var body: some View {
        if #available(iOS 16.0, *) {
            Button {
                onTap()
                context.path.wrappedValue.append(value)
            } label: {
                label
            }
        } else {
            NavigationLink {
                destination(value)
                    .auraSettleTopBar()
                    .auraToolbarShownOnIOS15()
                    .environmentObject(context)
            } label: {
                label
            }
            .simultaneousGesture(TapGesture().onEnded { onTap() })
        }
    }
}
#endif

#if !os(iOS)
extension View {
    /// Only iPadOS 18 needs the navigation bar nudge; other platforms keep their own layout.
    func auraSettleTopBar() -> some View { self }
}
#endif

extension View {
    #if os(iOS)
    /// Registers a value destination for both native and legacy navigation.
    func auraSettledNavigationDestination<D: Hashable, C: View>(
        for data: D.Type,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View {
        Group {
            if #available(iOS 16.0, *) {
                navigationDestination(for: data) { value in
                    destination(value).auraSettleTopBar()
                }
            } else {
                self
            }
        }
        .modifier(AuraNavDestinationRegistrar(type: data, destination: destination))
    }

    /// Value links push through the path on iOS 16+ and through a registered destination
    /// below that, keeping one call site on every system.
    func auraNavigationLink<D: Hashable, Label: View>(
        value: D,
        @ViewBuilder label: () -> Label
    ) -> some View {
        AuraValueLink(value: value, label: label())
    }

    /// A value link with a concrete destination. On iOS 15 the link owns that destination
    /// directly, so a page can never be empty because a registry registered too late.
    func auraNavigationLink<D: Hashable, Destination: View, Label: View>(
        value: D,
        @ViewBuilder destination: @escaping (D) -> Destination,
        onTap: @escaping () -> Void = {},
        @ViewBuilder label: () -> Label
    ) -> some View {
        AuraConcreteValueLink(value: value, destination: destination, onTap: onTap, label: label())
    }
    #endif

    #if os(iOS)
    /// Item destinations use the native modifier where it exists and a hidden classic link
    /// otherwise.
    func auraSettledNavigationDestination<D: Hashable, C: View>(
        item: Binding<D?>,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View {
        modifier(AuraItemNavDestination(item: item, destination: destination))
    }
    #endif
}

@available(iOS 15.0, macOS 12.0, tvOS 15.0, *)
private struct AuraFocusedBoolBridge<Content: View>: View {
    @FocusState private var focused: Bool
    let binding: Binding<Bool>
    let content: Content

    var body: some View {
        content
            .focused($focused)
            .onAppear { focused = binding.wrappedValue }
            .auraOnChange(of: focused) { newValue in binding.wrappedValue = newValue }
            .auraOnChange(of: binding.wrappedValue) { newValue in focused = newValue }
    }
}

@available(iOS 15.0, macOS 12.0, tvOS 15.0, *)
private struct AuraFocusedValueBridge<Value: Hashable, Content: View>: View {
    @FocusState private var focused: Value?
    let binding: Binding<Value?>
    let value: Value
    let content: Content

    var body: some View {
        content
            .focused($focused, equals: value)
            .onAppear { focused = binding.wrappedValue }
            .auraOnChange(of: focused) { newValue in binding.wrappedValue = newValue }
            .auraOnChange(of: binding.wrappedValue) { newValue in focused = newValue }
    }
}


// MARK: - iOS 15 regex

/// Swift's `Regex` and its `/…/` literals start on iOS 16. `NSRegularExpression` covers the
/// same patterns on iOS 15, so the small set of parsers here keep one implementation.
struct AuraRegexMatch {
    let range: Range<String.Index>
    private let captures: [Substring]

    init(range: Range<String.Index>, captures: [Substring]) {
        self.range = range
        self.captures = captures
    }

    /// Captures are numbered the way Swift Regex numbers them: 1 is the first group.
    /// The stored array is zero-based, and an absent group reads empty instead of trapping.
    subscript(index: Int) -> Substring {
        let capture = index - 1
        guard captures.indices.contains(capture) else { return "" }
        return captures[capture]
    }
}

struct AuraRegex {
    private let pattern: NSRegularExpression

    init(_ pattern: String, options: NSRegularExpression.Options = []) {
        self.pattern = try! NSRegularExpression(pattern: pattern, options: options)
    }

    func firstMatch(in string: String) -> AuraRegexMatch? {
        match(pattern.firstMatch(in: string, range: NSRange(string.startIndex..., in: string)), in: string)
    }

    func prefixMatch(in string: String) -> AuraRegexMatch? {
        guard let found = firstMatch(in: string), found.range.lowerBound == string.startIndex else { return nil }
        return found
    }

    func matches(in string: String) -> [AuraRegexMatch] {
        pattern.matches(in: string, range: NSRange(string.startIndex..., in: string))
            .compactMap { match($0, in: string) }
    }

    private func match(_ result: NSTextCheckingResult?, in string: String) -> AuraRegexMatch? {
        guard let result, let range = Range(result.range, in: string) else { return nil }
        var captures: [Substring] = []
        for index in 1..<result.numberOfRanges {
            guard let capture = Range(result.range(at: index), in: string) else {
                captures.append("")
                continue
            }
            captures.append(string[capture])
        }
        return AuraRegexMatch(range: range, captures: captures)
    }
}

/// `Duration`'s formatted values need iOS 16. These are the two shapes the app uses.
func auraDurationText(seconds: Int) -> String {
    let seconds = max(0, seconds)
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

func auraDurationUnits(seconds: Int) -> String {
    let minutes = max(1, Int((Double(max(0, seconds)) / 60).rounded()))
    if minutes < 60 { return "\(minutes) min" }
    let hours = minutes / 60
    let rest = minutes % 60
    return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
}

/// `Color.resolve(in:)` starts on iOS 17. Converting through the platform colour keeps the
/// same device-RGB components available everywhere.
struct AuraRGB {
    var red: Double
    var green: Double
    var blue: Double
}

func auraRGB(_ color: Color) -> AuraRGB {
    #if os(iOS) || os(tvOS)
    let ui = auraUIColor(color)
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
    ui.getRed(&red, green: &green, blue: &blue, alpha: nil)
    return AuraRGB(red: Double(red), green: Double(green), blue: Double(blue))
    #elseif os(macOS)
    let ns = (NSColor(color).usingColorSpace(.deviceRGB) ?? NSColor.black)
    return AuraRGB(red: Double(ns.redComponent),
                   green: Double(ns.greenComponent),
                   blue: Double(ns.blueComponent))
    #else
    return AuraRGB(red: 0, green: 0, blue: 0)
    #endif
}

// MARK: - iOS 15 view fallback

extension View {
    /// Scroll indicators are hidden app-wide before iOS 16 by the scroll view appearance
    /// set at launch; this keeps the call sites honest on newer systems.
    @ViewBuilder
    func auraScrollIndicatorsHidden() -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            scrollIndicators(.hidden)
        } else {
            self
        }
    }

    /// `containerRelativeFrame` starts on iOS 17. Older systems measure the enclosing
    /// geometry instead; newer ones keep the exact original layout.
    @ViewBuilder
    func auraViewportHeight() -> some View {
        #if os(iOS)
        if #available(iOS 17.0, *) {
            containerRelativeFrame(.vertical) { height, _ in height }
        } else {
            GeometryReader { proxy in
                self.frame(width: proxy.size.width).frame(minHeight: proxy.size.height)
            }
        }
        #else
        self
        #endif
    }
}

extension View {
    /// Drag-preview shapes need SwiftUI's `.dragPreview` content shape, which starts on
    /// iOS 16. Older systems simply keep the plain content shape.
    @ViewBuilder
    func auraDragPreviewContentShape<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            contentShape(.dragPreview, shape)
        } else {
            contentShape(shape)
        }
    }
}

/// The parts of a scroll phase the lyrics need, in a form that also works before iOS 18.
enum AuraScrollPhase {
    case interacting
    case idle
}

private struct AuraScrollPhaseModifier: ViewModifier {
    let perform: (AuraScrollPhase) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, macOS 15.0, tvOS 18.0, *) {
            content.onScrollPhaseChange { _, phase in
                perform(phase == .interacting || phase == .decelerating ? .interacting : .idle)
            }
        } else {
            content.simultaneousGesture(
                DragGesture()
                    .onChanged { _ in perform(.interacting) }
                    .onEnded { _ in perform(.idle) }
            )
        }
    }
}

extension View {
    func auraScrollPhaseChange(_ perform: @escaping (AuraScrollPhase) -> Void) -> some View {
        modifier(AuraScrollPhaseModifier(perform: perform))
    }

    /// Spring animations introduced in iOS 17: older systems get the closest spring that
    /// has been available since iOS 13.
    @ViewBuilder
    func auraSettleAnimation(duration: Double) -> some View {
        if #available(iOS 17.0, *) {
            animation(.smooth(duration: duration), value: duration)
        } else {
            animation(.easeOut(duration: duration), value: duration)
        }
    }
}

/// Springs for `withAnimation` and stored properties, where a view modifier cannot be used.
@available(iOS 17.0, *)
func auraSmoothSpring(duration: Double) -> Animation { .smooth(duration: duration) }

@available(iOS 17.0, *)
func auraSnappySpring(duration: Double) -> Animation { .snappy(duration: duration) }

/// `withAnimation` cannot take a view modifier, so spring call sites take this closure on
/// older systems and keep the same spring where it exists.
func auraAnimateSpring(duration: Double, _ body: @escaping () -> Void) {
    if #available(iOS 17.0, *) {
        withAnimation(.smooth(duration: duration), body)
    } else {
        withAnimation(.easeOut(duration: duration), body)
    }
}

// MARK: - Main actor from callbacks

/// `MainActor.assumeIsolated` starts on iOS 17. Callbacks that are documented to arrive on
/// the main queue need the same synchronous hop on older systems; Swift 5 permits the direct
/// main-actor call inside that hop, which is what the fallback does.
func auraAssumeIsolated<T>(_ body: @escaping @MainActor () -> T) -> T {
    if #available(iOS 17.0, *) {
        return MainActor.assumeIsolated(body)
    }
    // `MainActor.assumeIsolated` is iOS 17+. Both invocations below are on the main queue,
    // so erase the compile-time actor annotation for the synchronous hop.
    let mainBody = unsafeBitCast(body, to: (@Sendable () -> T).self)
    if Thread.isMainThread {
        return mainBody()
    }
    var result: T!
    DispatchQueue.main.sync { result = mainBody() }
    return result
}

// MARK: - iOS 15 image rendering

#if os(iOS)
/// `ImageRenderer` starts on iOS 16. Older systems host the same SwiftUI view and draw its
/// layer, so covers and shared pictures still exist rather than disappearing on iOS 15.
func auraRenderUIImage<Content: View>(
    _ content: Content,
    scale: CGFloat = UIScreen.main.scale,
    opaque: Bool = false,
    size: CGSize? = nil
) -> UIImage? {
    AuraMainRender(content: content, scale: scale, opaque: opaque, size: size).render()
}

/// Rendering must happen on the main actor. `assumeIsolated` starts on iOS 17 before which
/// a synchronous main-queue hop is the only way to get a result back to the caller.
private struct AuraMainRender<Content: View> {
    let content: Content
    let scale: CGFloat
    let opaque: Bool
    let size: CGSize?

    func render() -> UIImage? {
        auraAssumeIsolated {
            auraRenderUIImageOnMain(content, scale: scale, opaque: opaque, size: size)
        }
    }
}

@MainActor
private func auraRenderUIImageOnMain<Content: View>(
    _ content: Content,
    scale: CGFloat,
    opaque: Bool,
    size: CGSize?
) -> UIImage? {
    if #available(iOS 16.0, *) {
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        renderer.isOpaque = opaque
        return renderer.uiImage
    }

    let hosting = UIHostingController(rootView: content)
    let target = size ?? hosting.view.sizeThatFits(CGSize(width: 4096, height: 4096))
    guard target.width > 0, target.height > 0 else { return nil }
    hosting.view.bounds = CGRect(origin: .zero, size: target)
    hosting.view.backgroundColor = opaque ? .black : .clear
    hosting.view.setNeedsLayout()
    hosting.view.layoutIfNeeded()

    let format = UIGraphicsImageRendererFormat.default()
    format.scale = scale
    format.opaque = opaque
    return UIGraphicsImageRenderer(size: target, format: format).image { _ in
        hosting.view.drawHierarchy(in: hosting.view.bounds, afterScreenUpdates: true)
    }
}
#endif

// MARK: - iOS 13 compatibility

/// SwiftUI's `@AuraStateObject` starts on iOS 14. Keeping the object in `@State` and observing
/// it with `@ObservedObject` gives the same lifetime and the same bindings on iOS 13.
@propertyWrapper
struct AuraStateObject<Object: ObservableObject>: DynamicProperty {
    private final class Box {
        let object: Object
        init(_ make: () -> Object) { object = make() }
    }

    @State private var box: Box
    @ObservedObject private var observed: Object

    init(wrappedValue: @autoclosure @escaping () -> Object) {
        let box = Box(wrappedValue)
        _box = State(initialValue: box)
        _observed = ObservedObject(wrappedValue: box.object)
    }

    var wrappedValue: Object { observed }
    var projectedValue: ObservedObject<Object>.Wrapper { _observed.projectedValue }
}

/// `@AuraAppStorage` starts on iOS 14. This reads and writes the same keys through `UserDefaults`
/// and keeps a local `@State` copy so the view refreshes on change.
@propertyWrapper
struct AuraAppStorage<Value>: DynamicProperty {
    @State private var value: Value
    private let key: String
    private let defaults: UserDefaults
    private let read: (UserDefaults, String) -> Value?
    private let write: (UserDefaults, String, Value) -> Void

    private init(
        key: String,
        store: UserDefaults,
        read: @escaping (UserDefaults, String) -> Value?,
        write: @escaping (UserDefaults, String, Value) -> Void,
        initial: Value
    ) {
        self.key = key
        self.defaults = store
        self.read = read
        self.write = write
        _value = State(initialValue: read(store, key) ?? initial)
    }

    /// String-backed enums, and `String` itself.
    init(wrappedValue: Value, _ key: String, store: UserDefaults = .standard)
    where Value: RawRepresentable, Value.RawValue == String {
        self.init(
            key: key,
            store: store,
            read: { defaults, key in
                guard let raw = defaults.string(forKey: key) else { return nil }
                return Value(rawValue: raw)
            },
            write: { defaults, key, value in defaults.set(value.rawValue, forKey: key) },
            initial: wrappedValue
        )
    }

    init(wrappedValue: Value, _ key: String, store: UserDefaults = .standard) where Value == String {
        self.init(
            key: key,
            store: store,
            read: { defaults, key in defaults.string(forKey: key) },
            write: { defaults, key, value in defaults.set(value, forKey: key) },
            initial: wrappedValue
        )
    }

    init(wrappedValue: Value, _ key: String, store: UserDefaults = .standard) where Value == Bool {
        self.init(
            key: key,
            store: store,
            read: { defaults, key in defaults.object(forKey: key) as? Bool },
            write: { defaults, key, value in defaults.set(value, forKey: key) },
            initial: wrappedValue
        )
    }

    init(wrappedValue: Value, _ key: String, store: UserDefaults = .standard) where Value == Int {
        self.init(
            key: key,
            store: store,
            read: { defaults, key in defaults.object(forKey: key) as? Int },
            write: { defaults, key, value in defaults.set(value, forKey: key) },
            initial: wrappedValue
        )
    }

    init(_ key: String, store: UserDefaults = .standard) where Value == String? {
        self.init(
            key: key,
            store: store,
            read: { defaults, key in defaults.string(forKey: key) },
            write: { defaults, key, value in
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            },
            initial: nil
        )
    }

    var wrappedValue: Value {
        get { value }
        nonmutating set {
            value = newValue
            write(defaults, key, newValue)
        }
    }

    var projectedValue: Binding<Value> {
        Binding(get: { value }, set: { wrappedValue = $0 })
    }
}

/// `@AuraFocusState` starts on iOS 15. On older systems it is a plain bound value; focus itself
/// is driven by UIKit where it matters, so the binding stays source-compatible.
@propertyWrapper
struct AuraFocusState<Value: Hashable>: DynamicProperty {
    @State private var value: Value

    init(wrappedValue: Value) { _value = State(initialValue: wrappedValue) }
    init() where Value == Bool { _value = State(initialValue: false) }
    init() where Value: ExpressibleByNilLiteral { _value = State(initialValue: nil) }

    var wrappedValue: Value {
        get { value }
        nonmutating set { value = newValue }
    }

    var projectedValue: Binding<Value> { $value }
}

/// The display-mode values used at call sites, without the iOS 14 type.
enum AuraTitleDisplayMode {
    case automatic, inline, large
}

extension View {
    func auraForegroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(foregroundStyle(style))
        } else if let color = style as? Color {
            return AnyView(foregroundColor(color))
        }
        return AnyView(foregroundColor(.primary))
    }

    func auraIgnoresSafeArea(_ edges: Edge.Set = .all) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return AnyView(ignoresSafeArea(edges: edges))
        }
        return AnyView(edgesIgnoringSafeArea(edges))
    }
}

enum AuraSafeAreaRegion {
    case all
    case container
    case keyboard
}

extension View {
    /// The region-taking overload cannot share the unlabelled spelling with `Edge.Set`
    /// without an ambiguity on `.all`, so call sites use `region:`.
    func auraIgnoresSafeArea(region: AuraSafeAreaRegion, edges: Edge.Set = .all) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            switch region {
            case .all: return AnyView(ignoresSafeArea(.all, edges: edges))
            case .container: return AnyView(ignoresSafeArea(.container, edges: edges))
            case .keyboard: return AnyView(ignoresSafeArea(.keyboard, edges: edges))
            }
        }
        return AnyView(edgesIgnoringSafeArea(edges))
    }

    func auraNavigationTitle(_ title: LocalizedStringKey) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return AnyView(navigationTitle(title))
        }
        return AnyView(navigationBarTitle(Text(title)))
    }

    func auraNavigationTitle(_ title: String) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return AnyView(navigationTitle(Text(verbatim: title)))
        }
        return AnyView(navigationBarTitle(Text(verbatim: title)))
    }

    func auraNavigationTitle(_ title: Text) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return AnyView(navigationTitle(title))
        }
        return AnyView(navigationBarTitle(title))
    }

    func auraNavigationBarTitleDisplayMode(_ mode: AuraTitleDisplayMode) -> some View {
        #if os(iOS)
        if #available(iOS 14.0, *) {
            switch mode {
            case .automatic: return AnyView(navigationBarTitleDisplayMode(.automatic))
            case .inline: return AnyView(navigationBarTitleDisplayMode(.inline))
            case .large: return AnyView(navigationBarTitleDisplayMode(.large))
            }
        }
        #endif
        return AnyView(self)
    }

    /// Toolbar items are collected by a custom builder so iOS 13 never has to name the
    /// iOS 14 `ToolbarContent` protocol. Each item becomes a native `ToolbarItem` only
    /// where the platform has it; older systems keep the uncluttered screen.
    func auraToolbar(@AuraToolbarBuilder content: () -> [AuraToolbarItem]) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            let items = content()
            return AnyView(items.reduce(AnyView(self)) { view, item in
                AnyView(view.toolbar {
                    ToolbarItem(placement: item.placement.native) { item.label }
                })
            })
        }
        return AnyView(self)
    }

    /// `swipeActions` needs iOS 15. Older systems keep the row and its context menu.
    @ViewBuilder
    func auraSwipeActions<Actions: View>(
        edge: HorizontalEdge = .trailing,
        allowsFullSwipe: Bool = true,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        if #available(iOS 15.0, macOS 13.0, tvOS 15.0, *) {
            swipeActions(edge: edge, allowsFullSwipe: allowsFullSwipe, content: actions)
        } else {
            self
        }
    }

    func auraTint(_ color: Color?) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(tint(color))
        }
        return AnyView(accentColor(color))
    }

    func auraOnOpenURL(perform action: @escaping (URL) -> Void) -> some View {
        #if os(iOS)
        if #available(iOS 14.0, *) {
            return AnyView(onOpenURL(perform: action))
        }
        #elseif os(macOS)
        if #available(macOS 11.0, *) {
            return AnyView(onOpenURL(perform: action))
        }
        #endif
        return AnyView(self)
    }

    func auraFocused(_ binding: Binding<Bool>) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(AuraFocusedBoolBridge(binding: binding, content: self))
        }
        return AnyView(self)
    }

    func auraFocused<Value: Hashable>(_ binding: Binding<Value?>, equals value: Value) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(AuraFocusedValueBridge(binding: binding, value: value, content: self))
        }
        return AnyView(self)
    }

    func auraAnimation(_ animation: Animation?, value: some Equatable) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(self.animation(animation, value: value))
        }
        return AnyView(self.animation(animation))
    }

    func auraDynamicTypeSize(isPad: Bool) -> some View {
        #if os(iOS)
        if #available(iOS 15.0, *) {
            return AnyView(dynamicTypeSize(
                isPad ? .xxxLarge ... .accessibility5 : .xSmall ... .accessibility5
            ))
        }
        #endif
        return AnyView(self)
    }

    func auraFullScreenCover<Content: View>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        #if os(iOS)
        if #available(iOS 14.0, *) {
            return AnyView(fullScreenCover(isPresented: isPresented, onDismiss: onDismiss, content: content))
        }
        #endif
        return AnyView(sheet(isPresented: isPresented, onDismiss: onDismiss, content: content))
    }
}

private struct AuraTaskModifier: ViewModifier {
    @State private var started = false
    let action: () async -> Void

    func body(content: Content) -> some View {
        content.onAppear {
            guard !started else { return }
            started = true
            Task { await action() }
        }
    }
}

extension View {
    func auraTask(priority: TaskPriority? = nil, _ action: @escaping @Sendable () async -> Void) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(task(priority: priority ?? .medium, action))
        }
        return AnyView(modifier(AuraTaskModifier(action: action)))
    }
}

extension View {
    /// The notice alert in the app root only needs a title, so one shim covers both
    /// the iOS 15 alert builder and the older `Alert` value.
    func auraNoticeAlert(_ message: String, isPresented: Binding<Bool>) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(alert(Text(verbatim: message), isPresented: isPresented) {})
        }
        return AnyView(alert(isPresented: isPresented) { Alert(title: Text(verbatim: message)) })
    }

    func auraInteractiveDismissDisabled(_ disabled: Bool = true) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(interactiveDismissDisabled(disabled))
        }
        return AnyView(self)
    }
}
