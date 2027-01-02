import Foundation

// The WidgetKit-safe subset of Genui: the small, stateless slice a Home Screen widget can draw.
//
// The plugin resolves a widget's manifest view into ordinary Genui JSON (bindings already resolved to values). Here
// that JSON is read into a bounded model, keeping the types a widget draws: text, row, col, grid, card, stat, badge,
// callout, keyvalue, list, divider, spacer, and the v2 additions image/avatar, ring, bar, spark, button and toggle.
// Tables, charts, interactions and unknown types are silently dropped, as WidgetKit cannot host them. The limits are
// the widget's own, smaller than a full block's.

// MARK: - Tone

/// A semantic colour a node asks for; the theme resolves it.
public enum GenuiWidgetTone: Equatable, Sendable {
    case info, success, warning, danger, accent, muted, neutral
}

// MARK: - Body

/// A node's drawable content.
public enum GenuiWidgetBody: Equatable, Sendable {
    public enum TextSize: Equatable, Sendable { case display, h1, h2, h3, body, muted, caption }
    public enum Align: Equatable, Sendable { case left, center, right }
    public enum Justify: Equatable, Sendable { case start, center, end, between }

    public enum ListItem: Equatable, Sendable {
        case text(String)
        case entry(title: String, desc: String?)
    }

    public struct Pair: Equatable, Sendable {
        public let key: String
        public let value: String

        public init(key: String, value: String) {
            self.key = key
            self.value = value
        }
    }

    case text(content: String, size: TextSize, align: Align?, tone: GenuiWidgetTone?, mono: Bool)
    case row(items: [GenuiWidgetNode], justify: Justify?)
    case col(items: [GenuiWidgetNode], gap: Double?)
    case grid(cols: Int, items: [GenuiWidgetNode])
    case card(title: String?, eyebrow: String?, tone: GenuiWidgetTone?, items: [GenuiWidgetNode])
    case stat(label: String, value: String, delta: String?, spark: [Double]?, hero: Bool)
    case badge(label: String, tone: GenuiWidgetTone?, icon: String?)
    case callout(title: String?, content: String, tone: GenuiWidgetTone)
    case keyValue(pairs: [Pair])
    case list(items: [ListItem])
    case divider(label: String?)
    case spacer
    /// An image resolved by the host's image provider (`source` is the node's id/path); a placeholder when missing.
    case image(source: String, alt: String?, circle: Bool, width: Double?, height: Double?, fit: GenuiWidgetFit, cornerRadius: Double?)
    /// A rounded-square glyph tile holding an SF Symbol name or an emoji (or a bare glyph when `tile` is false).
    case glyph(name: String, tone: GenuiWidgetTone?, size: Double?, cornerRadius: Double?, tile: Bool, label: String?)
    /// A progress ring: `value` of `total`, an optional label under it and an optional centre text.
    case ring(value: Double, total: Double, label: String?, tone: GenuiWidgetTone?, size: Double?, thickness: Double?, text: String?)
    /// A progress bar: `value` of `total`, an optional label and trailing percent.
    case bar(value: Double, total: Double, label: String?, tone: GenuiWidgetTone?, height: Double?, showValue: Bool)
    /// A sparkline drawn from at least two values.
    case spark(values: [Double], label: String?, tone: GenuiWidgetTone?, height: Double?)
    /// A button that sends `GenuiWidgetAction(kind: .button, ...)` to the host's action handler.
    case button(label: String, icon: String?, id: String?, name: String?, payload: [String: GenuiWidgetValue], tone: GenuiWidgetTone?, style: GenuiWidgetButtonStyle, disabled: Bool)
    /// A switch that sends `GenuiWidgetAction(kind: .toggle, ...)` with the new state when pressed.
    case toggle(label: String, on: Bool, id: String?, name: String?, payload: [String: GenuiWidgetValue], tone: GenuiWidgetTone?, disabled: Bool)
}

/// How a button paints itself.
public enum GenuiWidgetButtonStyle: String, Equatable, Sendable {
    case filled, outline, plain
}

/// A node's body, with a public initializer so hosts and tests can build specs in code.
public struct GenuiWidgetNode: Equatable, Sendable {
    public var body: GenuiWidgetBody

    public init(body: GenuiWidgetBody) {
        self.body = body
    }
}

// MARK: - Reader

/// Reads resolved Genui JSON into the widget subset with the widget's limits. Unsupported or malformed nodes drop
/// silently; the rest is drawn.
public struct GenuiWidgetReader {
    private var remaining = GenuiWidgetLimits.nodes
    private var dropped = 0

