import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Localization

/// `String(localized:)` arrived in iOS 15. Call sites go through this helper so the same
/// key resolves through the native API on newer systems and the string table on iOS 13.
/// A separate name avoids an overload race with the SDK's own initializer.
func auraLocalized(_ key: String,
                   table: String? = nil,
                   bundle: Bundle? = nil,
                   locale: Locale = .current,
                   comment: StaticString? = nil) -> String {
    if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
        return String(localized: String.LocalizationValue(stringLiteral: key),
                      table: table,
                      bundle: bundle,
                      locale: locale,
                      comment: comment)
    }
    return NSLocalizedString(key,
                             tableName: table,
                             bundle: bundle ?? .main,
                             comment: comment.map { "\($0)" } ?? "")
}

// MARK: - Semantic colours and styles

/// The iOS 15 hierarchical shape styles have no iOS 13 counterpart. These map the styles
/// Aura uses onto semantic colours the older SDK already has.
enum AuraSemanticStyle {
    case primary, secondary, tertiary, quaternary
}

extension View {
    /// Explicit colours are used at the iOS call sites: the native `foregroundStyle` is an
    /// iOS 15 API, while `foregroundColor` works all the way back to iOS 13.
    func auraForegroundColor(_ color: Color) -> some View {
        foregroundColor(color)
    }

    func auraForegroundStyle(_ style: AuraSemanticStyle) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch style {
            case .primary: return AnyView(foregroundStyle(HierarchicalShapeStyle.primary))
            case .secondary: return AnyView(foregroundStyle(HierarchicalShapeStyle.secondary))
            case .tertiary: return AnyView(foregroundStyle(HierarchicalShapeStyle.tertiary))
            case .quaternary: return AnyView(foregroundStyle(HierarchicalShapeStyle.quaternary))
            }
        }
        switch style {
        case .primary: return AnyView(foregroundColor(Color.primary))
        case .secondary: return AnyView(foregroundColor(Color.secondary))
        case .tertiary: return AnyView(foregroundColor(Color.secondary.opacity(0.6)))
        case .quaternary: return AnyView(foregroundColor(Color.secondary.opacity(0.4)))
        }
    }
}

extension Color {
    /// Hierarchical `ShapeStyle`s are iOS 15 and are not themselves `Color`s in newer SDKs.
    /// These helpers keep ternary expressions as plain colours, which the iOS 13
    /// `foregroundColor` and `background` overloads already understand.
    static var auraQuinary: Color { Color.secondary.opacity(0.06) }
    static var auraTertiary: Color { Color.secondary.opacity(0.6) }
    static var auraQuaternary: Color { Color.secondary.opacity(0.4) }

    /// Named accents from iOS 15 with iOS 13-safe RGB fallbacks.
    static var auraTeal: Color {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) { return .teal }
        return Color(red: 0.0, green: 0.48, blue: 0.48)
    }

    static var auraIndigo: Color {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) { return .indigo }
        return Color(red: 0.29, green: 0.33, blue: 0.83)
    }

    static var auraMint: Color {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) { return .mint }
        return Color(red: 0.0, green: 0.69, blue: 0.58)
    }

    static var auraCyan: Color {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) { return .cyan }
        return Color(red: 0.0, green: 0.55, blue: 1.0)
    }
}

// MARK: - Accessibility

extension View {
    func auraAccessibilityHidden(_ hidden: Bool) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return AnyView(accessibilityHidden(hidden))
        }
        return AnyView(accessibility(hidden: hidden))
    }

    func auraAccessibilityLabel(_ label: Text) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return AnyView(accessibilityLabel(label))
        }
        return AnyView(accessibility(label: label))
    }

    func auraAccessibilityLabel<S: StringProtocol>(_ label: S) -> some View {
        auraAccessibilityLabel(Text(verbatim: String(label)))
    }

    func auraAccessibilityLabel(_ labelKey: LocalizedStringKey) -> some View {
        auraAccessibilityLabel(Text(labelKey))
    }
}

/// `openURL` needs iOS 14. Opening through the shared application is available on iOS 13
/// and keeps the same completion-based fallback behaviour.
func auraOpen(_ url: URL, completion: ((Bool) -> Void)? = nil) {
    #if os(iOS)
    UIApplication.shared.open(url, options: [:]) { accepted in completion?(accepted) }
    #elseif os(macOS)
    completion?(NSWorkspace.shared.open(url))
    #else
    completion?(false)
    #endif
}

/// `Link` needs iOS 14. The fallback is a plain button that opens the same URL; the
/// interaction is deliberately unchanged on newer systems.
struct AuraLink<Label: View>: View {
    let destination: URL
    let label: Label

    init(destination: URL, @ViewBuilder label: () -> Label) {
        self.destination = destination
        self.label = label()
    }

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            Link(destination: destination) { label }
        } else {
            Button { auraOpen(destination) } label: { label }
                .auraButtonStyle(.plain)
        }
    }
}

/// `ColorPicker` needs iOS 14. Older systems get the same colour through three sliders,
/// which keeps custom accents reachable without using any newer API.
struct AuraColorPicker<Label: View>: View {
    @Binding var selection: Color
    let supportsOpacity: Bool
    let label: Label

    init(selection: Binding<Color>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) {
        self._selection = selection
        self.supportsOpacity = supportsOpacity
        self.label = label()
    }

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            ColorPicker(selection: $selection, supportsOpacity: supportsOpacity) { label }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                label
                ForEach(0..<(supportsOpacity ? 4 : 3), id: \.self) { index in
                    Slider(value: component(index), in: 0...1)
                }
            }
        }
    }

    private func component(_ index: Int) -> Binding<Double> {
        Binding(
            get: {
                let rgb = auraRGB(selection)
                switch index {
                case 0: return rgb.red
                case 1: return rgb.green
                case 2: return rgb.blue
                default: return 1
                }
            },
            set: { value in
                let rgb = auraRGB(selection)
                let red = index == 0 ? value : rgb.red
                let green = index == 1 ? value : rgb.green
                let blue = index == 2 ? value : rgb.blue
                selection = Color(.sRGB, red: red, green: green, blue: blue)
            }
        )
    }
}

// MARK: - Formatting

/// `Date.formatted`, `Int.formatted` and the format-style initializers of `Text` all start
/// on iOS 15. These wrappers use the older Foundation formatters on iOS 13 and keep the
/// same call-site shape on every system.
private func auraDateFormatter(template: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = .current
    formatter.timeZone = .current
    formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: .current)
        ?? template
    return formatter
}

