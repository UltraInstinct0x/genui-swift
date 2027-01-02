import Foundation

// The WidgetKit-safe value layer: JSON values, colours, backgrounds, actions and the widget spec itself. Nothing here
// imports SwiftUI, so the model can be read, stored in an App Group snapshot and tested without a UI.

// MARK: - JSON value

/// One JSON value as a widget snapshot carries it.
public enum GenuiWidgetValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([GenuiWidgetValue])
    case object([String: GenuiWidgetValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([GenuiWidgetValue].self) { self = .array(value) }
        else if let value = try? container.decode([String: GenuiWidgetValue].self) { self = .object(value) }
        else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a JSON value") }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    public var stringValue: String? { if case .string(let value) = self { return value } else { return nil } }
    public var numberValue: Double? { if case .number(let value) = self { return value } else { return nil } }
    public var boolValue: Bool? { if case .bool(let value) = self { return value } else { return nil } }
    public var arrayValue: [GenuiWidgetValue]? { if case .array(let value) = self { return value } else { return nil } }
    public var objectValue: [String: GenuiWidgetValue]? { if case .object(let value) = self { return value } else { return nil } }
}

// MARK: - Limits

/// The limits a widget's block is read with: far below a full `dsh-ui` block, because WidgetKit's memory and body
/// time are tiny.
public enum GenuiWidgetLimits {
    public static let nodes = 40
    public static let depth = 4
    public static let string = 200
    public static let title = 200
    public static let label = 120
    public static let listItems = 8
    public static let keyValuePairs = 8
    public static let sparkPoints = 30
    public static let gridColumns = 6
    public static let rawBytes = 64 * 1024
    public static let imageSource = 512
    public static let actionName = 64
    public static let actionID = 64
    public static let payloadKeys = 16
    public static let backgroundStops = 8
}

// MARK: - Colour

/// A literal colour a widget paints with: `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb()`, `rgba()`, `hsl()` or
/// `hsla()`.
public struct GenuiWidgetColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = min(1, max(0, red))
        self.green = min(1, max(0, green))
        self.blue = min(1, max(0, blue))
        self.alpha = min(1, max(0, alpha))
    }

    public static func parse(_ raw: String) -> GenuiWidgetColor? {
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, text.count <= 64 else { return nil }
        if text.hasPrefix("#") { return hex(String(text.dropFirst())) }
        let lower = text.lowercased()
        guard text.hasSuffix(")") else { return nil }
        if lower.hasPrefix("rgba(") { return components(String(text.dropFirst(5).dropLast()), hsl: false) }
        if lower.hasPrefix("rgb(") { return components(String(text.dropFirst(4).dropLast()), hsl: false) }
        if lower.hasPrefix("hsla(") { return components(String(text.dropFirst(5).dropLast()), hsl: true) }
        if lower.hasPrefix("hsl(") { return components(String(text.dropFirst(4).dropLast()), hsl: true) }
        return nil
    }

    private static func hex(_ digits: String) -> GenuiWidgetColor? {
        guard digits.allSatisfy(\.isHexDigit) else { return nil }
        let expanded: String
        switch digits.count {
        case 3, 4: expanded = digits.map { "\($0)\($0)" }.joined()
        case 6, 8: expanded = digits
        default: return nil
        }
        guard let value = UInt64(expanded, radix: 16) else { return nil }
        let hasAlpha = expanded.count == 8
        let r = Double((value >> (hasAlpha ? 24 : 16)) & 0xff) / 255
        let g = Double((value >> (hasAlpha ? 16 : 8)) & 0xff) / 255
        let b = Double((value >> (hasAlpha ? 8 : 0)) & 0xff) / 255
        let a = hasAlpha ? Double(value & 0xff) / 255 : 1
        return GenuiWidgetColor(red: r, green: g, blue: b, alpha: a)
    }

    private static func components(_ inner: String, hsl: Bool) -> GenuiWidgetColor? {
        let parts = inner.split(whereSeparator: { ",/ \t\n\r".contains($0) }).map(String.init)
        guard parts.count == 3 || parts.count == 4 else { return nil }
        let alpha: Double
        if parts.count == 4 {
            guard let value = alphaValue(parts[3]) else { return nil }
            alpha = value
        } else {
            alpha = 1
        }
        if hsl {
            guard let h = hue(parts[0]), let s = percent(parts[1]), let l = percent(parts[2]) else { return nil }
            return hslToRGB(h, s, l, alpha)
        }
        guard let r = channel(parts[0]), let g = channel(parts[1]), let b = channel(parts[2]) else { return nil }
        return GenuiWidgetColor(red: r / 255, green: g / 255, blue: b / 255, alpha: alpha)
    }

    private static func channel(_ token: String) -> Double? {
        if token.hasSuffix("%") {
            guard let value = Double(token.dropLast()) else { return nil }
            return min(255, max(0, value / 100 * 255))
        }
        guard let value = Double(token) else { return nil }
        return min(255, max(0, value))
    }

    private static func alphaValue(_ token: String) -> Double? {
        if token.hasSuffix("%") {
            guard let value = Double(token.dropLast()) else { return nil }
            return min(1, max(0, value / 100))
        }
        guard let value = Double(token) else { return nil }
        return min(1, max(0, value))
    }

    private static func percent(_ token: String) -> Double? {
        let number = token.hasSuffix("%") ? String(token.dropLast()) : token
        guard let value = Double(number) else { return nil }
        return min(1, max(0, value / 100))
    }

    private static func hue(_ token: String) -> Double? {
        let lowered = token.lowercased()
        let number = lowered.hasSuffix("deg") ? String(lowered.dropLast(3)) : lowered
        guard let value = Double(number) else { return nil }
        return (value.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }

    private static func hslToRGB(_ hue: Double, _ saturation: Double, _ lightness: Double, _ alpha: Double) -> GenuiWidgetColor {
        let h = hue / 60
        let c = (1 - abs(2 * lightness - 1)) * saturation
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Double, Double, Double)
        switch Int(h) % 6 {
        case 0: (r, g, b) = (c, x, 0)
        case 1: (r, g, b) = (x, c, 0)
        case 2: (r, g, b) = (0, c, x)
        case 3: (r, g, b) = (0, x, c)
        case 4: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        let m = lightness - c / 2
        return GenuiWidgetColor(red: r + m, green: g + m, blue: b + m, alpha: alpha)
    }
}