    public init() {}

    /// How many unsupported or malformed nodes were dropped while reading.
    public var droppedCount: Int { dropped }

    public mutating func spec(_ value: GenuiWidgetValue) -> GenuiWidgetSpec {
        var root: [String: GenuiWidgetValue]
        switch value {
        case .array(let items):
            guard !items.isEmpty else { return GenuiWidgetSpec() }
            root = ["items": value]
        case .object(let object):
            if object["type"]?.stringValue != nil {
                root = ["items": .array([value])]
            } else {
                root = object
            }
        default:
            return GenuiWidgetSpec()
        }
        let fields = Fields(root)
        var spec = GenuiWidgetSpec()
        spec.title = fields.string("title", limit: GenuiWidgetLimits.title)
        spec.gap = fields.number("gap", 0...96)
        spec.background = Self.background(root["background"])
        spec.containerBackground = fields.bool("containerBackground") ?? fields.bool("container_background") ?? false

        // The default view: `view` (v2) then `items`/`content`/`body` (v1).
        var defaultItems: [GenuiWidgetNode]?
        var defaultGap: Double?
        var defaultBackground: GenuiWidgetBackground?
        if let rawView = root["view"], let parsed = viewSpec(rawView, depth: 0) {
            defaultItems = parsed.items
            defaultGap = parsed.gap
            defaultBackground = parsed.background
        }
        if defaultItems == nil, let rawItems = fields.array("items") ?? fields.array("content") ?? fields.array("body") {
            defaultItems = nodes(rawItems, depth: 0)
        }
        spec.items = defaultItems ?? []
        if let defaultGap { spec.gap = defaultGap }
        if let defaultBackground { spec.background = defaultBackground }

        if case .object(let rawViews)? = root["views"] {
            for (key, raw) in rawViews {
                let name = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard let family = GenuiWidgetFamily(rawValue: name) else { continue }
                guard let parsed = viewSpec(raw, depth: 0) else { continue }
                spec.views[family] = parsed
            }
        }
        return spec
    }

    private mutating func viewSpec(_ value: GenuiWidgetValue, depth: Int) -> GenuiWidgetFamilyView? {
        switch value {
        case .array(let items):
            return GenuiWidgetFamilyView(items: nodes(items, depth: depth))
        case .object(let object):
            if object["type"]?.stringValue != nil {
                guard let parsed = node(value, depth: depth) else { return GenuiWidgetFamilyView(items: []) }
                return GenuiWidgetFamilyView(items: [parsed])
            }
            let fields = Fields(object)
            var view = GenuiWidgetFamilyView()
            if let raw = fields.array("items") ?? fields.array("content") ?? fields.array("body") {
                view.items = nodes(raw, depth: depth)
            }
            view.gap = fields.number("gap", 0...96)
            view.background = Self.background(object["background"])
            if view.items == nil && view.gap == nil && view.background == nil { return nil }
            return view
        default:
            return nil
        }
    }

    private mutating func nodes(_ values: [GenuiWidgetValue], depth: Int) -> [GenuiWidgetNode] {
        var out: [GenuiWidgetNode] = []
        for value in values {
            guard remaining > 0 else { break }
            if let node = node(value, depth: depth) { out.append(node) }
        }
        return out
    }

    private mutating func node(_ value: GenuiWidgetValue, depth: Int) -> GenuiWidgetNode? {
        guard let object = value.objectValue,
              let rawType = object["type"]?.stringValue else { return nil }
        guard depth <= GenuiWidgetLimits.depth, remaining > 0 else { return nil }
        remaining -= 1
        let fields = Fields(object)
        let type = rawType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let body: GenuiWidgetBody?
        switch type {
        case "text": body = Self.text(fields)
        case "row": body = Self.row(fields, depth: depth, reader: &self)
        case "col", "column": body = Self.col(fields, depth: depth, reader: &self)
        case "grid": body = Self.grid(fields, depth: depth, reader: &self)
        case "card", "tile", "panel": body = Self.card(fields, depth: depth, reader: &self)
        case "stat": body = Self.statNode(fields, depth: depth, reader: &self)
        case "badge": body = Self.badge(fields)
        case "callout": body = Self.callout(fields)
        case "keyvalue", "key-value", "key_value": body = Self.keyValue(fields)
        case "list": body = Self.list(fields)
        case "divider", "separator": body = Self.divider(fields)
        case "spacer": body = .spacer
        case "image", "img", "photo": body = Self.image(fields)
        case "avatar": body = Self.avatar(fields)
        case "glyph", "icon", "symbol": body = Self.glyphNode(fields)
        case "ring", "gauge": body = Self.ring(fields)
        case "bar": body = Self.bar(fields)
        case "progress": body = Self.progress(fields)
        case "spark", "sparkline": body = Self.sparkNode(fields)
        case "button", "btn": body = Self.button(fields)
        case "toggle", "switch": body = Self.toggle(fields)
        default: body = nil
        }
        guard let body else {
            dropped += 1
            return nil
        }
        return GenuiWidgetNode(body: body)
    }