extension Date {
    func auraFormattedHour() -> String { auraDateFormatter(template: "j").string(from: self) }

    func auraFormattedHourMinute() -> String { auraDateFormatter(template: "jm").string(from: self) }

    func auraFormattedWeekdayHourMinute() -> String { auraDateFormatter(template: "EEEE jm").string(from: self) }

    func auraFormattedMonthDay() -> String { auraDateFormatter(template: "MMMd").string(from: self) }

    func auraFormattedDayMonth() -> String { auraDateFormatter(template: "d MMMM").string(from: self) }

    func auraFormattedWeekdayMonthDay() -> String { auraDateFormatter(template: "EEEE, MMM d").string(from: self) }

    func auraFormattedHourMinuteSecondFraction() -> String {
        auraDateFormatter(template: "jmss.SS").string(from: self)
    }

    func auraFormattedAbbreviatedDate() -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeZone = .current
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: self)
    }

    func auraFormattedTimeShortened() -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeZone = .current
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: self)
    }

    func auraFormattedRelativeNamed() -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = .current
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: self, relativeTo: Date())
    }
}

extension Int {
    func auraFormattedNumber(fractionDigits: Int = 0, alwaysSign: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        if alwaysSign { formatter.positivePrefix = "+" }
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }
}

extension Double {
    func auraFormattedPercent() -> String {
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.numberStyle = .percent
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }

    func auraFormattedNumber(fractionDigits: Int = 0, alwaysSign: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        if alwaysSign { formatter.positivePrefix = "+" }
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }
}

extension Int64 {
    func auraFormattedByteCount() -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useAll]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: self)
    }
}

// MARK: - View chrome available only on newer SDKs

/// `Menu` needs iOS 14. Older systems open the same controls in a sheet, which keeps
/// every action reachable even though there is no system pop-up menu.
struct AuraMenu<Label: View, Content: View>: View {
    @State private var isPresented = false

    let label: Label
    let content: Content

    init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.content = content()
        self.label = label()
    }

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            Menu(content: { content }, label: { label })
        } else {
            Button { isPresented = true } label: { label }
                .sheet(isPresented: $isPresented) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Spacer(); Button("Done") { isPresented = false } }
                        content
                        Spacer()
                    }
                    .padding()
                }
        }
    }
}

/// The toolbar placements Aura uses, without naming the iOS 14 type at iOS 13 call sites.
enum AuraToolbarPlacement {
    case cancellationAction
    case confirmationAction
    case principal
    case primaryAction
    case topBarLeading
    case topBarTrailing
    case navigationBarLeading
    case navigationBarTrailing
    case bottomBar

    static var auraTopBarLeading: AuraToolbarPlacement { .topBarLeading }
    static var auraTopBarTrailing: AuraToolbarPlacement { .topBarTrailing }

    @available(iOS 14.0, macOS 11.0, tvOS 14.0, *)
    var native: ToolbarItemPlacement {
        switch self {
        case .cancellationAction: return .cancellationAction
        case .confirmationAction: return .confirmationAction
        case .principal: return .principal
        case .primaryAction: return .primaryAction
        case .topBarLeading:
            if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) { return .topBarLeading }
            return .navigationBarLeading
        case .topBarTrailing:
            if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) { return .topBarTrailing }
            return .navigationBarTrailing
        case .navigationBarLeading: return .navigationBarLeading
        case .navigationBarTrailing: return .navigationBarTrailing
        case .bottomBar: return .bottomBar
        }
    }
}

struct AuraToolbarItem {
    let placement: AuraToolbarPlacement
    let label: AnyView

    init<Label: View>(placement: AuraToolbarPlacement, @ViewBuilder label: () -> Label) {
        self.placement = placement
        self.label = AnyView(label())
    }
}

@resultBuilder
enum AuraToolbarBuilder {
    static func buildExpression(_ item: AuraToolbarItem) -> [AuraToolbarItem] { [item] }
    static func buildBlock(_ groups: [AuraToolbarItem]...) -> [AuraToolbarItem] { groups.flatMap { $0 } }
    static func buildOptional(_ group: [AuraToolbarItem]?) -> [AuraToolbarItem] { group ?? [] }
    static func buildEither(first: [AuraToolbarItem]) -> [AuraToolbarItem] { first }
    static func buildEither(second: [AuraToolbarItem]) -> [AuraToolbarItem] { second }
    static func buildArray(_ groups: [[AuraToolbarItem]]) -> [AuraToolbarItem] { groups.flatMap { $0 } }
    static func buildLimitedAvailability(_ group: [AuraToolbarItem]) -> [AuraToolbarItem] { group }
}

/// `ScrollViewReader` needs iOS 14. The proxy is a no-op below that, so the same
/// `.id(...)`-based scrolling code compiles and simply leaves the scroll position alone.
struct AuraScrollProxy {
    private let native: Any?

    @available(iOS 14.0, macOS 11.0, tvOS 14.0, *)
    init(native: ScrollViewProxy) { self.native = native }

    init() { native = nil }

    func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            (native as? ScrollViewProxy)?.scrollTo(id, anchor: anchor)
        }
    }
}

struct AuraScrollViewReader<Content: View>: View {
    let content: (AuraScrollProxy) -> Content

    init(@ViewBuilder content: @escaping (AuraScrollProxy) -> Content) {
        self.content = content
    }

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            AnyView(ScrollViewReader { proxy in content(AuraScrollProxy(native: proxy)) })
        } else {
            AnyView(content(AuraScrollProxy()))
        }
    }
}

