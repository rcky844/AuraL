import SwiftUI
#if os(iOS)
import UIKit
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
    }

    /// The 26 glass button style, with a plain material-backed button on 18 and 15.
    /// `padding` is only applied to the fallback, where the system style no longer supplies it.
    @ViewBuilder
    func auraGlassButton<S: Shape>(
        in shape: S,
        padding: EdgeInsets = EdgeInsets()
    ) -> some View {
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
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(hidden, for: .top)
        } else {
            self
        }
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
                    .accessibilityHidden(true)
            }
        } else {
            self
        }
    }

    /// Every pushed page gets the same immediate top-bar nudge, whether it is registered
    /// by value, by item, or with a direct `NavigationLink`.
    func auraSettledNavigationDestination<D: Hashable, C: View>(
        for data: D.Type,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View {
        navigationDestination(for: data) { value in
            destination(value).auraSettleTopBar()
        }
    }

    func auraSettledNavigationDestination<D: Hashable, C: View>(
        item: Binding<D?>,
        @ViewBuilder destination: @escaping (D) -> C
    ) -> some View {
        navigationDestination(item: item) { value in
            destination(value).auraSettleTopBar()
        }
    }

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

    @ViewBuilder
    private func legacyGlass<S: Shape>(in shape: S, tint: Color?) -> some View {
        background {
            shape.fill(.ultraThinMaterial)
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
            .background {
                shape.fill(.ultraThinMaterial)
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
            onChange(of: value, initial: initial, perform: perform)
        } else {
            AuraLegacyOnChange(value: value, initial: initial, perform: perform, content: self)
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
        .foregroundStyle(.secondary)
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
func auraContentUnavailable(title: String, systemImage: String, description: Text? = nil) -> some View {
    auraContentUnavailable {
        Label(title, systemImage: systemImage)
            .font(.title2)
            .foregroundStyle(.primary)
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
            AuraLabeledRow(label: Text(titleKey), content: Text(value).foregroundStyle(.secondary))
        }
    }

    @ViewBuilder
    func auraLabeledContent(_ title: String, value: String) -> some View {
        if #available(iOS 16.0, macOS 13.0, tvOS 16.0, *) {
            LabeledContent(title, value: value)
        } else {
            AuraLabeledRow(label: Text(title), content: Text(value).foregroundStyle(.secondary))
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
}

#if !os(iOS)
extension View {
    /// Only iPadOS 18 needs the navigation bar nudge; other platforms keep their own layout.
    func auraSettleTopBar() -> some View { self }
}
#endif
