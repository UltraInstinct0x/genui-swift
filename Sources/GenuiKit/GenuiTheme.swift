import SwiftUI

/// The type sizes a block sets its words in. A host passes its own face through `GenuiFonts`; the sizes stay the
/// system's text styles so type follows how large the person reads.
public enum GenuiTextStyle: Sendable, CaseIterable {
    case largeTitle, title, title2, title3, body, callout, subheadline, footnote, caption, caption2

    /// The point size the face is drawn at, relative to the style.
    public var pointSize: CGFloat {
        switch self {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        }
    }

    /// The system text style whose scaling this one follows.
    public var textStyle: Font.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title
        case .title2: .title2
        case .title3: .title3
        case .body: .body
        case .callout: .callout
        case .subheadline: .subheadline
        case .footnote: .footnote
        case .caption: .caption
        case .caption2: .caption2
        }
    }
}

/// The face a block is set in: the system's unless the host hands its own.
public struct GenuiFonts: @unchecked Sendable {
    private let resolve: (GenuiTextStyle) -> Font

    public init(_ resolve: @escaping (GenuiTextStyle) -> Font) {
        self.resolve = resolve
    }

    public func font(_ style: GenuiTextStyle) -> Font { resolve(style) }

    /// The system's own face, at the system's text styles.
    public static let system = GenuiFonts { style in
        .system(style.textStyle)
    }

    /// A named face (the host's, when it has one), at the same sizes and scaling as the system's.
    public static func named(_ name: String) -> GenuiFonts {
        GenuiFonts { style in
            .custom(name, size: style.pointSize, relativeTo: style.textStyle)
        }
    }
}

/// What a block is painted with, in the host's own colours: nothing in the views names a colour the host cannot set.
public struct GenuiTheme: @unchecked Sendable {
    public var accent: Color
    public var success: Color
    public var warning: Color
    public var danger: Color
    /// The ground a card sits on.
    public var surface: Color
    /// The quieter wash behind a stat, a code block, a note or a detail box.
    public var wash: Color
    /// A hairline around cards, callouts and heroes, and the line between a divider's halves.
    public var border: Color
    /// The corner radius of a block's rounded surfaces: cards, callouts, heroes, code blocks.
    public var cornerRadius: CGFloat
    public var fonts: GenuiFonts

    public init(
        accent: Color = Color(red: 79 / 255, green: 142 / 255, blue: 179 / 255),
        success: Color = Color(red: 72 / 255, green: 163 / 255, blue: 132 / 255),
        warning: Color = .orange,
        danger: Color = .red,
        surface: Color = Color.primary.opacity(0.06),
        wash: Color = Color.primary.opacity(0.045),
        border: Color = Color.primary.opacity(0.14),
        cornerRadius: CGFloat = 12,
        fonts: GenuiFonts = .system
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

    public static let `default` = GenuiTheme()
}

/// A local interaction (a link's destination) the block hands to the host instead of sending a message.
public typealias GenuiLinkHandler = @MainActor @Sendable (GenuiLinkTarget) -> Void

struct GenuiThemeKey: EnvironmentKey {
    static let defaultValue = GenuiTheme.default
}

struct GenuiActionKey: EnvironmentKey {
    static let defaultValue: GenuiActionHandler? = nil
}

struct GenuiOpenLinkKey: EnvironmentKey {
    static let defaultValue: GenuiLinkHandler? = nil
}

struct GenuiInteractionStoreKey: EnvironmentKey {
    static let defaultValue: GenuiInteractionStore? = nil
}

struct GenuiControllerKey: EnvironmentKey {
    static let defaultValue: GenuiInteractionController? = nil
}

extension EnvironmentValues {
    var genuiTheme: GenuiTheme {
        get { self[GenuiThemeKey.self] }
        set { self[GenuiThemeKey.self] = newValue }
    }

    var genuiAction: GenuiActionHandler? {
        get { self[GenuiActionKey.self] }
        set { self[GenuiActionKey.self] = newValue }
    }

    var genuiOpenLink: GenuiLinkHandler? {
        get { self[GenuiOpenLinkKey.self] }
        set { self[GenuiOpenLinkKey.self] = newValue }
    }

    var genuiInteractionStore: GenuiInteractionStore? {
        get { self[GenuiInteractionStoreKey.self] }
        set { self[GenuiInteractionStoreKey.self] = newValue }
    }

    var genuiController: GenuiInteractionController? {
        get { self[GenuiControllerKey.self] }
        set { self[GenuiControllerKey.self] = newValue }
    }
}

extension View {
    /// Paints every block below in the host's palette and face.
    public func genuiTheme(_ theme: GenuiTheme) -> some View {
        environment(\.genuiTheme, theme)
    }

    /// Where a block's controls send an action the block cannot handle itself: the host turns it into the person's
    /// message and says whether it was sent or failed.
    public func genuiAction(_ handler: @escaping GenuiActionHandler) -> some View {
        environment(\.genuiAction, handler)
    }

    /// Where a block hands a local link destination (`http(s)/mailto` or a workspace file): the host opens its
    /// own browser or file view. Without it external links open through the system and file links stay inert.
    public func genuiOpenLink(_ handler: @escaping GenuiLinkHandler) -> some View {
        environment(\.genuiOpenLink, handler)
    }

    /// Where every block below keeps its interaction state (fields, answers, submit lock). Pass one store for the
    /// lifetime of a session screen so a recycled view does not lose what the person typed.
    public func genuiInteractionStore(_ store: GenuiInteractionStore) -> some View {
        environment(\.genuiInteractionStore, store)
    }

    /// Alias of `genuiInteractionStore(_:)`.
    public func genuiState(_ store: GenuiInteractionStore) -> some View {
        environment(\.genuiInteractionStore, store)
    }
}

/// Bold, code, links and such in one run of text, as the app's Markdown draws them.
func genuiInline(_ text: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
}

/// A colour a block may paint with: the one parser the decoder validates with (`GenuiColor`), so a hex literal
/// (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`) or a short `rgb()` / `rgba()` / `hsl()` / `hsla()` that passes there is
/// also drawn. Anything else is no colour, so nothing a model writes reaches a view as a style.
func genuiColor(_ raw: String?) -> Color? {
    guard let raw, let color = GenuiColor.parse(raw) else { return nil }
    return Color(red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
}