extension View {
    @ViewBuilder
    func auraOverlay<Content: View>(
        alignment: Alignment = .center,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            overlay(alignment: alignment, content: content)
        } else {
            overlay(content(), alignment: alignment)
        }
    }

    @ViewBuilder
    func auraBackground<Content: View>(
        alignment: Alignment = .center,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            background(alignment: alignment, content: content)
        } else {
            background(content(), alignment: alignment)
        }
    }

    /// Force the pre-15 colour overload: `.background(.red.opacity(...))` binds to the
    /// iOS 15 `ignoresSafeAreaEdges` overload under Xcode 26's availability checks.
    func auraBackgroundColor(_ color: Color) -> some View {
        background(color)
    }

    /// `prompt:` on a field needs iOS 15. The title is still shown by the field on iOS 13.
    func auraPrompt(_ prompt: Text?) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(self.prompt(prompt))
        }
        return AnyView(self)
    }

    /// The `background(_:in:)` overload with a `ShapeStyle` starts on iOS 15. Filling the
    /// shape and using the older view-based `background` keeps the call sites unchanged.
    func auraBackground<S: Shape, T: ShapeStyle>(
        _ style: T,
        in shape: S,
        alignment: Alignment = .center
    ) -> some View {
        background(shape.fill(style), alignment: alignment)
    }

    @ViewBuilder
    func auraMask<Content: View>(
        alignment: Alignment = .center,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            mask(alignment: alignment) { content() }
        } else {
            mask(content())
        }
    }

    @ViewBuilder
    func auraSafeAreaInset<Content: View>(
        edge: Edge,
        spacing: CGFloat = 0,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch edge {
            case .top: safeAreaInset(edge: VerticalEdge.top, spacing: spacing, content: content)
            case .bottom: safeAreaInset(edge: VerticalEdge.bottom, spacing: spacing, content: content)
            case .leading: safeAreaInset(edge: HorizontalEdge.leading, spacing: spacing, content: content)
            case .trailing: safeAreaInset(edge: HorizontalEdge.trailing, spacing: spacing, content: content)
            default: self
            }
        } else {
            switch edge {
            case .top:
                VStack(spacing: spacing) { content(); self }
            case .bottom:
                VStack(spacing: spacing) { self; content() }
            case .leading:
                HStack(spacing: spacing) { content(); self }
            case .trailing:
                HStack(spacing: spacing) { self; content() }
            default:
                self
            }
        }
    }

    /// `scenePhase` needs iOS 14. On iOS 13 the app is active whenever it is on screen,
    /// which is enough for the one place Aura needs to notice the transition.
    @ViewBuilder
    func auraScenePhaseChange(
        initial: Bool = false,
        perform: @escaping (AuraScenePhase) -> Void
    ) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            modifier(AuraScenePhaseChange(initial: initial, perform: perform))
        } else {
            onAppear { if initial { perform(.active) } }
        }
    }
}

enum AuraScenePhase: Equatable {
    case active, inactive, background
}

@available(iOS 14.0, macOS 11.0, tvOS 14.0, *)
private struct AuraScenePhaseChange: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let initial: Bool
    let perform: (AuraScenePhase) -> Void

    func body(content: Content) -> some View {
        content
            .onAppear { if initial { perform(map(phase)) } }
            .onChange(of: phase) { perform(map($0)) }
    }

    private func map(_ phase: ScenePhase) -> AuraScenePhase {
        switch phase {
        case .active: return .active
        case .inactive: return .inactive
        case .background: return .background
        @unknown default: return .active
        }
    }
}

enum AuraListRowSeparator {
    case automatic, hidden, visible
}

extension View {
    @ViewBuilder
    func auraListRowSeparator(_ separator: AuraListRowSeparator) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch separator {
            case .automatic: listRowSeparator(.automatic)
            case .hidden: listRowSeparator(.hidden)
            case .visible: listRowSeparator(.visible)
            }
        } else {
            self
        }
    }
}

enum AuraControlSize {
    case mini, small, regular, large, extraLarge
}

extension View {
    @ViewBuilder
    func auraControlSize(_ size: AuraControlSize) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch size {
            case .mini: controlSize(.mini)
            case .small: controlSize(.small)
            case .regular: controlSize(.regular)
            case .large, .extraLarge: controlSize(.large)
            }
        } else {
            self
        }
    }
}

enum AuraButtonStyle {
    case plain, borderless, bordered, borderedProminent
}

extension View {
    @ViewBuilder
    func auraButtonStyle(_ style: AuraButtonStyle) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch style {
            case .plain: buttonStyle(.plain)
            case .borderless: buttonStyle(.borderless)
            case .bordered: buttonStyle(.bordered)
            case .borderedProminent: buttonStyle(.borderedProminent)
            }
        } else {
            buttonStyle(.plain)
        }
    }
}

enum AuraTextInputAutocapitalization {
    case never, words, sentences, characters
}

extension View {
    @ViewBuilder
    func auraTextInputAutocapitalization(_ style: AuraTextInputAutocapitalization) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch style {
            case .never: textInputAutocapitalization(.never)
            case .words: textInputAutocapitalization(.words)
            case .sentences: textInputAutocapitalization(.sentences)
            case .characters: textInputAutocapitalization(.characters)
            }
        } else {
            #if os(iOS)
            switch style {
            case .never: autocapitalization(.none)
            case .words: autocapitalization(.words)
            case .sentences: autocapitalization(.sentences)
            case .characters: autocapitalization(.allCharacters)
            }
            #else
            self
            #endif
        }
    }
}

enum AuraSubmitLabel {
    case done, go, next, search
}

extension View {
    @ViewBuilder
    func auraSubmitLabel(_ label: AuraSubmitLabel) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch label {
            case .done: submitLabel(.done)
            case .go: submitLabel(.go)
            case .next: submitLabel(.next)
            case .search: submitLabel(.search)
            }
        } else {
            self
        }
    }
}

enum AuraTextCase {
    case uppercase
}

extension View {
    @ViewBuilder
    func auraTextCase(_ transform: AuraTextCase?) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *), let transform {
            switch transform {
            case .uppercase: textCase(.uppercase)
            }
        } else {
            self
        }
    }
}

// MARK: - Typography

extension Font {
    /// `caption2` starts on iOS 14. The system face keeps the newer size where it exists.
    static var auraCaption2: Font {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return Font.system(Font.TextStyle.caption2, design: .default)
        }
        return Font.system(Font.TextStyle.caption, design: .default)
    }
}

extension Font.TextStyle {
    static var auraCaption2: Font.TextStyle {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) { return .caption2 }
        return .caption
    }
}

extension Font {
    /// `title2` and `title3` need iOS 14. The headline face is the closest iOS 13 style.
    static var auraTitle2: Font {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) { return .title2 }
        return Font.system(.headline, design: .default)
    }

    static var auraTitle3: Font {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) { return .title3 }
        return Font.system(.headline, design: .default)
    }
}