/// A named colour from the host's `GenuiWidgetTheme`.
public enum GenuiWidgetColorToken: String, Equatable, Sendable, CaseIterable {
    case primary, secondary, accent, success, warning, danger, info, surface, wash, border, clear

    public init?(token text: String) {
        switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "primary", "text", "label": self = .primary
        case "secondary", "muted", "subtle": self = .secondary
        case "accent", "brand": self = .accent
        case "success", "ok", "green": self = .success
        case "warning", "warn", "orange": self = .warning
        case "danger", "error", "failed", "red": self = .danger
        case "info", "blue": self = .info
        case "surface": self = .surface
        case "wash", "fill": self = .wash
        case "border", "separator", "divider": self = .border
        case "clear", "transparent", "none": self = .clear
        default: return nil
        }
    }
}

/// A colour a widget paints with: a validated literal or a token the theme resolves.
public enum GenuiWidgetPaint: Equatable, Sendable {
    case literal(GenuiWidgetColor)
    case token(GenuiWidgetColorToken)
}

// MARK: - Background

/// How an image fits its box.
public enum GenuiWidgetFit: String, Equatable, Sendable {
    case fill, fit
}

/// A linear gradient: CSS-style degrees (`0` points to the top, `90` to the right, `180` to the bottom, `270` to the
/// left) and at least two stops with locations from 0 to 1.
public struct GenuiWidgetGradient: Equatable, Sendable {
    public struct Stop: Equatable, Sendable {
        public var paint: GenuiWidgetPaint
        public var location: Double

        public init(paint: GenuiWidgetPaint, location: Double) {
            self.paint = paint
            self.location = min(1, max(0, location))
        }
    }

    public var stops: [Stop]
    public var angle: Double

    public init(stops: [Stop], angle: Double = 180) {
        self.stops = stops
        self.angle = angle
    }

    /// The unit vector the gradient grows along, in screen coordinates (y grows downward).
    public var direction: (dx: Double, dy: Double) {
        let radians = angle * .pi / 180
        return (sin(radians), -cos(radians))
    }
}

/// A radial spotlight gradient: `centerX`/`centerY` are normalised to the widget's bounds (slightly outside is
/// allowed, e.g. `-0.08` or `1.02`), `radius` is a multiple of the longest side (default 1.05), and stops run 0 to 1
/// along the radius.
public struct GenuiWidgetRadialGradient: Equatable, Sendable {
    public var centerX: Double
    public var centerY: Double
    public var radius: Double
    public var stops: [GenuiWidgetGradient.Stop]

    public init(
        centerX: Double = 0.5,
        centerY: Double = 0.5,
        radius: Double = 1.05,
        stops: [GenuiWidgetGradient.Stop]
    ) {
        self.centerX = centerX
        self.centerY = centerY
        self.radius = radius
        self.stops = stops
    }
}