    // MARK: Existing widget types

    private static func text(_ f: Fields) -> GenuiWidgetBody? {
        guard let content = f.string("content") ?? f.string("text") else { return nil }
        let size: GenuiWidgetBody.TextSize = switch (f.string("size", limit: 16) ?? "").lowercased() {
        case "display": .display
        case "h1", "title": .h1
        case "h2": .h2
        case "h3": .h3
        case "muted", "subtle": .muted
        case "caption", "small": .caption
        default: .body
        }
        let align: GenuiWidgetBody.Align? = switch (f.string("align", limit: 16) ?? "").lowercased() {
        case "center": .center
        case "right": .right
        case "left": .left
        default: nil
        }
        return .text(
            content: content,
            size: size,
            align: align,
            tone: f.tone("tone"),
            mono: f.bool("mono") ?? false
        )
    }

    private static func row(_ f: Fields, depth: Int, reader: inout GenuiWidgetReader) -> GenuiWidgetBody? {
        guard let raw = f.array("items") else { return nil }
        let justify: GenuiWidgetBody.Justify? = switch (f.string("justify", limit: 16) ?? "").lowercased() {
        case "center": .center
        case "end", "right": .end
        case "between", "space-between", "spacebetween": .between
        case "start", "left": .start
        default: nil
        }
        return .row(items: reader.nodes(raw, depth: depth + 1), justify: justify)
    }

    private static func col(_ f: Fields, depth: Int, reader: inout GenuiWidgetReader) -> GenuiWidgetBody? {
        guard let raw = f.array("items") else { return nil }
        return .col(items: reader.nodes(raw, depth: depth + 1), gap: f.number("gap", 0...96))
    }

    private static func grid(_ f: Fields, depth: Int, reader: inout GenuiWidgetReader) -> GenuiWidgetBody? {
        guard let raw = f.array("items") else { return nil }
        let cols = min(GenuiWidgetLimits.gridColumns, max(1, f.int("cols", 1...Double(GenuiWidgetLimits.gridColumns))
            ?? f.int("columns", 1...Double(GenuiWidgetLimits.gridColumns)) ?? 1))
        return .grid(cols: cols, items: reader.nodes(raw, depth: depth + 1))
    }

    private static func card(_ f: Fields, depth: Int, reader: inout GenuiWidgetReader) -> GenuiWidgetBody? {
        guard let raw = f.array("items") ?? f.array("content") ?? f.array("body") else { return nil }
        return .card(
            title: f.string("title") ?? f.string("label"),
            eyebrow: f.string("eyebrow", limit: 64),
            tone: f.tone("tone"),
            items: reader.nodes(raw, depth: depth + 1)
        )
    }

    private static func statNode(_ f: Fields, depth: Int, reader: inout GenuiWidgetReader) -> GenuiWidgetBody? {
        if let stat = simpleStat(f) { return stat }
        // A stat carrying an items list is a row of metrics: the web reads it as a row of stats.
        guard f.value("label") == nil, f.value("value") == nil, let raw = f.array("items"), !raw.isEmpty else { return nil }
        var stats: [GenuiWidgetNode] = []
        for entry in raw {
            guard let object = entry.objectValue else { continue }
            if object["type"]?.stringValue != nil {
                if let node = reader.node(entry, depth: depth + 1) { stats.append(node) }
                continue
            }
            let fields = Fields(object)
            guard let label = fields.string("label") ?? fields.string("name") else { continue }
            let value = fields.string("value", limit: 128) ?? ""
            stats.append(GenuiWidgetNode(body: .stat(label: label, value: value, delta: fields.string("delta", limit: 64), spark: nil, hero: false)))
        }
        return stats.isEmpty ? nil : .row(items: stats, justify: nil)
    }

    private static func simpleStat(_ f: Fields) -> GenuiWidgetBody? {
        guard let label = f.string("label"), let value = f.string("value", limit: 128) else { return nil }
        return .stat(
            label: label,
            value: value,
            delta: f.string("delta", limit: 64),
            spark: spark(f.value("spark")),
            hero: (f.string("size", limit: 16) ?? "").lowercased() == "hero"
        )
    }