extension Font {
    /// Monospaced digits start on iOS 15. Older systems keep the font as-is.
    func auraMonospacedDigit() -> Font {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) { return monospacedDigit() }
        return self
    }

    /// `monospaced()` starts on iOS 15.
    func auraMonospaced() -> Font {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) { return monospaced() }
        return self
    }

    /// `custom(_:size:relativeTo:)` and `custom(_:fixedSize:)` need iOS 14. Both fall back to
    /// the fixed-size initializer, which has been available since iOS 13.
    static func auraCustom(_ name: String, size: CGFloat, relativeTo textStyle: Font.TextStyle) -> Font {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return .custom(name, size: size, relativeTo: textStyle)
        }
        return .custom(name, size: size)
    }

    static func auraCustom(_ name: String, fixedSize size: CGFloat) -> Font {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            return .custom(name, fixedSize: size)
        }
        return .custom(name, size: size)
    }
}

/// `@ScaledMetric` needs iOS 14. On iOS 13 the base size is scaled through `UIFontMetrics`,
/// which tracks the same content-size category without the newer property wrapper.
@propertyWrapper
struct AuraScaledMetric {
    private let base: CGFloat

    init(wrappedValue: CGFloat) { base = wrappedValue }
    init(wrappedValue: CGFloat, relativeTo: Font.TextStyle) { base = wrappedValue }

    var wrappedValue: CGFloat {
        #if os(iOS)
        return UIFontMetrics.default.scaledValue(for: base)
        #else
        return base
        #endif
    }
}

extension View {
    @ViewBuilder
    func auraMonospacedDigit() -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            monospacedDigit()
        } else {
            self
        }
    }
}

enum AuraTextSelection {
    case enabled, disabled
}

extension View {
    @ViewBuilder
    func auraTextSelection(_ selection: AuraTextSelection) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch selection {
            case .enabled: textSelection(.enabled)
            case .disabled: textSelection(.disabled)
            }
        } else {
            self
        }
    }
}

enum AuraButtonBorderShape {
    case capsule, roundedRectangle
}

extension View {
    @ViewBuilder
    func auraButtonBorderShape(_ shape: AuraButtonBorderShape) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch shape {
            case .capsule: buttonBorderShape(.capsule)
            case .roundedRectangle: buttonBorderShape(.roundedRectangle)
            }
        } else {
            self
        }
    }
}

// MARK: - Progress

struct AuraProgressView: View {
    private enum Content {
        case spinner
        case text(String)
        case value(Double, Double)
    }

    private let content: Content

    init() { content = .spinner }
    init(_ title: String) { content = .text(title) }
    init<S: StringProtocol>(_ title: S) { content = .text(String(title)) }
    init(value: Double, total: Double = 1) { content = .value(value, total) }

    var body: some View {
        switch content {
        case .spinner:
            if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
                AnyView(ProgressView())
            } else {
                #if canImport(UIKit) && os(iOS)
                AnyView(AuraActivityIndicator())
                #else
                AnyView(EmptyView())
                #endif
            }
        case .text(let title):
            if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
                AnyView(ProgressView(title))
            } else {
                #if canImport(UIKit) && os(iOS)
                AnyView(HStack(spacing: 8) { AuraActivityIndicator(); Text(title) })
                #else
                AnyView(Text(title))
                #endif
            }
        case .value(let value, let total):
            AnyView(AuraValueProgressView(value: value, total: total))
        }
    }
}

private struct AuraValueProgressView: View {
    let value: Double
    let total: Double

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            AnyView(ProgressView(value: min(max(value, 0), total), total: max(total, 0.0001)))
        } else {
            GeometryReader { proxy in
                let fraction = total > 0 ? min(max(value / total, 0), 1) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.2))
                    Capsule().fill(Color.accentColor)
                        .frame(width: proxy.size.width * CGFloat(fraction))
                }
            }
            .frame(height: 4)
        }
    }
}

#if canImport(UIKit) && os(iOS)
private struct AuraActivityIndicator: UIViewRepresentable {
    func makeUIView(context: Context) -> UIActivityIndicatorView {
        let view = UIActivityIndicatorView(style: .gray)
        view.startAnimating()
        return view
    }

    func updateUIView(_ uiView: UIActivityIndicatorView, context: Context) {}
}
#endif

/// `Color(uiColor:)` starts on iOS 15 and `Color(nsColor:)` on macOS 12; pull the
/// components out of the platform colour on older systems so cover tints keep their RGB.
func auraColor(_ platformColor: UIColor) -> Color {
    #if os(iOS) || os(tvOS)
    if #available(iOS 15.0, tvOS 15.0, *) { return Color(uiColor: platformColor) }
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
    platformColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    return Color(red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(alpha))
    #elseif os(macOS)
    if #available(macOS 12.0, *) { return Color(nsColor: platformColor) }
    let converted = platformColor.usingColorSpace(.deviceRGB) ?? platformColor
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
    converted.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    return Color(red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(alpha))
    #else
    return .primary
    #endif
}

/// `FileHandle.read(upToCount:)` starts at iOS 13.4; older phones use the legacy read.
func auraRead(_ handle: FileHandle, upToCount count: Int) throws -> Data? {
    if #available(iOS 13.4, macOS 10.15.4, tvOS 13.4, *) {
        return try handle.read(upToCount: count)
    }
    return handle.readData(ofLength: count)
}

#if canImport(UIKit)
/// `UIColor(Color)` needs iOS 14. iOS 13 callers get the app's default pink; newer systems
/// keep the exact SwiftUI colour.
func auraUIColor(_ color: Color) -> UIColor {
    if #available(iOS 14.0, tvOS 14.0, *) { return UIColor(color) }
    return .systemPink
}
#endif

// MARK: - Materials

enum AuraMaterial {
    case ultraThin, thin, regular, thick, chrome

    @available(iOS 15.0, macOS 12.0, tvOS 15.0, *)
    var native: Material {
        switch self {
        case .ultraThin: return .ultraThinMaterial
        case .thin: return .thinMaterial
        case .regular: return .regularMaterial
        case .thick: return .thickMaterial
        case .chrome: return .thickMaterial
        }
    }

    var fallback: Color {
        switch self {
        case .ultraThin: return Color.secondary.opacity(0.08)
        case .thin: return Color.secondary.opacity(0.10)
        case .regular: return Color.secondary.opacity(0.14)
        case .thick: return Color.secondary.opacity(0.20)
        case .chrome: return Color.secondary.opacity(0.24)
        }
    }
}

extension View {
    /// Material shorthand stays source-compatible without naming the iOS 15 `Material` type.
    /// The generic shim already checks `presentationBackground` availability.
    func auraPresentationBackground(_ material: AuraMaterial) -> some View {
        auraMaterialPresentationBackground(material)
    }

