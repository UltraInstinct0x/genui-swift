import SwiftUI

/// A widget's background as a standalone view: solid colour, linear gradient, radial spotlight, layered backgrounds
/// (painted bottom to top) or a host-resolved image with an optional overlay. The host can paint it behind a widget
/// with WidgetKit's container background:
///
/// ```swift
/// SessionWidgetEntryView(entry: entry)
///     .containerBackground(for: .widget) {
///         GenuiWidgetBackgroundView(background: spec.background(for: family), images: { id in ... })
///     }
/// ```
///
/// or anywhere else a normal SwiftUI background is wanted. A missing image falls back to the theme's wash.
public struct GenuiWidgetBackgroundView: View {
    private let background: GenuiWidgetBackground?
    private let themeOverride: GenuiWidgetTheme?
    private let images: GenuiWidgetImageProvider
    @Environment(\.genuiWidgetTheme) private var environmentTheme

    public init(
        background: GenuiWidgetBackground?,
        theme: GenuiWidgetTheme? = nil,
        images: @escaping GenuiWidgetImageProvider = { _ in nil }
    ) {
        self.background = background
        self.themeOverride = theme
        self.images = images
    }

    public var body: some View {
        let theme = themeOverride ?? environmentTheme
        let layers = Self.flattened(background)
        ZStack {
            if layers.isEmpty {
                Color.clear
            } else {
                ForEach(Array(layers.enumerated()), id: \.offset) { _, layer in
                    layerView(layer, theme: theme)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .accessibilityHidden(true)
    }

    /// Layers can nest (`layers` inside `layers`); paint them bottom to top in one flat pass.
    private static func flattened(_ background: GenuiWidgetBackground?) -> [GenuiWidgetBackground] {
        guard let background else { return [] }
        if case .layers(let layers) = background {
            return layers.flatMap { flattened($0) }
        }
        return [background]
    }

    @ViewBuilder
    private func layerView(_ layer: GenuiWidgetBackground, theme: GenuiWidgetTheme) -> some View {
        switch layer {
        case .solid(let paint):
            paint.color(in: theme)
        case .gradient(let gradient):
            LinearGradient(
                stops: gradient.stops.map { stop in
                    Gradient.Stop(color: stop.paint.color(in: theme), location: CGFloat(stop.location))
                },
                startPoint: gradient.startPoint,
                endPoint: gradient.endPoint
            )
        case .radial(let radial):
            GeometryReader { geometry in
                RadialGradient(
                    stops: radial.stops.map { stop in
                        Gradient.Stop(color: stop.paint.color(in: theme), location: CGFloat(stop.location))
                    },
                    center: UnitPoint(x: CGFloat(radial.centerX), y: CGFloat(radial.centerY)),
                    startRadius: 0,
                    endRadius: max(geometry.size.width, geometry.size.height) * CGFloat(radial.radius)
                )
            }
        case .image(let id, let overlay, let overlayOpacity, let fit):
            ZStack {
                if let image = images(id) {
                    image
                        .resizable()
                        .aspectRatio(contentMode: fit == .fill ? .fill : .fit)
                } else {
                    theme.wash
                }
                if let overlay {
                    overlayColor(overlay, opacity: overlayOpacity ?? 0.4, theme: theme)
                }
            }
        case .layers:
            // `flattened` handles layers; this branch only keeps the switch exhaustive.
            Color.clear
        }
    }

    private func overlayColor(_ paint: GenuiWidgetPaint, opacity: Double, theme: GenuiWidgetTheme) -> Color {
        paint.color(in: theme).opacity(opacity)
    }
}