    private static func spark(_ value: GenuiWidgetValue?) -> [Double]? {
        guard case .array(let items)? = value, items.count >= 2 else { return nil }
        var numbers: [Double] = []
        for item in items.prefix(GenuiWidgetLimits.sparkPoints) {
            switch item {
            case .number(let number): numbers.append(number.isFinite ? number : 0)
            case .string(let text): if let number = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), number.isFinite { numbers.append(number) } else { return nil }
            case .bool(let on): numbers.append(on ? 1 : 0)
            case .null: numbers.append(0)
            default: return nil
            }
        }
        return numbers.count >= 2 ? numbers : nil
    }

    private static func badge(_ f: Fields) -> GenuiWidgetBody? {
        guard let label = f.string("label") ?? f.string("text") ?? f.string("value") else { return nil }
        return .badge(label: label, tone: f.tone("tone"), icon: f.string("icon", limit: 64))
    }

    private static func callout(_ f: Fields) -> GenuiWidgetBody? {
        guard let content = f.string("content") ?? f.string("text") ?? f.string("body") ?? f.string("desc") else { return nil }
        return .callout(title: f.string("title"), content: content, tone: f.tone("tone") ?? .info)
    }

    private static func keyValue(_ f: Fields) -> GenuiWidgetBody? {
        guard let raw = f.array("pairs") ?? f.array("items") ?? f.array("rows") ?? f.array("entries") else { return nil }
        let normalized: [GenuiWidgetValue]
        if !raw.isEmpty, raw.allSatisfy({ $0.arrayValue != nil }) {
            normalized = raw.map { entry in
                let cells = entry.arrayValue ?? []
                return .object([
                    "key": cells.first ?? .string(""),
                    "value": cells.count > 1 ? cells[1] : .string(""),
                ])
            }
        } else {
            normalized = raw
        }
        var pairs: [GenuiWidgetBody.Pair] = []
        for entry in normalized {
            guard pairs.count < GenuiWidgetLimits.keyValuePairs else { break }
            guard let object = entry.objectValue else { return nil }
            let fields = Fields(object)
            guard let key = fields.string("key") ?? fields.string("label"), let value = fields.string("value") else { return nil }
            pairs.append(.init(key: key, value: value))
        }
        return .keyValue(pairs: pairs)
    }

    private static func list(_ f: Fields) -> GenuiWidgetBody? {
        guard let raw = f.array("items") else { return nil }
        var items: [GenuiWidgetBody.ListItem] = []
        for entry in raw {
            guard items.count < GenuiWidgetLimits.listItems else { break }
            switch entry {
            case .string(let text):
                items.append(.text(text))
            case .array(let cells):
                if cells.count == 1, case .string(let text) = cells[0] { items.append(.text(text)) }
            case .object(let object):
                if object["type"]?.stringValue != nil { continue }
                let fields = Fields(object)
                let title = fields.string("title") ?? fields.string("label") ?? fields.string("name")
                let desc = fields.string("desc") ?? fields.string("description") ?? fields.string("content") ?? fields.string("text") ?? fields.string("body") ?? fields.string("detail")
                if let title {
                    items.append(.entry(title: title, desc: desc))
                } else if let desc {
                    items.append(.text(desc))
                }
            default:
                continue
            }
        }
        return .list(items: items)
    }

    private static func divider(_ f: Fields) -> GenuiWidgetBody? {
        .divider(label: f.string("label", limit: 64) ?? f.string("title", limit: 64) ?? f.string("text", limit: 64))
    }

    // MARK: v2 widget types

    private static func image(_ f: Fields) -> GenuiWidgetBody? {
        guard let source = f.stringAny(["src", "id", "path", "source", "image", "name"], limit: GenuiWidgetLimits.imageSource),
              !source.isEmpty else { return nil }
        let fitText = (f.string("fit", limit: 16) ?? f.string("contentMode", limit: 16) ?? "").lowercased()
        return .image(
            source: source,
            alt: f.string("alt", limit: 120) ?? f.string("label", limit: 120) ?? f.string("title", limit: 120),
            circle: f.bool("circle") ?? false,
            width: f.number("width", 8...512),
            height: f.number("height", 8...512),
            fit: fitText == "fit" || fitText == "contain" ? .fit : .fill,
            cornerRadius: f.number("cornerRadius", 0...64) ?? f.number("radius", 0...64)
        )
    }

    private static func avatar(_ f: Fields) -> GenuiWidgetBody? {
        // An avatar is a circle-cropped image. Its fallback placeholder shows the person's initial when a name is
        // given (and a person glyph otherwise).
        guard let source = f.stringAny(["src", "image", "id", "path", "source"], limit: GenuiWidgetLimits.imageSource),
              !source.isEmpty else { return nil }
        let label = f.string("alt", limit: 120) ?? f.string("name", limit: 120) ?? f.string("label", limit: 120) ?? f.string("title", limit: 120)
        let side = f.number("size", 16...512) ?? 36
        return .image(
            source: source,
            alt: label,
            circle: true,
            width: side,
            height: side,
            fit: .fill,
            cornerRadius: nil
        )
    }

    private static func glyphNode(_ f: Fields) -> GenuiWidgetBody? {
        guard let name = f.stringAny(["name", "symbol", "icon", "emoji", "glyph", "text", "content"], limit: 64), !name.isEmpty else { return nil }
        return .glyph(
            name: name,
            tone: f.tone("tone"),
            size: f.number("size", 12...96) ?? f.number("tileSize", 12...96),
            cornerRadius: f.number("radius", 8...28) ?? f.number("cornerRadius", 8...28),
            tile: f.bool("tile") ?? true,
            label: f.string("label", limit: 120) ?? f.string("alt", limit: 120)
        )
    }

    private static func ring(_ f: Fields) -> GenuiWidgetBody? {
        guard let (value, total) = progressValues(f) else { return nil }
        return .ring(
            value: value,
            total: total,
            label: f.string("label", limit: GenuiWidgetLimits.label) ?? f.string("caption", limit: GenuiWidgetLimits.label),
            tone: f.tone("tone"),
            size: f.number("size", 32...180) ?? f.number("diameter", 32...180),
            thickness: f.number("thickness", 2...20) ?? f.number("lineWidth", 2...20) ?? f.number("stroke", 2...20),
            text: f.string("text", limit: 32) ?? f.string("valueLabel", limit: 32)
        )
    }

    private static func bar(_ f: Fields) -> GenuiWidgetBody? {
        guard let (value, total) = progressValues(f) else { return nil }
        let label = f.string("label", limit: GenuiWidgetLimits.label) ?? f.string("title", limit: GenuiWidgetLimits.label)
        let showValue = f.bool("showValue") ?? f.bool("showPercent") ?? (label != nil)
        return .bar(
            value: value,
            total: total,
            label: label,
            tone: f.tone("tone"),
            height: f.number("height", 10...18),
            showValue: showValue
        )
    }

    private static func progress(_ f: Fields) -> GenuiWidgetBody? {
        switch (f.string("variant", limit: 16) ?? f.string("shape", limit: 16) ?? "").lowercased() {
        case "ring", "circle", "radial": return ring(f)
        default: return bar(f)
        }
    }

    private static func progressValues(_ f: Fields) -> (value: Double, total: Double)? {
        let maxTotal = 1_000_000_000.0
        if let percent = f.number("percent") {
            let total = 100.0
            return (min(total, max(0, percent)), total)
        }
        if let progress = f.number("progress") {
            if let total = f.number("total", 0.0001...maxTotal) ?? f.number("max", 0.0001...maxTotal) {
                return (min(total, max(0, progress)), total)
            }
            // A bare `progress` is a 0–1 fraction.
            let fraction = min(1, max(0, progress))
            return (fraction * 100, 100)
        }
        guard let value = f.number("value") else { return nil }
        let total = f.number("total", 0.0001...maxTotal) ?? f.number("max", 0.0001...maxTotal) ?? 100
        return (min(total, max(0, value)), total)
    }

    private static func sparkNode(_ f: Fields) -> GenuiWidgetBody? {
        guard let values = spark(f.value("values") ?? f.value("data") ?? f.value("points") ?? f.value("spark")) else { return nil }
        return .spark(
            values: values,
            label: f.string("label", limit: GenuiWidgetLimits.label) ?? f.string("caption", limit: GenuiWidgetLimits.label),
            tone: f.tone("tone"),
            height: f.number("height", 12...120)
        )
    }

    private static func button(_ f: Fields) -> GenuiWidgetBody? {
        guard let label = f.stringAny(["label", "title", "text", "content"], limit: GenuiWidgetLimits.label) else { return nil }
        let style: GenuiWidgetButtonStyle = switch (f.string("style", limit: 16) ?? f.string("variant", limit: 16) ?? "").lowercased() {
        case "outline", "outlined", "bordered", "secondary": .outline
        case "plain", "ghost", "text": .plain
        default: .filled
        }
        return .button(
            label: label,
            icon: f.string("icon", limit: 64),
            id: f.string("id", limit: GenuiWidgetLimits.actionID),
            name: actionName(f),
            payload: payload(f),
            tone: f.tone("tone"),
            style: style,
            disabled: disabled(f)
        )
    }

    private static func toggle(_ f: Fields) -> GenuiWidgetBody? {
        guard let label = f.stringAny(["label", "title", "text", "content"], limit: GenuiWidgetLimits.label) else { return nil }
        let on = f.bool("value") ?? f.bool("on") ?? f.bool("checked") ?? f.bool("isOn") ?? false
        return .toggle(
            label: label,
            on: on,
            id: f.string("id", limit: GenuiWidgetLimits.actionID),
            name: actionName(f),
            payload: payload(f),
            tone: f.tone("tone"),
            disabled: disabled(f)
        )
    }

    private static func actionName(_ f: Fields) -> String? {
        let raw = f.stringAny(["action", "name"], limit: 80) ?? f.string("id", limit: 80)
        guard let raw else { return nil }
        return GenuiWidgetActionName.valid(raw)
    }

    private static func disabled(_ f: Fields) -> Bool {
        if f.bool("disabled") == true { return true }
        if let enabled = f.bool("enabled") { return !enabled }
        return false
    }

    private static func payload(_ f: Fields) -> [String: GenuiWidgetValue] {
        var out: [String: GenuiWidgetValue] = [:]
        if case .object(let raw)? = f.value("payload") ?? f.value("data") {
            for key in raw.keys.sorted().prefix(GenuiWidgetLimits.payloadKeys) {
                guard let value = raw[key], key.count <= 64 else { continue }
                out[key] = sanitizePayloadValue(value, depth: 0)
            }
        }
        return out
    }

    private static func sanitizePayloadValue(_ value: GenuiWidgetValue, depth: Int) -> GenuiWidgetValue {
        switch value {
        case .string(let text):
            return .string(text.count > GenuiWidgetLimits.string ? String(text.prefix(GenuiWidgetLimits.string)) : text)
        case .number(let number):
            return number.isFinite ? .number(number) : .null
        case .bool, .null:
            return value
        case .array(let items):
            guard depth < 3 else { return .array([]) }
            return .array(items.prefix(16).map { sanitizePayloadValue($0, depth: depth + 1) })
        case .object(let object):
            guard depth < 3 else { return .object([:]) }
            var out: [String: GenuiWidgetValue] = [:]
            for key in object.keys.sorted().prefix(16) {
                guard let raw = object[key], key.count <= 64 else { continue }
                out[key] = sanitizePayloadValue(raw, depth: depth + 1)
            }
            return .object(out)
        }
    }

    // MARK: Backgrounds

    private static func background(_ value: GenuiWidgetValue?, depth: Int = 0) -> GenuiWidgetBackground? {
        guard let value, depth <= 3 else { return nil }
        switch value {
        case .string(let raw):
            return paintString(raw).map { .solid($0) }
        case .array(let items):
            let parsed = items.compactMap { background($0, depth: depth + 1) }
            guard let first = parsed.first else { return nil }
            return parsed.count == 1 ? first : .layers(parsed)
        case .object(let object):
            let fields = Fields(object)
            let type = (fields.string("type", limit: 24) ?? fields.string("kind", limit: 24) ?? "").lowercased()
            if type == "layers" || type == "stack" || type == "composite" || (type.isEmpty && object["layers"] != nil) {
                guard let rawLayers = fields.array("layers") ?? fields.array("items") else { return nil }
                let parsed = rawLayers.compactMap { background($0, depth: depth + 1) }
                guard let first = parsed.first else { return nil }
                return parsed.count == 1 ? first : .layers(parsed)
            }
            if type == "radial" || type == "radial-gradient" || type == "glow" {
                return radialBackground(fields)
            }
            if type == "image" || (type.isEmpty && (object["image"] != nil || object["src"] != nil)) {
                return imageBackground(fields)
            }
            if type == "gradient" || type == "linear-gradient" || type == "linear" || object["stops"] != nil || object["gradient"] != nil {
                let source: Fields
                if case .object(let gradient)? = object["gradient"] {
                    source = Fields(gradient)
                } else {
                    source = fields
                }
                return gradientBackground(source)
            }
            if type == "color" || type == "solid" || type.isEmpty {
                if let paint = paintValue(fields.value("color") ?? fields.value("value")) { return .solid(paint) }
                if let paint = paintValue(fields.value("background")) { return .solid(paint) }
            }
            return nil
        default:
            return nil
        }
    }

    private static func radialBackground(_ f: Fields) -> GenuiWidgetBackground? {
        var cx = 0.5
        var cy = 0.5
        if let raw = f.value("center") ?? f.value("at") {
            switch raw {
            case .array(let items):
                if items.count >= 2 {
                    cx = widgetCoordinate(items[0]) ?? cx
                    cy = widgetCoordinate(items[1]) ?? cy
                }
            case .object(let object):
                let center = Fields(object)
                cx = center.coordinate("x") ?? cx
                cy = center.coordinate("y") ?? cy
            case .string(let text):
                let parts = text.split(whereSeparator: { ", /\t\n".contains($0) })
                if parts.count >= 2 {
                    cx = widgetCoordinate(.string(String(parts[0]))) ?? cx
                    cy = widgetCoordinate(.string(String(parts[1]))) ?? cy
                }
            default:
                break
            }
        } else {
            cx = f.coordinate("x") ?? f.coordinate("cx") ?? cx
            cy = f.coordinate("y") ?? f.coordinate("cy") ?? cy
        }
        let radius = f.numberOrPercent("radius", 0.05...4) ?? 1.05
        guard let rawStops = f.array("stops") ?? f.array("colors") else { return nil }
        let parsed = stops(rawStops)
        guard parsed.count >= 2 else { return nil }
        return .radial(GenuiWidgetRadialGradient(
            centerX: min(2, max(-2, cx)),
            centerY: min(2, max(-2, cy)),
            radius: radius,
            stops: parsed
        ))
    }

    private static func imageBackground(_ f: Fields) -> GenuiWidgetBackground? {
        guard let id = f.stringAny(["id", "src", "image", "path", "source"], limit: GenuiWidgetLimits.imageSource), !id.isEmpty else { return nil }
        let overlay = paintValue(f.value("overlay") ?? f.value("tint"))
        let opacity = f.number("overlayOpacity", 0...1) ?? f.number("opacity", 0...1) ?? f.number("dim", 0...1)
        let fitText = (f.string("fit", limit: 16) ?? f.string("contentMode", limit: 16) ?? "").lowercased()
        return .image(
            id: id,
            overlay: overlay,
            overlayOpacity: opacity,
            contentMode: fitText == "fit" || fitText == "contain" ? .fit : .fill
        )
    }

    private static func gradientBackground(_ f: Fields) -> GenuiWidgetBackground? {
        guard let rawStops = f.array("stops") ?? f.array("colors") else { return nil }
        let parsed = stops(rawStops)
        guard parsed.count >= 2 else { return nil }
        return .gradient(GenuiWidgetGradient(stops: parsed, angle: gradientAngle(f) ?? 180))
    }

    private static func stops(_ rawStops: [GenuiWidgetValue]) -> [GenuiWidgetGradient.Stop] {
        let limited = Array(rawStops.prefix(GenuiWidgetLimits.backgroundStops))
        var out: [GenuiWidgetGradient.Stop] = []
        for (index, raw) in limited.enumerated() {
            guard let paint = stopPaint(raw) else { continue }
            let fallback = limited.count > 1 ? Double(index) / Double(limited.count - 1) : 0
            let location = stopLocation(raw) ?? fallback
            out.append(GenuiWidgetGradient.Stop(paint: paint, location: min(1, max(0, location))))
        }
        return out
    }

    private static func stopPaint(_ raw: GenuiWidgetValue) -> GenuiWidgetPaint? {
        switch raw {
        case .string(let text):
            return paintString(text)
        case .object(let object):
            let fields = Fields(object)
            return paintValue(fields.value("color") ?? fields.value("paint") ?? fields.value("value"))
        default:
            return nil
        }
    }

    private static func stopLocation(_ raw: GenuiWidgetValue) -> Double? {
        guard case .object(let object) = raw else { return nil }
        let fields = Fields(object)
        for key in ["location", "at", "position", "stop"] {
            if let value = fields.unitInterval(key) { return value }
        }
        return nil
    }

    private static func gradientAngle(_ f: Fields) -> Double? {
        if case .number(let angle)? = f.value("angle") {
            return angle.isFinite ? angle : nil
        }
        if case .string(let raw)? = f.value("angle") {
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let number = text.hasSuffix("deg") ? String(text.dropLast(3)) : text
            if let angle = Double(number), angle.isFinite { return angle }
        }
        guard let direction = f.string("direction", limit: 24) else { return nil }
        let name = direction.lowercased().replacingOccurrences(of: " ", with: "-")
        switch name {
        case "top", "to-top", "up": return 0
        case "top-right", "to-top-right": return 45
        case "right", "to-right": return 90
        case "bottom-right", "to-bottom-right": return 135
        case "bottom", "down", "to-bottom": return 180
        case "bottom-left", "to-bottom-left": return 225
        case "left", "to-left": return 270
        case "top-left", "to-top-left": return 315
        default: return nil
        }
    }

    private static func paintValue(_ value: GenuiWidgetValue?) -> GenuiWidgetPaint? {
        guard case .string(let raw)? = value else { return nil }
        return paintString(raw)
    }

    private static func paintString(_ raw: String) -> GenuiWidgetPaint? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 64 else { return nil }
        if let token = GenuiWidgetColorToken(token: text) { return .token(token) }
        if let color = GenuiWidgetColor.parse(text) { return .literal(color) }
        return nil
    }
}