    /// Sheets can take a material as their background on newer systems. The caller uses
    /// `AuraMaterial` because `Material` itself is an iOS 15 type.
    @ViewBuilder
    func auraMaterialPresentationBackground(_ material: AuraMaterial) -> some View {
        if #available(iOS 16.4, macOS 13.3, tvOS 16.4, *) {
            presentationBackground(material.native)
        } else {
            self
        }
    }

    @ViewBuilder
    func auraMaterialBackground(_ material: AuraMaterial) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch material {
            case .ultraThin: background(.ultraThinMaterial)
            case .thin: background(.thinMaterial)
            case .regular: background(.regularMaterial)
            case .thick: background(.thickMaterial)
            case .chrome: background(.thickMaterial)
            }
        } else {
            background(material.fallback)
        }
    }

    @ViewBuilder
    func auraMaterialBackground<S: Shape>(_ material: AuraMaterial, in shape: S, alignment: Alignment = .center) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch material {
            case .ultraThin: background(shape.fill(.ultraThinMaterial), alignment: alignment)
            case .thin: background(shape.fill(.thinMaterial), alignment: alignment)
            case .regular: background(shape.fill(.regularMaterial), alignment: alignment)
            case .thick: background(shape.fill(.thickMaterial), alignment: alignment)
            case .chrome: background(shape.fill(.thickMaterial), alignment: alignment)
            }
        } else {
            background(shape.fill(material.fallback), alignment: alignment)
        }
    }
}

extension Shape {
    @ViewBuilder
    func auraFill(_ material: AuraMaterial) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch material {
            case .ultraThin: fill(.ultraThinMaterial)
            case .thin: fill(.thinMaterial)
            case .regular: fill(.regularMaterial)
            case .thick: fill(.thickMaterial)
            case .chrome: fill(.thickMaterial)
            }
        } else {
            fill(material.fallback)
        }
    }
}

#if os(iOS)
@available(iOS 14.0, *)
extension ToolbarItemPlacement {
    /// `topBarLeading` and `topBarTrailing` are iOS 17 names for the two navigation-bar
    /// placements that earlier systems call `navigationBarLeading` and `navigationBarTrailing`.
    static var auraTopBarLeading: ToolbarItemPlacement {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) { return .topBarLeading }
        return .navigationBarLeading
    }

    static var auraTopBarTrailing: ToolbarItemPlacement {
        if #available(iOS 17.0, macOS 14.0, tvOS 17.0, *) { return .topBarTrailing }
        return .navigationBarTrailing
    }
}
#endif

// MARK: - Labels

struct AuraLabelConfiguration {
    let title: AnyView
    let icon: AnyView
}

protocol AuraLabelStyle {
    associatedtype Body: View
    func makeBody(_ configuration: AuraLabelConfiguration) -> Body
}

struct AuraIconOnlyLabelStyle: AuraLabelStyle {
    func makeBody(_ configuration: AuraLabelConfiguration) -> some View { configuration.icon }
}

private struct AnyAuraLabelStyle: AuraLabelStyle {
    private let make: (AuraLabelConfiguration) -> AnyView

    init<S: AuraLabelStyle>(_ style: S) { make = { AnyView(style.makeBody($0)) } }

    func makeBody(_ configuration: AuraLabelConfiguration) -> AnyView { make(configuration) }
}

private struct AuraLabelStyleKey: EnvironmentKey {
    static let defaultValue: AnyAuraLabelStyle? = nil
}

extension EnvironmentValues {
    var auraLabelStyle: AnyAuraLabelStyle? {
        get { self[AuraLabelStyleKey.self] }
        set { self[AuraLabelStyleKey.self] = newValue }
    }
}

extension View {
    func auraLabelStyle<S: AuraLabelStyle>(_ style: S) -> some View {
        environment(\.auraLabelStyle, AnyAuraLabelStyle(style))
    }
}

/// `Label` needs iOS 14. The fallback is the same icon-and-title pair, and a style
/// environment lets the two custom label styles in the app work on every system.
struct AuraLabel<Title: View, Icon: View>: View {
    @Environment(\.auraLabelStyle) private var style

    let title: Title
    let icon: Icon

    init(title: Title, icon: Icon) {
        self.title = title
        self.icon = icon
    }

    init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {
        self.init(title: title(), icon: icon())
    }

    var body: some View {
        if let style = style {
            AnyView(style.makeBody(AuraLabelConfiguration(
                title: AnyView(title), icon: AnyView(icon))))
        } else {
            AnyView(HStack(spacing: 6) { icon; title })
        }
    }
}

extension AuraLabel where Title == Text, Icon == Image {
    init(_ titleKey: LocalizedStringKey, systemImage: String) {
        self.init(title: Text(titleKey), icon: Image(systemName: systemImage))
    }

    init<S: StringProtocol>(_ title: S, systemImage: String) {
        self.init(title: Text(verbatim: String(title)), icon: Image(systemName: systemImage))
    }

    init(_ title: Text, systemImage: String) {
        self.init(title: title, icon: Image(systemName: systemImage))
    }

    init(_ titleKey: LocalizedStringKey, image: String) {
        self.init(title: Text(titleKey), icon: Image(image))
    }

    init<S: StringProtocol>(_ title: S, image: String) {
        self.init(title: Text(verbatim: String(title)), icon: Image(image))
    }

    init(_ title: Text, image: String) {
        self.init(title: title, icon: Image(image))
    }
}

// MARK: - Button roles and styles

enum AuraButtonRole: Equatable {
    case cancel, destructive

    @available(iOS 15.0, macOS 12.0, tvOS 15.0, *)
    var native: Button.Role {
        switch self {
        case .cancel: return .cancel
        case .destructive: return .destructive
        }
    }
}

extension Button where Label == Text {
    init(_ titleKey: LocalizedStringKey, role: AuraButtonRole?, action: @escaping () -> Void) {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            self.init(titleKey, role: role?.native, action: action)
        } else {
            self.init(titleKey, action: action)
        }
    }

    init<S: StringProtocol>(_ title: S, role: AuraButtonRole?, action: @escaping () -> Void) {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            self.init(title, role: role?.native, action: action)
        } else {
            self.init(title, action: action)
        }
    }

}

/// The system-image convenience needs its own `Label` type: SwiftUI's version builds a
/// native `Label`, which does not exist on iOS 13. Use the shim's label instead and keep
/// the same button role on newer systems.
extension Button where Label == AuraLabel<Text, Image> {
    init(_ titleKey: LocalizedStringKey, systemImage: String, role: AuraButtonRole?, action: @escaping () -> Void) {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            self.init(role: role?.native, action: action) { AuraLabel(titleKey, systemImage: systemImage) }
        } else {
            self.init(action: action) { AuraLabel(titleKey, systemImage: systemImage) }
        }
    }
}

