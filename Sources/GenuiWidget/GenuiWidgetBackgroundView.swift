import SwiftUI

/// A widget's background as a standalone view: solid colour, linear gradient or a host-resolved image with an
/// optional overlay. The host can paint it behind a widget with WidgetKit's container background:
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
        content(theme)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func content(_ theme: GenuiWidgetTheme) -> some View {
        switch background {
        case .solid(let paint)?:
            paint.color(in: theme)
        case .gradient(let gradient)?:
            LinearGradient(
                stops: gradient.stops.map { stop in
                    Gradient.Stop(color: stop.paint.color(in: theme), location: CGFloat(stop.location))
                },
                startPoint: gradient.startPoint,
                endPoint: gradient.endPoint
            )
        case .image(let id, let overlay, let overlayOpacity, let fit)?:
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
        case nil:
            Color.clear
        }
    }

    private func overlayColor(_ paint: GenuiWidgetPaint, opacity: Double, theme: GenuiWidgetTheme) -> Color {
        paint.color(in: theme).opacity(opacity)
    }
}
