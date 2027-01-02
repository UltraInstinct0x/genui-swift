import SwiftUI

/// A static sparkline for a stat's or spark node's values: no state, no gestures, just a path drawn with Canvas.
struct GenuiWidgetSparkline: View {
    let values: [Double]
    let line: Color
    var lineWidth: CGFloat = 2.6
    var filled = true

    /// The line's points in the view's box. A flat series is drawn across the middle and never yields NaN.
    static func points(values: [Double], size: CGSize, pad: CGFloat = 3) -> [CGPoint] {
        guard values.count >= 2 else { return [] }
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        let span = high - low
        let usableWidth = max(0, size.width - pad * 2)
        let usableHeight = max(0, size.height - pad * 2)
        let step = usableWidth / CGFloat(values.count - 1)
        return values.enumerated().map { index, value in
            let x = pad + CGFloat(index) * step
            let y: CGFloat
            if span == 0 {
                y = size.height / 2
            } else {
                y = size.height - pad - CGFloat((value - low) / span) * usableHeight
            }
            return CGPoint(x: x, y: y)
        }
    }

    var body: some View {
        Canvas { context, size in
            guard values.count >= 2 else { return }
            let pad = max(3, lineWidth * 1.3)
            let points = Self.points(values: values, size: size, pad: pad)
            guard let first = points.first, let last = points.last else { return }
            let base = max(pad, size.height - min(pad, size.height / 4))
            if filled {
                var area = Path()
                area.move(to: CGPoint(x: first.x, y: base))
                for point in points { area.addLine(to: point) }
                area.addLine(to: CGPoint(x: last.x, y: base))
                area.closeSubpath()
                context.fill(area, with: .linearGradient(
                    Gradient(colors: [line.opacity(0.32), line.opacity(0.03)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                ))
            }
            var path = Path()
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
            context.stroke(path, with: .color(line), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            context.stroke(
                path,
                with: .color(Color.white.opacity(0.24)),
                style: StrokeStyle(lineWidth: max(0.7, lineWidth * 0.34), lineCap: .round, lineJoin: .round)
            )
            let radius = max(2.2, lineWidth)
            context.fill(
                Path(ellipseIn: CGRect(x: last.x - radius, y: last.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(line)
            )
        }
        .accessibilityHidden(true)
    }
}