/// A widget's background: a solid colour, a linear gradient, a radial glow, layered backgrounds (first is the
/// bottom layer, last the top), or a host-resolved image with an optional overlay.
public indirect enum GenuiWidgetBackground: Equatable, Sendable {
    case solid(GenuiWidgetPaint)
    case gradient(GenuiWidgetGradient)
    case radial(GenuiWidgetRadialGradient)
    /// Backgrounds painted in order: index 0 is the bottom layer, the last one is painted on top.
    case layers([GenuiWidgetBackground])
    case image(id: String, overlay: GenuiWidgetPaint?, overlayOpacity: Double?, contentMode: GenuiWidgetFit)
}

// MARK: - Actions

/// What a widget control hands to the host when the person presses it. The host turns it into an App Intent, an
/// App Group queue entry or whatever channel it uses; the package only calls `GenuiWidgetActionHandler`.
public struct GenuiWidgetAction: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case button
        case toggle
    }

    /// The node's `id`, when it named one.
    public var id: String?
    /// The validated action name (`action` or `name`, `[A-Za-z0-9_.-]{1,64}`).
    public var name: String
    /// The node's `payload`; for a toggle the new state is also set under `value`.
    public var payload: [String: GenuiWidgetValue]
    public var kind: Kind
    /// A toggle's new state (nil for a button).
    public var value: Bool?

    public init(
        id: String? = nil,
        name: String,
        payload: [String: GenuiWidgetValue] = [:],
        kind: Kind = .button,
        value: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.payload = payload
        self.kind = kind
        self.value = value
    }
}

/// Where a widget's button and toggle nodes send a press.
public typealias GenuiWidgetActionHandler = (GenuiWidgetAction) -> Void

/// Action-name validation, the same rule as GenuiKit's `GenuiAction`: trimmed, 1–64 characters of `[A-Za-z0-9_.-]`.
public enum GenuiWidgetActionName {
    public static func valid(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...64).contains(name.count) else { return nil }
        let allowed = name.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || v == 95 || v == 46 || v == 45
        }
        return allowed ? name : nil
    }
}

// MARK: - Spec

/// The widget sizes a spec can draw for.
public enum GenuiWidgetFamily: String, CaseIterable, Equatable, Hashable, Sendable {
    case small, medium, large
}

/// One family's overrides: its own items, gap and background. Anything left nil inherits the spec's default view.
public struct GenuiWidgetFamilyView: Equatable, Sendable {
    public var items: [GenuiWidgetNode]?
    public var gap: Double?
    public var background: GenuiWidgetBackground?

    public init(items: [GenuiWidgetNode]? = nil, gap: Double? = nil, background: GenuiWidgetBackground? = nil) {
        self.items = items
        self.gap = gap
        self.background = background
    }
}

/// A widget's resolved view: the bounded, stateless slice of Genui JSON a Home Screen widget can draw.
public struct GenuiWidgetSpec: Equatable, Sendable {
    public var title: String?
    public var gap: Double?
    public var background: GenuiWidgetBackground?
    /// When true the background belongs to the widget's container: the host applies it for WidgetKit
    /// (`.containerBackground(for: .widget) { GenuiWidgetBackgroundView(...) }`) and `GenuiWidgetView` leaves it
    /// transparent. When false (the default) `GenuiWidgetView` paints the background itself.
    public var containerBackground: Bool
    public var items: [GenuiWidgetNode]
    public var views: [GenuiWidgetFamily: GenuiWidgetFamilyView]

    public init(
        title: String? = nil,
        gap: Double? = nil,
        background: GenuiWidgetBackground? = nil,
        containerBackground: Bool = false,
        items: [GenuiWidgetNode] = [],
        views: [GenuiWidgetFamily: GenuiWidgetFamilyView] = [:]
    ) {
        self.title = title
        self.gap = gap
        self.background = background
        self.containerBackground = containerBackground
        self.items = items
        self.views = views
    }

    /// The items a family draws: its own list when it has one, else the default view.
    public func items(for family: GenuiWidgetFamily) -> [GenuiWidgetNode] {
        views[family]?.items ?? items
    }

    public func gap(for family: GenuiWidgetFamily) -> Double? {
        views[family]?.gap ?? gap
    }

    public func background(for family: GenuiWidgetFamily) -> GenuiWidgetBackground? {
        views[family]?.background ?? background
    }

    /// Reads a JSON snapshot, or an empty spec when it is too large or is not valid JSON.
    public static func parse(json: Data) -> GenuiWidgetSpec {
        guard json.count <= GenuiWidgetLimits.rawBytes else { return GenuiWidgetSpec() }
        guard let value = try? JSONDecoder().decode(GenuiWidgetValue.self, from: json) else { return GenuiWidgetSpec() }
        var reader = GenuiWidgetReader()
        return reader.spec(value)
    }

    public static func parse(_ json: String) -> GenuiWidgetSpec {
        parse(json: Data(json.utf8))
    }
}