extension Button {
    init(role: AuraButtonRole?, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            self.init(role: role?.native, action: action, label: label)
        } else {
            self.init(action: action, label: label)
        }
    }
}

// MARK: - Accessibility fallbacks

enum AuraAccessibilityChildBehavior {
    case ignore, combine, contain
}

extension View {
    @ViewBuilder
    func auraAccessibilityElement(_ behavior: AuraAccessibilityChildBehavior? = nil) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *), let behavior {
            switch behavior {
            case .ignore: accessibilityElement(children: .ignore)
            case .combine: accessibilityElement(children: .combine)
            case .contain: accessibilityElement(children: .contain)
            }
        } else {
            accessibilityElement()
        }
    }
}

/// Only the two traits Aura sets need to cross the iOS 15 API boundary.
struct AuraAccessibilityTraits: OptionSet {
    let rawValue: UInt

    static let isButton = AuraAccessibilityTraits(rawValue: 1 << 0)
    static let isSelected = AuraAccessibilityTraits(rawValue: 1 << 1)
}

extension View {
    func auraAccessibilityAddTraits(_ traits: AuraAccessibilityTraits) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(accessibilityAddTraits(Self.nativeTraits(traits)))
        }
        return AnyView(self)
    }

    private static func nativeTraits(_ traits: AuraAccessibilityTraits) -> AccessibilityTraits {
        var native: AccessibilityTraits = []
        if traits.contains(.isButton) { native.insert(.isButton) }
        if traits.contains(.isSelected) { native.insert(.isSelected) }
        return native
    }

    func auraAccessibilityValue<S: StringProtocol>(_ value: S) -> some View {
        auraAccessibilityValue(Text(verbatim: String(value)))
    }

    func auraAccessibilityValue(_ valueKey: LocalizedStringKey) -> some View {
        auraAccessibilityValue(Text(valueKey))
    }

    func auraAccessibilityValue(_ value: Text) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(accessibilityValue(value))
        }
        return AnyView(accessibility(value: value))
    }

    func auraAccessibilityHint<S: StringProtocol>(_ hint: S) -> some View {
        auraAccessibilityHint(Text(verbatim: String(hint)))
    }

    func auraAccessibilityHint(_ hintKey: LocalizedStringKey) -> some View {
        auraAccessibilityHint(Text(hintKey))
    }

    func auraAccessibilityHint(_ hint: Text) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            return AnyView(accessibilityHint(hint))
        }
        return AnyView(accessibility(hint: hint))
    }
}

extension View {
    /// `redacted(reason:)` needs iOS 14. Skeletons simply render their plain shape on iOS 13.
    @ViewBuilder
    func auraRedactedPlaceholder() -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            redacted(reason: .placeholder)
        } else {
            self
        }
    }
}

// MARK: - Dismissal, text entry and controls

/// `dismiss` needs iOS 15. The fallback uses `presentationMode`, which covers the sheets
/// and pushed views that call it on iOS 13.
struct AuraDismissAction {
    private let action: () -> Void

    init(_ action: @escaping () -> Void) { self.action = action }

    func callAsFunction() { action() }
}

private struct AuraDismissActionKey: EnvironmentKey {
    static let defaultValue = AuraDismissAction {}
}

extension EnvironmentValues {
    var auraDismiss: AuraDismissAction {
        get {
            if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
                return AuraDismissAction { self.dismiss() }
            }
            return AuraDismissAction { self.presentationMode.wrappedValue.dismiss() }
        }
    }
}

extension View {
    /// `autocorrectionDisabled` needs iOS 15; the older spelling is still available.
    @ViewBuilder
    func auraAutocorrectionDisabled(_ disabled: Bool = true) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            autocorrectionDisabled(disabled)
        } else {
            #if os(iOS)
            disableAutocorrection(disabled)
            #else
            self
            #endif
        }
    }

    /// `onSubmit` needs iOS 15. On older systems the explicit Save/Create buttons remain
    /// the way to commit the field.
    @ViewBuilder
    func auraOnSubmit(_ action: @escaping () -> Void) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            onSubmit(action)
        } else {
            self
        }
    }
}

enum AuraImageScale {
    case small, medium, large

    @available(iOS 14.0, macOS 11.0, tvOS 14.0, *)
    var native: Image.Scale {
        switch self {
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        }
    }
}

extension View {
    @ViewBuilder
    func auraImageScale(_ scale: AuraImageScale) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            imageScale(scale.native)
        } else {
            self
        }
    }
}

/// `ControlGroup` needs iOS 15. The fallback keeps the buttons in the same horizontal
/// arrangement without the native segmented control chrome.
struct AuraControlGroup<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(ControlGroup { content })
        } else {
            AnyView(HStack(spacing: 2) { content })
        }
    }
}

enum AuraListStyle {
    case plain, grouped, inset, insetGrouped

    @available(iOS 14.0, macOS 11.0, tvOS 14.0, *)
    var native: InsetGroupedListStyle? {
        switch self {
        case .insetGrouped: return InsetGroupedListStyle()
        default: return nil
        }
    }
}

extension View {
    @ViewBuilder
    func auraListStyle(_ style: AuraListStyle) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *), let native = style.native {
            listStyle(native)
        } else {
            listStyle(PlainListStyle())
        }
    }
}

enum AuraPickerStyle {
    case automatic, segmented, wheel, menu

    @ViewBuilder
    func apply(to view: some View) -> some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            switch self {
            case .automatic: view.pickerStyle(.automatic)
            case .segmented: view.pickerStyle(.segmented)
            case .wheel: view.pickerStyle(.wheel)
            case .menu: view.pickerStyle(.menu)
            }
        } else {
            view.pickerStyle(.automatic)
        }
    }
}

extension View {
    func auraPickerStyle(_ style: AuraPickerStyle) -> some View {
        style.apply(to: self)
    }
}

// MARK: - Lists

/// `AuraSection(_:content:)` starts on iOS 15. The long-form `Section` initializer is available
/// on iOS 13, so the shim keeps every call site on that one spelling.
struct AuraSection<Header: View, Footer: View, Content: View>: View {
    let header: Header
    let footer: Footer
    let content: Content

