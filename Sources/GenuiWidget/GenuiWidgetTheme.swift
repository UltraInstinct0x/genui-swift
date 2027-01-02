import SwiftUI

// MARK: - Image and action injection

/// Where a widget's `image` and `avatar` nodes (and image backgrounds) get their pixels: the host resolves an id or
/// path from its App Group container, assets or cache. Return nil to draw the widget-safe placeholder.
public typealias GenuiWidgetImageProvider = (String) -> Image?

// MARK: - Fonts

/// The type sizes a widget draws its words in. A host passes its own face through `GenuiWidgetFonts`; the sizes stay
/// the system's text styles so type follows how large the person reads.
public enum GenuiWidgetTextStyle: Sendable, CaseIterable {
    case largeTitle, title, title2, title3, headline, body, callout, subheadline, footnote, caption, caption2

    public var pointSize: CGFloat {
        switch self {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline: 17
        case .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        }
    }

    public var textStyle: Font.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .body: .body
        case .callout: .callout
        case .subheadline: .subheadline
        case .footnote: .footnote
        case .caption: .caption
        case .caption2: .caption2
        }
    }
}

/// The face a widget is set in: the system's unless the host hands its own.
public struct GenuiWidgetFonts: @unchecked Sendable {
    private let resolve: (GenuiWidgetTextStyle) -> Font

    public init(_ resolve: @escaping (GenuiWidgetTextStyle) -> Font) {
        self.resolve = resolve
    }

    public func font(_ style: GenuiWidgetTextStyle) -> Font { resolve(style) }

    /// The system's own face, at the system's text styles.
    public static let system = GenuiWidgetFonts { style in
        .system(style.textStyle)
    }

    /// A named face (the host's, when it has one), at the same sizes and scaling as the system's.
    public static func named(_ name: String) -> GenuiWidgetFonts {
        GenuiWidgetFonts { style in
            .custom(name, size: style.pointSize, relativeTo: style.textStyle)
        }
    }
}

// MARK: - Theme

/// What a widget is painted with, in the host's own colours: nothing in the views names a colour the host cannot set.
public struct GenuiWidgetTheme: @unchecked Sendable {
    public var accent: Color
    public var success: Color
    public var warning: Color
    public var danger: Color
    /// The ground a card sits on.
    public var surface: Color
    /// The quieter wash behind a placeholder, stat, callout or track.
    public var wash: Color
    /// A hairline around cards, callouts, images and the line between a divider's halves.
    public var border: Color
    /// The corner radius of a widget's rounded surfaces: cards, callouts, buttons, images.
    public var cornerRadius: CGFloat
    public var fonts: GenuiWidgetFonts

    public init(
        accent: Color = Color(red: 79 / 255, green: 142 / 255, blue: 179 / 255),
        success: Color = Color(red: 72 / 255, green: 163 / 255, blue: 132 / 255),
        warning: Color = .orange,
        danger: Color = .red,
        surface: Color = Color.primary.opacity(0.06),
        wash: Color = Color.primary.opacity(0.045),
        border: Color = Color.primary.opacity(0.14),
        cornerRadius: CGFloat = 10,
        fonts: GenuiWidgetFonts = .system
    ) {
        self.accent = accent
        self.success = success
        self.warning = warning
        self.danger = danger
        self.surface = surface
        self.wash = wash
        self.border = border
        self.cornerRadius = cornerRadius
        self.fonts = fonts
    }

    public static let `default` = GenuiWidgetTheme()
}

struct GenuiWidgetThemeKey: EnvironmentKey {
    static let defaultValue = GenuiWidgetTheme.default
}

extension EnvironmentValues {
    public var genuiWidgetTheme: GenuiWidgetTheme {
        get { self[GenuiWidgetThemeKey.self] }
        set { self[GenuiWidgetThemeKey.self] = newValue }
    }
}

extension View {
    /// Paints every widget below in the host's palette and face.
    public func genuiWidgetTheme(_ theme: GenuiWidgetTheme) -> some View {
        environment(\.genuiWidgetTheme, theme)
    }
}

// MARK: - Colour resolution

extension GenuiWidgetPaint {
    /// The paint as a SwiftUI colour in the given theme.
    public func color(in theme: GenuiWidgetTheme) -> Color {
        switch self {
        case .literal(let color):
            return Color(red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
        case .token(let token):
            return token.color(in: theme)
        }
    }
}

extension GenuiWidgetColorToken {
    public func color(in theme: GenuiWidgetTheme) -> Color {
        switch self {
        case .primary: return .primary
        case .secondary: return .secondary
        case .accent: return theme.accent
        case .success: return theme.success
        case .warning: return theme.warning
        case .danger: return theme.danger
        case .info: return theme.accent
        case .surface: return theme.surface
        case .wash: return theme.wash
        case .border: return theme.border
        case .clear: return .clear
        }
    }
}

extension GenuiWidgetTone {
    func color(in theme: GenuiWidgetTheme) -> Color {
        switch self {
        case .info, .accent: return theme.accent
        case .success: return theme.success
        case .warning: return theme.warning
        case .danger: return theme.danger
        case .muted: return .secondary
        case .neutral: return .primary
        }
    }
}

extension GenuiWidgetGradient {
    /// Where the gradient starts and ends in the unit square, from its CSS-style angle.
    var startPoint: UnitPoint {
        let vector = direction
        return UnitPoint(x: CGFloat(0.5 - vector.dx * 0.5), y: CGFloat(0.5 - vector.dy * 0.5))
    }

    var endPoint: UnitPoint {
        let vector = direction
        return UnitPoint(x: CGFloat(0.5 + vector.dx * 0.5), y: CGFloat(0.5 + vector.dy * 0.5))
    }
}