// MARK: - Fields

/// A node's fields as written, with the same strictness as GenuiKit's reader.
private struct Fields {
    let raw: [String: GenuiWidgetValue]

    init(_ raw: [String: GenuiWidgetValue]) { self.raw = raw }

    func value(_ key: String) -> GenuiWidgetValue? { raw[key] }

    func string(_ key: String, limit: Int = GenuiWidgetLimits.string) -> String? {
        guard case .string(let text)? = raw[key] else { return nil }
        return text.count > limit ? String(text.prefix(limit)) : text
    }

    func stringAny(_ keys: [String], limit: Int = GenuiWidgetLimits.string) -> String? {
        for key in keys {
            if let value = string(key, limit: limit), !value.isEmpty { return value }
        }
        return nil
    }

    func bool(_ key: String) -> Bool? {
        if case .bool(let value)? = raw[key] { return value }
        return nil
    }

    func number(_ key: String, _ range: ClosedRange<Double>? = nil) -> Double? {
        guard case .number(let value)? = raw[key], value.isFinite else { return nil }
        guard let range else { return value }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    func int(_ key: String, _ range: ClosedRange<Double>) -> Int? {
        number(key, range).map { Int($0.rounded(.towardZero)) }
    }

    func unitInterval(_ key: String) -> Double? {
        switch raw[key] {
        case .number(let value)?:
            return value.isFinite ? min(1, max(0, value)) : nil
        case .string(let text)?:
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if trimmed.hasSuffix("%"), let value = Double(trimmed.dropLast()) { return min(1, max(0, value / 100)) }
            if let value = Double(trimmed), value.isFinite { return min(1, max(0, value)) }
            return nil
        default:
            return nil
        }
    }

    func coordinate(_ key: String) -> Double? {
        widgetCoordinate(raw[key])
    }

    func numberOrPercent(_ key: String, _ range: ClosedRange<Double>) -> Double? {
        let value: Double?
        switch raw[key] {
        case .number(let number)?:
            value = number.isFinite ? number : nil
        case .string(let text)?:
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            let isPercent = trimmed.hasSuffix("%")
            let number = isPercent ? String(trimmed.dropLast()) : trimmed
            if let parsed = Double(number), parsed.isFinite {
                value = isPercent ? parsed / 100 : parsed
            } else {
                value = nil
            }
        default:
            value = nil
        }
        guard let value else { return nil }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    func array(_ key: String) -> [GenuiWidgetValue]? { raw[key]?.arrayValue }

    func tone(_ key: String) -> GenuiWidgetTone? {
        guard let text = string(key, limit: 16) else { return nil }
        return switch text.lowercased() {
        case "info": .info
        case "success", "ok": .success
        case "warning", "warn": .warning
        case "danger", "error", "failed": .danger
        case "accent", "brand": .accent
        case "muted": .muted
        case "neutral": .neutral
        default: nil
        }
    }
}

/// A normalised coordinate (0...1, percentages allowed, slightly outside 0...1 for off-edge glows).
private func widgetCoordinate(_ value: GenuiWidgetValue?) -> Double? {
    switch value {
    case .number(let number)?:
        return number.isFinite ? min(2, max(-2, number)) : nil
    case .string(let text)?:
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPercent = trimmed.hasSuffix("%")
        let number = isPercent ? String(trimmed.dropLast()) : trimmed
        guard let parsed = Double(number), parsed.isFinite else { return nil }
        let scaled = isPercent ? parsed / 100 : parsed
        return min(2, max(-2, scaled))
    default:
        return nil
    }
}