    init(@ViewBuilder content: () -> Content,
         @ViewBuilder header: () -> Header,
         @ViewBuilder footer: () -> Footer) {
        self.content = content()
        self.header = header()
        self.footer = footer()
    }

    var body: some View {
        SwiftUI.Section(content: { content }, header: { header }, footer: { footer })
    }
}

extension AuraSection where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content, header: { EmptyView() }, footer: { EmptyView() })
    }
}

extension AuraSection where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }
}

extension AuraSection where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content, header: { EmptyView() }, footer: footer)
    }
}

extension AuraSection where Header == Text, Footer == EmptyView {
    init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Text(titleKey) }, footer: { EmptyView() })
    }

    init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Text(verbatim: String(title)) }, footer: { EmptyView() })
    }
}

// MARK: - Grids

/// Aura-prefixed stand-ins keep grid source compatible with iOS 13 without shadowing
/// SwiftUI's own `GridItem`/lazy containers (which exist in newer SDKs, but are unavailable
/// on iOS 13). Newer systems use the native grid; iOS 13 stacks the same content vertically.
struct AuraGridItem {
    enum Size {
        case flexible(minimum: CGFloat?, maximum: CGFloat?)
        case fixed(CGFloat)
        case adaptive(minimum: CGFloat, maximum: CGFloat?)

        static func flexible(minimum: CGFloat? = nil, maximum: CGFloat? = nil) -> Size {
            .flexible(minimum: minimum, maximum: maximum)
        }

        static func fixed(_ length: CGFloat) -> Size { .fixed(length) }

        static func adaptive(minimum: CGFloat, maximum: CGFloat? = nil) -> Size {
            .adaptive(minimum: minimum, maximum: maximum)
        }
    }

    let size: Size
    let spacing: CGFloat?
    let alignment: Alignment?

    init(_ size: Size, spacing: CGFloat? = nil, alignment: Alignment? = nil) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }

    @available(iOS 14.0, macOS 11.0, tvOS 14.0, *)
    var native: SwiftUI.GridItem {
        switch size {
        case .flexible(let minimum, let maximum):
            return SwiftUI.GridItem(
                SwiftUI.GridItem.Size.flexible(minimum: minimum ?? 10, maximum: maximum ?? .infinity),
                spacing: spacing, alignment: alignment)
        case .fixed(let length):
            return SwiftUI.GridItem(SwiftUI.GridItem.Size.fixed(length),
                                    spacing: spacing, alignment: alignment)
        case .adaptive(let minimum, let maximum):
            return SwiftUI.GridItem(
                SwiftUI.GridItem.Size.adaptive(minimum: minimum, maximum: maximum ?? .infinity),
                spacing: spacing, alignment: alignment)
        }
    }
}

struct AuraLazyVGrid<Content: View>: View {
    let columns: [AuraGridItem]
    let alignment: Alignment
    let spacing: CGFloat?
    let content: Content

    init(columns: [AuraGridItem],
         alignment: Alignment = .center,
         spacing: CGFloat? = nil,
         @ViewBuilder content: () -> Content) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            AnyView(SwiftUI.LazyVGrid(columns: columns.map { $0.native },
                                      alignment: alignment,
                                      spacing: spacing,
                                      content: { content }))
        } else {
            AnyView(VStack(alignment: alignment.horizontal, spacing: spacing ?? 0) { content })
        }
    }
}

/// `LazyVStack` and `LazyHStack` need iOS 14. The shims use the native lazy containers
/// there and eager stacks on iOS 13, where the content is already small enough to build.
struct AuraLazyVStack<Content: View>: View {
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let content: Content

    init(alignment: HorizontalAlignment = .center,
         spacing: CGFloat? = nil,
         @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            AnyView(SwiftUI.LazyVStack(alignment: alignment, spacing: spacing) { content })
        } else {
            AnyView(VStack(alignment: alignment, spacing: spacing) { content })
        }
    }
}

struct AuraLazyHStack<Content: View>: View {
    let alignment: VerticalAlignment
    let spacing: CGFloat?
    let content: Content

    init(alignment: VerticalAlignment = .center,
         spacing: CGFloat? = nil,
         @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 14.0, macOS 11.0, tvOS 14.0, *) {
            AnyView(SwiftUI.LazyHStack(alignment: alignment, spacing: spacing) { content })
        } else {
            AnyView(HStack(alignment: alignment, spacing: spacing) { content })
        }
    }
}

// MARK: - Async work and time

extension View {
    /// `task(id:)` starts on iOS 15. Recreating an identity-keyed runner gives the same
    /// cancel-on-change behaviour on iOS 13.
    @ViewBuilder
    func auraTask<ID: Hashable>(
        id: ID,
        priority: TaskPriority = .medium,
        _ action: @escaping @Sendable () async -> Void
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            task(id: id, priority: priority, action)
        } else {
            modifier(AuraTaskRunner(id: id, priority: priority, action: action))
        }
    }
}

private struct AuraTaskRunner<ID: Hashable>: ViewModifier {
    let id: ID
    let priority: TaskPriority
    let action: @Sendable () async -> Void
    @State private var task: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard task == nil else { return }
                task = Task(priority: priority) { await action() }
            }
            .onDisappear {
                task?.cancel()
                task = nil
            }
            .id(id)
    }
}

/// `TimelineView` starts on iOS 15. Older systems render one frame at the current date;
/// the animation-heavy surfaces already have their own static fallbacks.
enum AuraTimelineSchedule {
    case plain
    case animated(TimeInterval?, Bool)
    case periodic(Date, TimeInterval)

    static var animation: AuraTimelineSchedule { .plain }

    static func animated(minimumInterval: TimeInterval? = nil,
                         paused: Bool = false) -> AuraTimelineSchedule {
        .animated(minimumInterval, paused)
    }

    static func periodic(from: Date, by: TimeInterval) -> AuraTimelineSchedule { .periodic(from, by) }
}

struct AuraTimelineContext {
    let date: Date
}

extension View {
    @ViewBuilder
    func auraTimeline<Content: View>(
        _ schedule: AuraTimelineSchedule,
        @ViewBuilder content: @escaping (AuraTimelineContext) -> Content
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            switch schedule {
            case .plain:
                AnyView(TimelineView(.animation) { content(AuraTimelineContext(date: $0.date)) })
            case .animated(let interval, let paused):
                AnyView(TimelineView(.animation(minimumInterval: interval, paused: paused)) {
                    content(AuraTimelineContext(date: $0.date))
                })
            case .periodic(let from, let by):
                AnyView(TimelineView(.periodic(from: from, by: by)) {
                    content(AuraTimelineContext(date: $0.date))
                })
            }
        } else {
            AnyView(content(AuraTimelineContext(date: Date())))
        }
    }
}

