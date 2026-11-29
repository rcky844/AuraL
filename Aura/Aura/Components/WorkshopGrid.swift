import SwiftUI

/// A cutting mat under Home: a fine grid, every fifth line a little firmer — enough to give
/// the grey a surface, not enough to compete with the covers on it. Its cells fall on the
/// page's 16-point margin, so the lines run along the content's edges.
struct WorkshopGrid: View {
    var cell: CGFloat = 16
    var major = 5

    @Environment(\.colorScheme) private var scheme

    /// `displayScale` starts on iOS 15; the screen's scale is the same value on iOS 13.
    private var scale: CGFloat {
        #if os(iOS)
        return UIScreen.main.scale
        #else
        return 2
        #endif
    }

    var body: some View {
        Group {
            if #available(iOS 15.0, macOS 12.0, tvOS 15.0, *) {
                Canvas { context, size in
                    draw(into: context, size: size)
                }
            } else {
                GeometryReader { proxy in
                    ZStack {
                        Path { path in
                            draw(into: &path, size: proxy.size, firm: false)
                        }
                        .stroke(ink.opacity(0.022), lineWidth: hair)
                        Path { path in
                            draw(into: &path, size: proxy.size, firm: true)
                        }
                        .stroke(ink.opacity(0.045), lineWidth: hair)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .auraAccessibilityHidden(true)
    }

    private var hair: CGFloat { 1 / scale }

    private var ink: Color { scheme == .dark ? .white : .black }

    @available(iOS 15.0, macOS 12.0, tvOS 15.0, *)
    private func draw(into context: GraphicsContext, size: CGSize) {
        var fine = Path()
        var firm = Path()
        addLines(to: &fine, and: &firm, size: size)
        context.stroke(fine, with: .color(ink.opacity(0.022)), lineWidth: hair)
        context.stroke(firm, with: .color(ink.opacity(0.045)), lineWidth: hair)
    }

    private func draw(into path: inout Path, size: CGSize, firm: Bool) {
        for (index, x) in stride(from: CGFloat(0), through: size.width, by: cell).enumerated() {
            guard (index % major == 0) == firm else { continue }
            path.move(to: CGPoint(x: x + hair / 2, y: 0))
            path.addLine(to: CGPoint(x: x + hair / 2, y: size.height))
        }
        for (index, y) in stride(from: CGFloat(0), through: size.height, by: cell).enumerated() {
            guard (index % major == 0) == firm else { continue }
            path.move(to: CGPoint(x: 0, y: y + hair / 2))
            path.addLine(to: CGPoint(x: size.width, y: y + hair / 2))
        }
    }

    private func addLines(to fine: inout Path, and firm: inout Path, size: CGSize) {
        for (index, x) in stride(from: CGFloat(0), through: size.width, by: cell).enumerated() {
            let line = Path { path in
                path.move(to: CGPoint(x: x + hair / 2, y: 0))
                path.addLine(to: CGPoint(x: x + hair / 2, y: size.height))
            }
            if index % major == 0 { firm.addPath(line) } else { fine.addPath(line) }
        }
        for (index, y) in stride(from: CGFloat(0), through: size.height, by: cell).enumerated() {
            let line = Path { path in
                path.move(to: CGPoint(x: 0, y: y + hair / 2))
                path.addLine(to: CGPoint(x: size.width, y: y + hair / 2))
            }
            if index % major == 0 { firm.addPath(line) } else { fine.addPath(line) }
        }
    }
}