// MARK: - Dialogs, refresh and search

extension View {
    @ViewBuilder
    func auraAlert<A: View>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(titleKey, isPresented: isPresented, actions: actions))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(titleKey), dismissButton: .default(Text("OK")))
            })
        }
    }

    @ViewBuilder
    func auraAlert<A: View, M: View>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(titleKey, isPresented: isPresented, actions: actions, message: message))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(titleKey), dismissButton: .default(Text("OK")))
            })
        }
    }

    @ViewBuilder
    func auraAlert<T, A: View>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        presenting item: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(titleKey, isPresented: isPresented, presenting: item, actions: actions))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(titleKey), dismissButton: .default(Text("OK")))
            })
        }
    }

    @ViewBuilder
    func auraAlert<T, A: View, M: View>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        presenting item: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(titleKey, isPresented: isPresented, presenting: item,
                          actions: actions, message: message))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(titleKey), dismissButton: .default(Text("OK")))
            })
        }
    }

    @ViewBuilder
    func auraAlert<S: StringProtocol, A: View>(
        _ title: S,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(Text(verbatim: String(title)), isPresented: isPresented, actions: actions))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(verbatim: String(title)), dismissButton: .default(Text("OK")))
            })
        }
    }

    @ViewBuilder
    func auraAlert<S: StringProtocol, A: View, M: View>(
        _ title: S,
        isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(Text(verbatim: String(title)), isPresented: isPresented,
                          actions: actions, message: message))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(verbatim: String(title)), dismissButton: .default(Text("OK")))
            })
        }
    }

    @ViewBuilder
    func auraAlert<S: StringProtocol, T, A: View>(
        _ title: S,
        isPresented: Binding<Bool>,
        presenting item: T?,
        @ViewBuilder actions: (T) -> A
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(Text(verbatim: String(title)), isPresented: isPresented,
                          presenting: item, actions: actions))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(verbatim: String(title)), dismissButton: .default(Text("OK")))
            })
        }
    }

    @ViewBuilder
    func auraAlert<S: StringProtocol, T, A: View, M: View>(
        _ title: S,
        isPresented: Binding<Bool>,
        presenting item: T?,
        @ViewBuilder actions: (T) -> A,
        @ViewBuilder message: (T) -> M
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            AnyView(alert(Text(verbatim: String(title)), isPresented: isPresented,
                          presenting: item, actions: actions, message: message))
        } else {
            AnyView(alert(isPresented: isPresented) {
                Alert(title: Text(verbatim: String(title)), dismissButton: .default(Text("OK")))
            })
        }
    }
}

enum AuraSearchPlacement {
    case automatic
    case navigationBarDrawer

    @available(iOS 15.0, macOS 12.0, tvOS 15.0, *)
    var native: SearchFieldPlacement {
        switch self {
        case .automatic: return .automatic
        case .navigationBarDrawer: return .navigationBarDrawer(displayMode: .automatic)
        }
    }
}

enum AuraDialogTitleVisibility: Equatable {
    case automatic, visible, hidden
}

extension View {
    @ViewBuilder
    func auraConfirmationDialog<A: View>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        titleVisibility: AuraDialogTitleVisibility = .automatic,
        @ViewBuilder actions: () -> A
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            let visibility: SwiftUI.Visibility = titleVisibility == .automatic
                ? .automatic : (titleVisibility == .visible ? .visible : .hidden)
            AnyView(confirmationDialog(titleKey, isPresented: isPresented,
                                       titleVisibility: visibility, actions: actions))
        } else {
            AnyView(actionSheet(isPresented: isPresented) {
                ActionSheet(title: Text(titleKey), message: nil, buttons: [.cancel()])
            })
        }
    }

    @ViewBuilder
    func auraConfirmationDialog<A: View, M: View>(
        _ titleKey: LocalizedStringKey,
        isPresented: Binding<Bool>,
        titleVisibility: AuraDialogTitleVisibility = .automatic,
        @ViewBuilder actions: () -> A,
        @ViewBuilder message: () -> M
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            let visibility: SwiftUI.Visibility = titleVisibility == .automatic
                ? .automatic : (titleVisibility == .visible ? .visible : .hidden)
            AnyView(confirmationDialog(titleKey, isPresented: isPresented,
                                       titleVisibility: visibility,
                                       actions: actions, message: message))
        } else {
            AnyView(actionSheet(isPresented: isPresented) {
                ActionSheet(title: Text(titleKey), message: nil, buttons: [.cancel()])
            })
        }
    }

    @ViewBuilder
    func auraRefreshable(action: @escaping @Sendable () async -> Void) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            refreshable(action: action)
        } else {
            self
        }
    }

    /// `SearchFieldPlacement` is iOS 15; this stand-in keeps the one placement Aura asks
    /// for source-compatible with iOS 13.
    @ViewBuilder
    func auraSearchable(
        text: Binding<String>,
        placement: AuraSearchPlacement,
        prompt: LocalizedStringKey? = nil
    ) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            if let prompt {
                searchable(text: text, placement: placement.native, prompt: prompt)
            } else {
                searchable(text: text, placement: placement.native)
            }
        } else {
            if let prompt {
                searchFallback(text: text, prompt: Text(prompt))
            } else {
                searchFallback(text: text, prompt: EmptyView())
            }
        }
    }

    @ViewBuilder
    func auraSearchable(text: Binding<String>) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            searchable(text: text)
        } else {
            searchFallback(text: text, prompt: EmptyView())
        }
    }

    @ViewBuilder
    func auraSearchable(text: Binding<String>, prompt: LocalizedStringKey) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            searchable(text: text, prompt: prompt)
        } else {
            searchFallback(text: text, prompt: Text(prompt))
        }
    }

    @ViewBuilder
    func auraSearchable(text: Binding<String>, prompt: Text) -> some View {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
            searchable(text: text, prompt: prompt)
        } else {
            searchFallback(text: text, prompt: prompt)
        }
    }

    @ViewBuilder
    private func searchFallback<P: View>(text: Binding<String>, prompt: P) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                TextField("", text: text)
            }
            .padding(8)
            .background(Capsule().fill(Color.secondary.opacity(0.12)))
            if !(prompt is EmptyView) {
                prompt.font(.caption).auraForegroundStyle(.secondary)
            }
            self
        }
    }
}
