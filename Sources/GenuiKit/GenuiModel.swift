// Generative UI: the `dsh-ui` blocks Pi Roam's genui plugin puts in an answer, read into the kinds this app draws
// itself. The schema, the field aliases and the limits follow the plugin's own (`schema.ts`, `limits.ts`, `guard.ts`),
// with one difference: what the web renderer drops without a word stays visible here, named where it would have been.

import Foundation

// MARK: - JSON

/// One JSON value as a block carries it.
public enum GenuiValue: Sendable, Equatable, Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([GenuiValue])
    case object([String: GenuiValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([GenuiValue].self) { self = .array(value) }
        else if let value = try? container.decode([String: GenuiValue].self) { self = .object(value) }
        else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a JSON value") }
    }

    public var stringValue: String? { if case .string(let value) = self { return value } else { return nil } }
    public var numberValue: Double? { if case .number(let value) = self { return value } else { return nil } }
    public var arrayValue: [GenuiValue]? { if case .array(let value) = self { return value } else { return nil } }
    public var objectValue: [String: GenuiValue]? { if case .object(let value) = self { return value } else { return nil } }
}

// MARK: - Limits

/// What one block may hold, in step with the plugin's `GENUI_LIMITS`: a block is model output, so every count, depth
/// and length has a ceiling the view can draw without a stall.
public enum GenuiLimits {
    public static let nodes = 200
    public static let depth = 8
    public static let string = 2000
    public static let title = 2000
    public static let eyebrow = 64
    public static let gridColumns = 12
    public static let listItems = 50
    public static let tableRows = 50
    public static let tableColumns = 12
    public static let tableCell = 256
    public static let tableHeader = 128
    public static let keyValuePairs = 24
    public static let keyValueKey = 256
    public static let sparkPoints = 60
    public static let span = 12
    public static let gap: Double = 96
    public static let code = 12_000
    public static let codeLang = 64
    public static let dividerLabel = 64
    public static let steps = 24
    public static let timelineItems = 24
    public static let breadcrumbItems = 12
    public static let fileTreeItems = 50
    public static let fileTreeDepth = 6
    public static let treeName = 256
    public static let diffs = 24
    public static let diffPath = 1024
    public static let diffText = 20_000
    public static let jsonDepth = 32
    public static let arrowLength: ClosedRange<Double> = 16...96
    public static let iconSize: ClosedRange<Double> = 8...96
    public static let iconName = 64
    // Wave 3: blocks, chart, plot, entity-card and the social post previews.
    public static let blocksRows = 14
    public static let blocksCells = 16
    public static let blockRowLabel = 128
    public static let blockCellSub = 128
    public static let chartPoints = 60
    public static let chartPalette = 12
    public static let chartDatumLabel = 128
    public static let plotSeries = 8
    public static let plotParams = 6
    public static let plotExpression = 512
    public static let entityMetadata = 24
    public static let entityActions = 8
    public static let entityLabel = 120
    public static let entityActionName = 200
    public static let socialName = 120
    public static let socialHandle = 60
    public static let socialHeadline = 220
    public static let socialTimestamp = 80
    public static let socialImages = 4
    public static let xThreadPosts = 25
    public static let xPostText = 10_000
    public static let xPostLimit: ClosedRange<Double> = 1...25_000
    public static let linkedInText = 6000
}

// MARK: - Conditions

/// `when` / `enableWhen`: whether a node shows, by what the block's fields hold. Drops are the plugin's
/// (`conditions.ts`), so a block moved from the web reads the same here.
public struct GenuiWhen: Sendable, Equatable {
    public enum Op: String, Sendable {
        case eq, neq, `in`, notIn = "not-in", gt, gte, lt, lte, empty, notEmpty = "not-empty", checked
    }

    public let field: String
    public let op: Op
    public let value: GenuiValue?

    /// Whether the node shows. `nil` is a block read without its fields (no form is drawn): the node stays visible,
    /// as it does on the web without block state — hiding on missing state would drop a branch of the answer.
    public func holds(in state: [String: GenuiValue]?) -> Bool {
        guard let state else { return true }
        let actual: GenuiValue? = state[field]
        switch op {
        case .empty: return Self.blank(actual)
        case .notEmpty: return !Self.blank(actual)
        case .checked:
            guard let actual, actual != .null else { return value == .bool(false) }
            if case .string(let text) = actual { return !text.trimmingCharacters(in: .whitespaces).isEmpty && text != "false" }
            if case .array(let items) = actual { return !items.isEmpty }
            if case .bool(let on) = actual { return on }
            return false
        case .eq, .neq:
            guard let value, let target = Self.text(value) else { return false }
            let equal: Bool
            if let actual, case .string(let text) = actual {
                equal = text.trimmingCharacters(in: .whitespacesAndNewlines) == target
            } else if let actual, case .array(let items) = actual {
                equal = items.contains { Self.text($0) == target }
            } else if let actual, case .number(let number) = actual, let wanted = Double(target) {
                equal = number == wanted
            } else {
                equal = false
            }
            return op == .eq ? equal : (!equal && actual != nil && actual != .null)
        case .`in`, .notIn:
            guard case .array(let targets)? = value else { return false }
            let wanted = targets.compactMap(Self.text)
            let picked = Self.picked(actual)
            let hit = !picked.isEmpty && picked.contains { wanted.contains($0) }
            return op == .`in` ? hit : (!hit && actual != nil && actual != .null)
        case .gt, .gte, .lt, .lte:
            guard let value, let actual, let right = Self.number(value), let left = Self.number(actual) else { return false }
            switch op {
            case .gt: return left > right
            case .gte: return left >= right
            case .lt: return left < right
            default: return left <= right
            }
        }
    }

    /// A scalar as text; numbers print as the model wrote them (`5`, not `5.0`).
    private static func text(_ value: GenuiValue) -> String? {
        switch value {
        case .string(let text): return text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .number(let number): return number == number.rounded() && abs(number) < 1e15 ? String(Int(number)) : String(number)
        case .bool(let on): return on ? "true" : "false"
        default: return nil
        }
    }

    private static func number(_ value: GenuiValue) -> Double? {
        switch value {
        case .number(let number): return number
        case .string(let text): return Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        case .bool(let on): return on ? 1 : 0
        default: return nil
        }
    }

    /// The values a field holds, one per pick: a string is one pick, a list its entries.
    private static func picked(_ value: GenuiValue?) -> [String] {
        switch value {
        case .string(let text)?: return [text.trimmingCharacters(in: .whitespacesAndNewlines)]
        case .array(let items)?: return items.compactMap(Self.text)
        default: return []
        }
    }

    private static func blank(_ value: GenuiValue?) -> Bool {
        switch value {
        case nil, .null?: return true
        case .string(let text)?: return text.trimmingCharacters(in: .whitespaces).isEmpty
        case .array(let items)?: return items.isEmpty
        default: return false
        }
    }
}

// MARK: - Spec

/// A whole `dsh-ui` block: what the app can be sure of from its JSON.
public struct GenuiSpec: Sendable, Equatable {
    public var title: String?
    public var gap: Double?
    /// The block updates the web client's side panel; the app draws it in the answer like any other.
    public var panel = false
    public var items: [GenuiNode] = []
}

/// One component: its body and the layout hints any node may carry.
public struct GenuiNode: Sendable, Equatable {
    public init(body: GenuiBody, span: Int? = nil, when: GenuiWhen? = nil, enableWhen: GenuiWhen? = nil, disabledReason: String? = nil) {
        self.body = body
        self.span = span
        self.when = when
        self.enableWhen = enableWhen
        self.disabledReason = disabledReason
    }

    /// How many grid columns the node takes (`2...12`).
    public var span: Int?
    public var when: GenuiWhen?
    public var enableWhen: GenuiWhen?
    public var disabledReason: String?
    public let body: GenuiBody
}

public enum GenuiBody: Sendable, Equatable {
    case text(GenuiText)
    case row(GenuiRow)
    case col(GenuiCol)
    case grid(GenuiGrid)
    case card(GenuiCard)
    case stat(GenuiStat)
    case list(GenuiList)
    case table(GenuiTable)
    case callout(GenuiCallout)
    case badge(GenuiBadge)
    case keyValue(GenuiKeyValue)
    case divider(GenuiDivider)
    case spacer
    case arrow(GenuiArrow)
    case hero(GenuiHero)
    case progress(GenuiProgress)
    case avatar(GenuiAvatar)
    case timeline(GenuiTimeline)
    case steps(GenuiSteps)
    case breadcrumb(GenuiBreadcrumb)
    case icon(GenuiIcon)
    case code(GenuiCode)
    case json(GenuiJSON)
    case diff(GenuiDiff)
    case fileTree(GenuiFileTree)
    case blocks(GenuiBlocks)
    case chart(GenuiChart)
    case plot(GenuiPlot)
    case entityCard(GenuiEntityCard)
    case xPost(GenuiXPost)
    case linkedInPost(GenuiLinkedInPost)
    /// A type this app has no view for yet: named where it would have been, so nothing goes missing in silence.
    case unsupported(type: String)
}

public struct GenuiText: Sendable, Equatable {
    public enum Size: String, Sendable { case display, h1, h2, h3, body, muted, caption }
    public enum Align: String, Sendable { case left, center, right }
    public enum Tone: String, Sendable { case danger, success, warning, info, muted }

    public var content: String
    public var size: Size = .body
    public var align: Align?
    public var tone: Tone?
    public var mono = false
}

public struct GenuiRow: Sendable, Equatable {
    public enum Justify: String, Sendable { case start, center, end, between }

    public var items: [GenuiNode]
    public var wrap = false
    public var spacer = false
    public var justify: Justify?
}

public struct GenuiCol: Sendable, Equatable {
    public var items: [GenuiNode]
    public var gap: Double?
    /// Its share of the row, in percent (`1...100`).
    public var width: Double?
}

public struct GenuiGrid: Sendable, Equatable {
    public var cols: Int
    public var items: [GenuiNode]
}

public struct GenuiCard: Sendable, Equatable {
    public enum Tone: String, Sendable { case info, success, warning, danger }

    public var items: [GenuiNode]
    public var title: String?
    public var eyebrow: String?
    public var tone: Tone?
    public var accent: String?
    public var flat = false
}

public struct GenuiStat: Sendable, Equatable {
    public var label: String
    public var value: String
    public var delta: String?
    public var spark: [Double]?
    public var hero = false

    /// A delta starting with a minus is a fall; anything else counts as a rise, as on the web.
    public var falling: Bool { delta?.hasPrefix("-") ?? false }
}

public struct GenuiList: Sendable, Equatable {
    public enum Item: Sendable, Equatable {
        case text(String)
        case entry(title: String, desc: String?)
        case node(GenuiNode)
    }

    public var items: [Item]
    /// The id of an input whose value narrows the list: no inputs are drawn yet, so it stays unread.
    public var filter: String?
}

public struct GenuiTable: Sendable, Equatable {
    public enum Cell: Sendable, Equatable {
        case text(String)
        case number(Double)

        var text: String {
            switch self {
            case .text(let text): return text
            case .number(let number): return GenuiTable.format(number)
            }
        }

        /// The cell read as a number for ordering, the way the web reads `-4.1%`, `1,204` and `2.4k`.
        var sortable: Double? {
            switch self {
            case .number(let number): return number
            case .text(let text):
                var trimmed = text.trimmingCharacters(in: .whitespaces)
                if let first = trimmed.first, "¥$€£".contains(first) { trimmed.removeFirst() }
                if trimmed.hasSuffix("%") { trimmed.removeLast() }
                let multiplier: Double
                let suffix = trimmed.last?.lowercased() ?? ""
                if suffix == "k" { multiplier = 1_000 } else if suffix == "m" { multiplier = 1_000_000 } else if suffix == "b" { multiplier = 1_000_000_000 } else { multiplier = 1 }
                if multiplier != 1 { trimmed.removeLast() }
                trimmed = trimmed.replacingOccurrences(of: ",", with: "")
                return Double(trimmed).map { $0 * multiplier }
            }
        }
    }

    /// What a column's cells are drawn as (`table.types`); `text` leaves it to the cell.
    public enum CellType: String, Sendable {
        case text, num, delta, bar, badge, spark, ring, index, group
    }

    public var columns: [String]
    public var rows: [[Cell]]
    public var types: [CellType]
    public var total = false
    public var wrap = false
    /// Per row, the nodes that row opens into; `nil` at an index that does not open.
    public var details: [[GenuiNode]?]

    /// A row that names the rows under it: its first cell is filled and the rest empty (`types[0] == group`).
    public func isGroupRow(_ row: [Cell]) -> Bool {
        guard types.first == .group, case .text(let label)? = row.first else { return false }
        return !label.trimmingCharacters(in: .whitespaces).isEmpty && row.dropFirst().allSatisfy { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Columns a `total` row adds up: every filled cell a number, and at least one of them.
    public var numericColumns: [Bool] {
        columns.indices.map { column in
            var any = false
            for row in rows where !isGroupRow(row) {
                guard column < row.count else { continue }
                let cell = row[column]
                if case .text(let text) = cell, text.trimmingCharacters(in: .whitespaces).isEmpty { continue }
                guard cell.sortable != nil else { return false }
                any = true
            }
            return any
        }
    }

    /// The sums a `total` row shows, one per column; `nil` where the column is not a number's.
    public var totals: [Double?] {
        let numeric = numericColumns
        return columns.indices.map { column in
            guard numeric[column] else { return nil }
            return rows.reduce(0.0) { sum, row in
                guard column < row.count else { return sum }
                return sum + (row[column].sortable ?? 0)
            }
        }
    }

    /// A sum as the row prints it: whole numbers unbroken, others to two places.
    public static func format(_ number: Double) -> String {
        if number == number.rounded() && abs(number) < 1e15 { return String(Int(number)) }
        return String((number * 100).rounded() / 100)
    }
}

public struct GenuiCallout: Sendable, Equatable {
    public enum Tone: String, Sendable { case info, success, warning, error }

    public var content: String
    public var title: String?
    public var tone: Tone = .info
}

public struct GenuiBadge: Sendable, Equatable {
    public enum Tone: String, Sendable { case success, warn, danger, accent }

    public var label: String
    public var tone: Tone?
    public var icon: String?
}

public struct GenuiKeyValue: Sendable, Equatable {
    public struct Pair: Sendable, Equatable {
        var key: String
        var value: String
    }

    public var pairs: [Pair]
}

public struct GenuiDivider: Sendable, Equatable {
    public var label: String?

    public init(label: String? = nil) { self.label = label }
}

public struct GenuiSpacer: Sendable, Equatable {
    public init() {}
}

public struct GenuiArrow: Sendable, Equatable {
    public enum Dir: String, Sendable { case down, right }

    public var dir: Dir = .down
    public var length: Double?
    public var label: String?

    public init(dir: Dir = .down, length: Double? = nil, label: String? = nil) {
        self.dir = dir
        self.length = length
        self.label = label
    }
}

public struct GenuiHero: Sendable, Equatable {
    public enum Tone: String, Sendable { case accent, success, warning, danger }

    public var title: String
    public var subtitle: String?
    public var value: String?
    public var label: String?
    public var delta: String?
    public var spark: [Double]?
    public var tone: Tone = .accent

    public init(title: String, subtitle: String? = nil, value: String? = nil, label: String? = nil, delta: String? = nil, spark: [Double]? = nil, tone: Tone = .accent) {
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.label = label
        self.delta = delta
        self.spark = spark
        self.tone = tone
    }

    /// A delta starting with a minus is a fall; anything else counts as a rise, as on the web.
    public var falling: Bool { delta?.hasPrefix("-") ?? false }
}

public struct GenuiProgress: Sendable, Equatable {
    public enum Variant: String, Sendable { case bar, ring }

    /// From 0 to 100.
    public var value: Double
    public var label: String?
    public var valueLabel: String?
    public var variant: Variant = .bar
    public var target: Double?

    public init(value: Double, label: String? = nil, valueLabel: String? = nil, variant: Variant = .bar, target: Double? = nil) {
        self.value = value
        self.label = label
        self.valueLabel = valueLabel
        self.variant = variant
        self.target = target
    }
}

public struct GenuiAvatar: Sendable, Equatable {
    public var name: String
    /// A literal colour the block paints the circle with; nil picks one from the name.
    public var color: String?

    public init(name: String, color: String? = nil) {
        self.name = name
        self.color = color
    }
}

public struct GenuiTimeline: Sendable, Equatable {
    public struct Item: Sendable, Equatable {
        public var title: String
        public var desc: String?
        public var time: String?

        public init(title: String, desc: String? = nil, time: String? = nil) {
            self.title = title
            self.desc = desc
            self.time = time
        }
    }

    public var items: [Item]

    public init(items: [Item]) { self.items = items }
}

public struct GenuiSteps: Sendable, Equatable {
    public struct Step: Sendable, Equatable {
        public var title: String
        public var desc: String?

        public init(title: String, desc: String? = nil) {
            self.title = title
            self.desc = desc
        }
    }

    public var steps: [Step]
    /// Where the procedure stands, from 0; nil means every step is done.
    public var current: Int?

    public init(steps: [Step], current: Int? = nil) {
        self.steps = steps
        self.current = current
    }
}

public struct GenuiBreadcrumb: Sendable, Equatable {
    public var items: [String]

    public init(items: [String]) { self.items = items }
}

public struct GenuiIcon: Sendable, Equatable {
    public enum Tone: String, Sendable { case `default`, muted, info, success, warning, danger }

    public var name: String
    public var label: String?
    public var tone: Tone = .default
    public var size: Int?
    public var tile = false

    public init(name: String, label: String? = nil, tone: Tone = .default, size: Int? = nil, tile: Bool = false) {
        self.name = name
        self.label = label
        self.tone = tone
        self.size = size
        self.tile = tile
    }
}

public struct GenuiCode: Sendable, Equatable {
    public var code: String
    public var lang: String?

    public init(code: String, lang: String? = nil) {
        self.code = code
        self.lang = lang
    }
}

public struct GenuiJSON: Sendable, Equatable {
    public var value: GenuiValue

    public init(value: GenuiValue) { self.value = value }
}

public struct GenuiDiff: Sendable, Equatable {
    public struct Change: Sendable, Equatable {
        public var path: String
        /// nil for a new file.
        public var oldText: String?
        public var newText: String

        public init(path: String, oldText: String? = nil, newText: String) {
            self.path = path
            self.oldText = oldText
            self.newText = newText
        }
    }

    public var diffs: [Change]

    public init(diffs: [Change]) { self.diffs = diffs }
}

public struct GenuiFileTree: Sendable, Equatable {
    public struct Item: Sendable, Equatable {
        public enum Kind: String, Sendable { case file, dir }

        public var name: String
        public var type: Kind?
        public var children: [Item]

        public init(name: String, type: Kind? = nil, children: [Item] = []) {
            self.name = name
            self.type = type
            self.children = children
        }

        /// A folder when it says so, or when it has children.
        public var isDirectory: Bool { type == .dir || !children.isEmpty }
    }

    public var items: [Item]

    public init(items: [Item]) { self.items = items }
}

// MARK: Wave 3 — display figures, charts and cards

/// A figure of cells in rows: parts of a whole, rounds, lanes, bits (`blocks`).
public struct GenuiBlocks: Sendable, Equatable {
    public struct Cell: Sendable, Equatable {
        public enum Tone: String, Sendable { case accent, success, warning, danger, muted }

        public var text: String
        public var tone: Tone?
        public var color: String?
        public var sub: String?

        public init(text: String, tone: Tone? = nil, color: String? = nil, sub: String? = nil) {
            self.text = text
            self.tone = tone
            self.color = color
            self.sub = sub
        }
    }

    public struct Row: Sendable, Equatable {
        public enum Variant: String, Sendable { case fill, outline, plain }

        public var label: String?
        /// `nil` is a blank lane slot (a gap), written `null` in the block.
        public var cells: [Cell?]
        public var color: String?
        public var variant: Variant?

        public init(label: String? = nil, cells: [Cell?], color: String? = nil, variant: Variant? = nil) {
            self.label = label
            self.cells = cells
            self.color = color
            self.variant = variant
        }
    }

    public var rows: [Row]
    /// Fixes a shared lane count; without it each row divides its own width.
    public var columns: Int?
    public var title: String?
    public var caption: String?

    public init(rows: [Row], columns: Int? = nil, title: String? = nil, caption: String? = nil) {
        self.rows = rows
        self.columns = columns
        self.title = title
        self.caption = caption
    }
}

/// A quick comparison of a few points: bars, a line or a share of a whole (`chart`).
public struct GenuiChart: Sendable, Equatable {
    public enum Kind: String, Sendable { case bars, line, donut }

    public struct Datum: Sendable, Equatable {
        public var label: String
        public var value: Double
        public var color: String?

        public init(label: String, value: Double, color: String? = nil) {
            self.label = label
            self.value = value
            self.color = color
        }
    }

    public struct Series: Sendable, Equatable {
        public var label: String
        public var color: String?
        public var data: [Datum]

        public init(label: String, color: String? = nil, data: [Datum]) {
            self.label = label
            self.color = color
            self.data = data
        }
    }

    public var kind: Kind = .bars
    public var data: [Datum]
    public var series: [Series]?
    public var horizontal = false
    public var stacked = false
    /// The id of an input that narrows the chart: no inputs are drawn yet, so it stays unread.
    public var filter: String?
    public var palette: [String]?

    public init(kind: Kind = .bars, data: [Datum], series: [Series]? = nil, horizontal: Bool = false, stacked: Bool = false, filter: String? = nil, palette: [String]? = nil) {
        self.kind = kind
        self.data = data
        self.series = series
        self.horizontal = horizontal
        self.stacked = stacked
        self.filter = filter
        self.palette = palette
    }
}

/// Mathematical functions of x (`plot`): sampled from the plugin's safe expression grammar.
public struct GenuiPlot: Sendable, Equatable {
    public enum Kind: String, Sendable { case line, area, scatter }

    public struct Param: Sendable, Equatable {
        public var name: String
        public var value: Double
        public var min: Double?
        public var max: Double?
        public var step: Double?
        public var animateTo: Double?
        public var durationMs: Double?
        public var loop = false

        public init(name: String, value: Double, min: Double? = nil, max: Double? = nil, step: Double? = nil, animateTo: Double? = nil, durationMs: Double? = nil, loop: Bool = false) {
            self.name = name
            self.value = value
            self.min = min
            self.max = max
            self.step = step
            self.animateTo = animateTo
            self.durationMs = durationMs
            self.loop = loop
        }
    }

    public struct Series: Sendable, Equatable {
        public var expr: String
        public var label: String?
        public var color: String?
        public var kind: Kind?
        public var params: [Param]

        public init(expr: String, label: String? = nil, color: String? = nil, kind: Kind? = nil, params: [Param] = []) {
            self.expr = expr
            self.label = label
            self.color = color
            self.kind = kind
            self.params = params
        }
    }

    public var series: [Series]
    public var xMin: Double?
    public var xMax: Double?
    public var yMin: Double?
    public var yMax: Double?
    public var title: String?

    public init(series: [Series], xMin: Double? = nil, xMax: Double? = nil, yMin: Double? = nil, yMax: Double? = nil, title: String? = nil) {
        self.series = series
        self.xMin = xMin
        self.xMax = xMax
        self.yMin = yMin
        self.yMax = yMax
        self.title = title
    }
}

/// A person, a place or a product with its facts (`entity-card`). Its `actions` are kept for wave 4; the card
/// itself is static, and its image URL is a placeholder until images can be shown without a remote fetch.
public struct GenuiEntityCard: Sendable, Equatable {
    public struct Fact: Sendable, Equatable {
        public var label: String
        public var value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public struct Action: Sendable, Equatable {
        public enum Tone: String, Sendable { case primary, danger, success, ghost }

        public var label: String
        public var action: String
        public var tone: Tone?

        public init(label: String, action: String, tone: Tone? = nil) {
            self.label = label
            self.action = action
            self.tone = tone
        }
    }

    public var name: String
    public var image: String?
    public var imageAlt: String?
    public var description: String?
    public var metadata: [Fact]
    public var href: String?
    public var sourceLabel: String?
    public var actions: [Action]

    public init(name: String, image: String? = nil, imageAlt: String? = nil, description: String? = nil, metadata: [Fact] = [], href: String? = nil, sourceLabel: String? = nil, actions: [Action] = []) {
        self.name = name
        self.image = image
        self.imageAlt = imageAlt
        self.description = description
        self.metadata = metadata
        self.href = href
        self.sourceLabel = sourceLabel
        self.actions = actions
    }
}

/// The author of a social post preview.
public struct GenuiSocialAuthor: Sendable, Equatable {
    public var name: String
    public var handle: String?
    public var headline: String?
    public var avatar: String?
    public var verified: Bool

    public init(name: String, handle: String? = nil, headline: String? = nil, avatar: String? = nil, verified: Bool = false) {
        self.name = name
        self.handle = handle
        self.headline = headline
        self.avatar = avatar
        self.verified = verified
    }
}

/// A draft post or thread for X, as it will look, with each post's count (`x-post`).
public struct GenuiXPost: Sendable, Equatable {
    public struct Quote: Sendable, Equatable {
        public var text: String
        public var name: String?
        public var handle: String?

        public init(text: String, name: String? = nil, handle: String? = nil) {
            self.text = text
            self.name = name
            self.handle = handle
        }
    }

    public struct Post: Sendable, Equatable {
        public var text: String
        /// Validated image URLs; never fetched by this library (drawn as placeholders).
        public var images: [String]
        public var quote: Quote?

        public init(text: String, images: [String] = [], quote: Quote? = nil) {
            self.text = text
            self.images = images
            self.quote = quote
        }
    }

    public var author: GenuiSocialAuthor
    public var posts: [Post]
    public var timestamp: String?
    /// The weighted-character limit a post is counted against (X's standard 280 unless set).
    public var limit: Int?

    public init(author: GenuiSocialAuthor, posts: [Post], timestamp: String? = nil, limit: Int? = nil) {
        self.author = author
        self.posts = posts
        self.timestamp = timestamp
        self.limit = limit
    }

    /// X's standard post limit in weighted characters.
    public static let defaultLimit = 280
}

/// A draft post for LinkedIn, folded where the feed folds it (`linkedin-post`).
public struct GenuiLinkedInPost: Sendable, Equatable {
    public enum Device: String, Sendable { case desktop, mobile }

    public var author: GenuiSocialAuthor
    public var text: String
    /// Validated image URLs; never fetched by this library (drawn as placeholders).
    public var images: [String]
    public var device: Device?
    public var timestamp: String?

    public init(author: GenuiSocialAuthor, text: String, images: [String] = [], device: Device? = nil, timestamp: String? = nil) {
        self.author = author
        self.text = text
        self.images = images
        self.device = device
        self.timestamp = timestamp
    }
}

// MARK: - Reading a block's fields

/// A node's fields as written, with the schema's own strictness: a string is a string, a number is a finite number,
/// an enum value outside its list is no value at all.
private struct GenuiFields {
    let raw: [String: GenuiValue]

    init(_ raw: [String: GenuiValue]) { self.raw = raw }

    func string(_ key: String, limit: Int = GenuiLimits.string) -> String? {
        guard case .string(let text)? = raw[key] else { return nil }
        return text.count > limit ? String(text.prefix(limit)) : text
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

    func choice<T: RawRepresentable>(_ key: String, as type: T.Type = T.self) -> T? where T.RawValue == String {
        guard case .string(let text)? = raw[key] else { return nil }
        return T(rawValue: text)
    }

    func array(_ key: String) -> [GenuiValue]? { raw[key]?.arrayValue }
    func value(_ key: String) -> GenuiValue? { raw[key] }

    /// The `when` a node carries; a malformed one is no condition (the node stays visible).
    func when(_ key: String) -> GenuiWhen? {
        guard let object = raw[key]?.objectValue else { return nil }
        let fields = GenuiFields(object)
        guard let field = fields.string("field", limit: 80), let op = fields.choice("op", as: GenuiWhen.Op.self) else { return nil }
        let target: GenuiValue?
        switch fields.value("value") {
        case .string?, .number?, .bool?: target = fields.value("value")
        case .array(let entries)?:
            // A short list of scalars; anything else is no value.
            let scalars = entries.prefix(12).filter { if case .string = $0 { return true } else if case .number = $0 { return true } else { return false } }
            target = scalars.isEmpty || scalars.count != entries.count ? nil : .array(Array(scalars))
        default: target = nil
        }
        return GenuiWhen(field: field, op: op, value: target)
    }
}

// MARK: - Decoding

/// Why a block cannot be read: said to the person in place of the drawing.
public struct GenuiFailure: Error, Equatable {
    public let message: String

    public init(message: String) { self.message = message }
}

/// The block's tree, read with its limits: nodes past the budget, past the depth, or missing what their type needs
/// are dropped; a type the app does not know stays as a placeholder.
public struct GenuiReader {
    private var remaining = GenuiLimits.nodes

    public init() {}

    public mutating func spec(_ value: GenuiValue) -> Result<GenuiSpec, GenuiFailure> {
        var root: [String: GenuiValue]
        switch value {
        case .array(let items):
            guard !items.isEmpty else { return .failure(GenuiFailure(message: "A block needs at least one item.")) }
            root = ["items": value]
        case .object(let object):
            if Self.isComponentRoot(object) {
                var wrapper: [String: GenuiValue] = ["items": .array([value])]
                // A root that is one component: its `title` is the block's when the component has none of its own.
                if let type = object["type"]?.stringValue, let title = object["title"]?.stringValue, !Self.hasOwnTitle(type) {
                    wrapper["title"] = .string(String(title.prefix(GenuiLimits.string)))
                }
                root = wrapper
            } else {
                root = object
            }
        default:
            return .failure(GenuiFailure(message: "A block is a JSON object with a list of items."))
        }
        guard case .array(let rawItems)? = root["items"] else {
            return .failure(GenuiFailure(message: "A block is a JSON object with a list of items."))
        }
        let fields = GenuiFields(root)
        var spec = GenuiSpec(title: fields.string("title", limit: GenuiLimits.title), gap: fields.number("gap", 0...GenuiLimits.gap))
        spec.panel = fields.bool("panel") ?? false
        spec.items = nodes(rawItems, depth: 0)
        return .success(spec)
    }

    /// A node's children, within the budget.
    private mutating func nodes(_ values: [GenuiValue], depth: Int) -> [GenuiNode] {
        var out: [GenuiNode] = []
        for value in values {
            if let node = node(value, depth: depth) { out.append(node) }
        }
        return out
    }

    private mutating func node(_ value: GenuiValue, depth: Int) -> GenuiNode? {
        guard let object = value.objectValue else { return nil }
        // A node may leave its `type` out when its fields name the one component they fit (`columns` + `rows`).
        guard let type = object["type"]?.stringValue ?? Self.inferredType(object) else { return nil }
        guard depth <= GenuiLimits.depth, remaining > 0 else { return nil }
        remaining -= 1
        let fields = GenuiFields(object)
        let body: GenuiBody?
        switch type {
        case "text": body = Self.text(fields)
        case "row": body = row(fields, depth: depth)
        case "col": body = col(fields, depth: depth)
        case "grid": body = grid(fields, depth: depth)
        case "card": body = card(fields, depth: depth)
        case "stat": body = Self.stat(fields) ?? statGroup(fields, depth: depth)
        case "list": body = list(fields, depth: depth)
        case "table": body = table(fields, depth: depth)
        case "callout": body = Self.callout(fields)
        case "badge": body = Self.badge(fields)
        case "keyvalue": body = Self.keyValue(fields)
        case "divider": body = Self.divider(fields)
        case "spacer": body = .spacer
        case "arrow": body = Self.arrow(fields)
        case "hero": body = Self.hero(fields)
        case "progress": body = Self.progress(fields)
        case "avatar": body = Self.avatar(fields)
        case "timeline": body = Self.timeline(fields)
        case "steps": body = Self.steps(fields)
        case "breadcrumb": body = Self.breadcrumb(fields)
        case "icon": body = Self.icon(fields)
        case "code": body = Self.code(fields)
        case "json": body = Self.json(fields)
        case "diff": body = Self.diff(fields)
        case "file-tree": body = Self.fileTree(fields)
        case "blocks": body = Self.blocks(fields)
        case "chart": body = Self.chart(fields)
        case "plot": body = Self.plot(fields)
        case "entity-card": body = Self.entityCard(fields)
        case "x-post": body = Self.xPost(fields)
        case "linkedin-post": body = Self.linkedInPost(fields)
        default:
            // Anything else (`chart`, `mermaid`, a form control, a name nobody knows): named, not swallowed.
            body = .unsupported(type: String(type.prefix(40)))
        }
        guard let body else { return nil }
        var node = GenuiNode(body: body)
        node.span = fields.int("span", 2...Double(GenuiLimits.span))
        node.when = fields.when("when")
        node.enableWhen = fields.when("enableWhen")
        node.disabledReason = fields.string("disabledReason", limit: 200)
        return node
    }

    // MARK: Nodes

    private static func text(_ f: GenuiFields) -> GenuiBody? {
        guard let content = f.string("content") ?? f.string("text") else { return nil }
        var text = GenuiText(content: content)
        text.size = f.choice("size") ?? .body
        // `center: true` is the older spelling of `align: center`.
        text.align = f.choice("align") ?? ((f.bool("center") ?? false) ? .center : nil)
        text.tone = f.choice("tone")
        text.mono = f.bool("mono") ?? false
        return .text(text)
    }

    private mutating func row(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let items = f.array("items") else { return nil }
        let children = nodes(items, depth: depth + 1)
        guard !children.isEmpty else { return nil }
        var row = GenuiRow(items: children)
        row.wrap = f.bool("wrap") ?? false
        row.spacer = f.bool("spacer") ?? false
        row.justify = f.choice("justify")
        return .row(row)
    }

    private mutating func col(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let items = f.array("items") else { return nil }
        let children = nodes(items, depth: depth + 1)
        guard !children.isEmpty else { return nil }
        return .col(GenuiCol(items: children, gap: f.number("gap", 0...GenuiLimits.gap), width: f.number("width", 1...100)))
    }

    private mutating func grid(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let items = f.array("items") else { return nil }
        let children = nodes(items, depth: depth + 1)
        guard !children.isEmpty else { return nil }
        let cols = f.int("cols", 1...Double(GenuiLimits.gridColumns)) ?? f.int("columns", 1...Double(GenuiLimits.gridColumns)) ?? 1
        return .grid(GenuiGrid(cols: cols, items: children))
    }

    private mutating func card(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        var children: [GenuiNode] = []
        if let items = f.array("items") ?? f.array("content") ?? f.array("body") {
            children = nodes(items, depth: depth + 1)
        }
        var card = GenuiCard(items: children)
        card.title = f.string("title") ?? f.string("label")
        card.eyebrow = f.string("eyebrow", limit: GenuiLimits.eyebrow)
        card.tone = f.choice("tone")
        card.accent = Self.color(f.string("accent"))
        card.flat = f.bool("flat") ?? false
        // A card with nothing inside is no box; its title, if it has one, is still something said.
        if children.isEmpty, card.title == nil, card.eyebrow == nil { return nil }
        return .card(card)
    }

    private static func stat(_ f: GenuiFields) -> GenuiBody? {
        guard let label = f.string("label"), let value = f.string("value", limit: 128) else { return nil }
        var stat = GenuiStat(label: label, value: value)
        stat.delta = f.string("delta", limit: 64)
        stat.spark = spark(f.value("spark"))
        stat.hero = (f.string("size", limit: 16) ?? "") == "hero"
        return .stat(stat)
    }

    /// One `stat` carrying a list of metrics (`{type: "stat", items: [{label, value}, …]}`) means those metrics side
    /// by side: the web reads it as a row of stats, and so does the app.
    private mutating func statGroup(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let items = f.array("items"), !items.isEmpty else { return nil }
        var stats: [GenuiNode] = []
        for entry in items {
            if case .object(let object) = entry, object["type"]?.stringValue != nil {
                if let node = node(entry, depth: depth + 1) { stats.append(node) }
                continue
            }
            guard let object = entry.objectValue else { return nil }
            let fields = GenuiFields(object)
            guard let label = fields.string("label") ?? fields.string("name"), let value = fields.string("value", limit: 128) else { return nil }
            var stat = GenuiStat(label: label, value: value)
            stat.delta = fields.string("delta", limit: 64)
            stat.spark = Self.spark(fields.value("spark"))
            stat.hero = (fields.string("size", limit: 16) ?? "") == "hero"
            stats.append(GenuiNode(body: .stat(stat)))
        }
        return stats.isEmpty ? nil : .row(GenuiRow(items: stats))
    }

    /// A spark is at least two points and at most 60, all numbers.
    private static func spark(_ value: GenuiValue?) -> [Double]? {
        guard case .array(let items)? = value else { return nil }
        let points = items.prefix(GenuiLimits.sparkPoints)
        let numbers = points.compactMap { item -> Double? in
            switch item {
            case .number(let number): return number.isFinite ? number : nil
            case .string(let text): return Double(text)
            default: return nil
            }
        }
        guard numbers.count >= 2, numbers.count == points.count else { return nil }
        return numbers
    }

    private mutating func list(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let raw = f.array("items") else { return nil }
        var items: [GenuiList.Item] = []
        for entry in raw {
            guard items.count < GenuiLimits.listItems else { break }
            switch entry {
            case .string(let text):
                items.append(.text(String(text.prefix(GenuiLimits.string))))
            case .object(let object):
                if object["type"]?.stringValue != nil {
                    if let node = node(entry, depth: depth + 1) { items.append(.node(node)) }
                } else {
                    let fields = GenuiFields(object)
                    // `label`, `name`, `text` and `content` are what models write for a title; `description` for a desc.
                    let title = fields.string("title") ?? fields.string("label") ?? fields.string("name") ?? fields.string("text") ?? fields.string("content")
                    let desc = fields.string("desc") ?? fields.string("description") ?? fields.string("detail")
                    if let title { items.append(.entry(title: title, desc: desc)) }
                }
            default:
                continue
            }
        }
        guard !items.isEmpty else { return nil }
        return .list(GenuiList(items: items, filter: f.string("filter", limit: 64)))
    }

    private mutating func table(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        // `headers` and `data` are what models write for `columns` and `rows`.
        let declaredColumns = f.array("columns") ?? f.array("headers")
        let rawRows = f.array("rows") ?? f.array("data") ?? f.array("items")
        var columns = Self.columns(declaredColumns)
        var rows = Self.rows(rawRows, keys: Self.columnKeys(declaredColumns))
        // No columns named: the first row is the header, as a pasted table reads.
        if declaredColumns == nil, let header = rows.first {
            columns = header.prefix(GenuiLimits.tableColumns).map { String($0.text.prefix(GenuiLimits.tableHeader)) }
            rows.removeFirst()
        }
        guard !columns.isEmpty else { return nil }
        rows = rows.compactMap { row in
            let cells = row.prefix(columns.count)
            return cells.isEmpty ? nil : Array(cells)
        }
        guard !rows.isEmpty else { return nil }
        let rawTypes = f.array("types")
        let types: [GenuiTable.CellType] = columns.indices.map { index in
            guard let rawTypes, index < rawTypes.count, case .string(let name) = rawTypes[index], let type = GenuiTable.CellType(rawValue: name) else { return .text }
            return type
        }
        var table = GenuiTable(columns: columns, rows: rows, types: types, details: Array(repeating: nil, count: rows.count))
        table.total = f.bool("total") ?? false
        table.wrap = f.bool("wrap") ?? false
        if let rawDetails = f.array("details") {
            var any = false
            for (index, entry) in rawDetails.enumerated() where index < rows.count {
                guard !table.isGroupRow(rows[index]), case .array(let rawNodes) = entry else { continue }
                let nodes = nodes(rawNodes, depth: depth + 1)
                if !nodes.isEmpty {
                    table.details[index] = nodes
                    any = true
                }
            }
            if !any { table.details = [] }
        }
        return .table(table)
    }

    private static func columns(_ raw: [GenuiValue]?) -> [String] {
        guard let raw else { return [] }
        var out: [String] = []
        for entry in raw {
            guard out.count < GenuiLimits.tableColumns else { break }
            switch entry {
            case .string(let text): out.append(String(text.prefix(GenuiLimits.tableHeader)))
            case .object(let object):
                let fields = GenuiFields(object)
                if let label = fields.string("label") ?? fields.string("value") ?? fields.string("title") ?? fields.string("name", limit: GenuiLimits.tableHeader) {
                    out.append(String(label.prefix(GenuiLimits.tableHeader)))
                }
            default: continue
            }
        }
        return out
    }

    private static func columnKeys(_ raw: [GenuiValue]?) -> [String] {
        raw?.compactMap { entry in
            guard case .object(let object) = entry else { return nil }
            let fields = GenuiFields(object)
            return fields.string("key") ?? fields.string("name") ?? fields.string("field") ?? fields.string("label") ?? fields.string("title")
        } ?? []
    }

    /// Rows as cells: a list of lists, or a list of records read by the columns' keys.
    private static func rows(_ raw: [GenuiValue]?, keys: [String]) -> [[GenuiTable.Cell]] {
        guard let raw else { return [] }
        var out: [[GenuiTable.Cell]] = []
        var objectKeys: [String] = keys
        for entry in raw {
            guard out.count < GenuiLimits.tableRows else { break }
            switch entry {
            case .array(let cells):
                let converted = cells.prefix(GenuiLimits.tableColumns).compactMap(cell)
                if !converted.isEmpty { out.append(converted) }
            case .object(let object):
                if objectKeys.isEmpty { objectKeys = object.keys.sorted() }
                let converted = objectKeys.prefix(GenuiLimits.tableColumns).compactMap { cell(object[$0]) }
                if !converted.isEmpty { out.append(converted) }
            default:
                continue
            }
        }
        return out
    }

    private static func cell(_ value: GenuiValue?) -> GenuiTable.Cell? {
        switch value {
        case .string(let text)?: return .text(String(text.prefix(GenuiLimits.tableCell)))
        case .number(let number)?: return number.isFinite ? .number(number) : nil
        case .bool(let on)?: return .text(on ? "true" : "false")
        default: return nil
        }
    }

    private static func callout(_ f: GenuiFields) -> GenuiBody? {
        // The prose is `content`; models also write `text`, `body` or `desc`.
        guard let content = f.string("content") ?? f.string("text") ?? f.string("body") ?? f.string("desc") else { return nil }
        var callout = GenuiCallout(content: content)
        callout.title = f.string("title")
        // `danger` and `warn` are the other families' spellings of the same tones.
        switch (f.string("tone", limit: 16) ?? "").lowercased() {
        case "success": callout.tone = .success
        case "warning", "warn": callout.tone = .warning
        case "error", "danger": callout.tone = .error
        default: callout.tone = .info
        }
        return .callout(callout)
    }

    private static func badge(_ f: GenuiFields) -> GenuiBody? {
        guard let label = f.string("label") ?? f.string("text") ?? f.string("value") else { return nil }
        var badge = GenuiBadge(label: label)
        badge.tone = f.choice("tone")
        badge.icon = f.string("icon", limit: 64)
        return .badge(badge)
    }

    private static func keyValue(_ f: GenuiFields) -> GenuiBody? {
        guard let raw = f.array("pairs") ?? f.array("items") ?? f.array("rows") ?? f.array("entries") else { return nil }
        var pairs: [GenuiKeyValue.Pair] = []
        for entry in raw {
            guard pairs.count < GenuiLimits.keyValuePairs else { break }
            switch entry {
            case .object(let object):
                let fields = GenuiFields(object)
                // `label` is what models write for `key`.
                guard let key = fields.string("key", limit: GenuiLimits.keyValueKey) ?? fields.string("label", limit: GenuiLimits.keyValueKey),
                      let value = fields.string("value")
                else { continue }
                pairs.append(.init(key: key, value: value))
            case .array(let cells):
                // A pair written as two cells: `[key, value]`.
                guard let key = cells.first?.stringValue.map({ String($0.prefix(GenuiLimits.keyValueKey)) }) else { continue }
                pairs.append(.init(key: key, value: cells.count > 1 ? stringOf(cell: cells[1]) : ""))
            default:
                continue
            }
        }
        guard !pairs.isEmpty else { return nil }
        return .keyValue(GenuiKeyValue(pairs: pairs))
    }

    // MARK: Wave 2 — display and layout

    private static func divider(_ f: GenuiFields) -> GenuiBody? {
        // `title` and `text` are what models write for a labeled separator.
        let label = f.string("label", limit: GenuiLimits.dividerLabel)
            ?? f.string("title", limit: GenuiLimits.dividerLabel)
            ?? f.string("text", limit: GenuiLimits.dividerLabel)
        return .divider(GenuiDivider(label: label))
    }

    private static func arrow(_ f: GenuiFields) -> GenuiBody? {
        var arrow = GenuiArrow()
        arrow.dir = f.choice("dir") ?? f.choice("direction") ?? .down
        arrow.length = f.int("length", GenuiLimits.arrowLength).map(Double.init)
        arrow.label = f.string("label", limit: 200)
        return .arrow(arrow)
    }

    private static func hero(_ f: GenuiFields) -> GenuiBody? {
        guard let title = f.string("title") else { return nil }
        var hero = GenuiHero(title: title)
        hero.subtitle = f.string("subtitle")
        hero.value = f.string("value", limit: 128)
        hero.label = f.string("label")
        hero.delta = f.string("delta", limit: 64)
        hero.spark = spark(f.value("spark"))
        hero.tone = f.choice("tone") ?? .accent
        return .hero(hero)
    }

    private static func progress(_ f: GenuiFields) -> GenuiBody? {
        // A percentage, clamped into 0..100; anything else is no progress at all.
        guard let value = f.number("value", 0...100) else { return nil }
        var progress = GenuiProgress(value: value)
        progress.label = f.string("label")
        progress.valueLabel = f.string("valueLabel", limit: 64)
        progress.variant = f.choice("variant") ?? .bar
        progress.target = f.number("target", 0...100)
        return .progress(progress)
    }

    private static func avatar(_ f: GenuiFields) -> GenuiBody? {
        guard let name = f.string("name", limit: 64) else { return nil }
        return .avatar(GenuiAvatar(name: name, color: color(f.string("color"))))
    }

    private static func timeline(_ f: GenuiFields) -> GenuiBody? {
        guard let raw = f.array("items") else { return nil }
        var items: [GenuiTimeline.Item] = []
        for entry in raw {
            guard items.count < GenuiLimits.timelineItems else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let title = fields.string("title", limit: 256) else { continue }
            items.append(.init(title: title, desc: fields.string("desc"), time: fields.string("time", limit: 128)))
        }
        guard !items.isEmpty else { return nil }
        return .timeline(GenuiTimeline(items: items))
    }

    private static func steps(_ f: GenuiFields) -> GenuiBody? {
        // `items` is what models write for `steps`.
        guard let raw = f.array("steps") ?? f.array("items") else { return nil }
        var steps: [GenuiSteps.Step] = []
        for entry in raw {
            guard steps.count < GenuiLimits.steps else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let title = fields.string("title", limit: 256) else { continue }
            steps.append(.init(title: title, desc: fields.string("desc")))
        }
        guard !steps.isEmpty else { return nil }
        let current = f.int("current", 0...Double(steps.count))
        return .steps(GenuiSteps(steps: steps, current: current))
    }

    private static func breadcrumb(_ f: GenuiFields) -> GenuiBody? {
        guard let raw = f.array("items") else { return nil }
        var items = strings(raw, cap: GenuiLimits.breadcrumbItems, length: GenuiLimits.string)
        guard !items.isEmpty else { return nil }
        items = items.map { $0 }
        return .breadcrumb(GenuiBreadcrumb(items: items))
    }

    /// Plain-string lists (`breadcrumb`): a model's `{label, description}` object becomes its label.
    private static func strings(_ raw: [GenuiValue], cap: Int, length: Int) -> [String] {
        var out: [String] = []
        for entry in raw {
            guard out.count < cap else { break }
            switch entry {
            case .string(let text):
                out.append(String(text.prefix(length)))
            case .object(let object):
                let fields = GenuiFields(object)
                if let label = fields.string("label", limit: length) ?? fields.string("value", limit: length) ?? fields.string("title", limit: length) {
                    out.append(label)
                }
            default:
                continue
            }
        }
        return out
    }

    private static func icon(_ f: GenuiFields) -> GenuiBody? {
        // `icon` is what models write for `name`.
        guard let name = f.string("name", limit: GenuiLimits.iconName) ?? f.string("icon", limit: GenuiLimits.iconName) else { return nil }
        var icon = GenuiIcon(name: name)
        icon.label = f.string("label")
        icon.tone = f.choice("tone") ?? .default
        icon.size = f.int("size", GenuiLimits.iconSize)
        icon.tile = f.bool("tile") ?? false
        return .icon(icon)
    }

    private static func code(_ f: GenuiFields) -> GenuiBody? {
        // `content` and `text` are the aliases the plugin's schema maps onto `code`.
        guard let code = f.string("code", limit: GenuiLimits.code) ?? f.string("content", limit: GenuiLimits.code) ?? f.string("text", limit: GenuiLimits.code) else { return nil }
        return .code(GenuiCode(code: code, lang: f.string("lang", limit: GenuiLimits.codeLang)))
    }

    private static func json(_ f: GenuiFields) -> GenuiBody? {
        // `value` may be anything JSON; too deep a payload cannot be drawn as a tree, so the node goes.
        guard let value = f.value("value"), !Self.tooDeep(value, depth: 0, limit: GenuiLimits.jsonDepth) else { return nil }
        return .json(GenuiJSON(value: value))
    }

    private static func tooDeep(_ value: GenuiValue, depth: Int, limit: Int) -> Bool {
        if depth > limit { return true }
        switch value {
        case .array(let items): return items.contains { tooDeep($0, depth: depth + 1, limit: limit) }
        case .object(let object): return object.values.contains { tooDeep($0, depth: depth + 1, limit: limit) }
        default: return false
        }
    }

    private static func diff(_ f: GenuiFields) -> GenuiBody? {
        // `items` and `files` are what models write for `diffs`.
        guard let raw = f.array("diffs") ?? f.array("items") ?? f.array("files") else { return nil }
        var diffs: [GenuiDiff.Change] = []
        for entry in raw {
            guard diffs.count < GenuiLimits.diffs else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let path = fields.string("path", limit: GenuiLimits.diffPath),
                  let newText = fields.string("newText", limit: GenuiLimits.diffText)
            else { continue }
            let oldText: String?
            if let raw = fields.string("oldText", limit: GenuiLimits.diffText) { oldText = raw } else { oldText = nil }
            diffs.append(.init(path: path, oldText: oldText, newText: newText))
        }
        guard !diffs.isEmpty else { return nil }
        return .diff(GenuiDiff(diffs: diffs))
    }

    private static func fileTree(_ f: GenuiFields) -> GenuiBody? {
        // `nodes` is what models write for `items`.
        guard let raw = f.array("items") ?? f.array("nodes") else { return nil }
        let items = tree(raw, depthLeft: GenuiLimits.fileTreeDepth)
        guard !items.isEmpty else { return nil }
        return .fileTree(GenuiFileTree(items: items))
    }

    /// Tree rows: `label` is what models write for `name`; children nest up to six levels.
    private static func tree(_ raw: [GenuiValue], depthLeft: Int) -> [GenuiFileTree.Item] {
        var out: [GenuiFileTree.Item] = []
        for entry in raw {
            guard out.count < GenuiLimits.fileTreeItems else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let name = fields.string("name", limit: GenuiLimits.treeName) ?? fields.string("label", limit: GenuiLimits.treeName) else { continue }
            var item = GenuiFileTree.Item(name: name, type: fields.choice("type"))
            if depthLeft > 0, let children = fields.array("children") {
                item.children = tree(children, depthLeft: depthLeft - 1)
            }
            out.append(item)
        }
        return out
    }

    // MARK: Wave 3 — figures, charts, cards

    private static func blocks(_ f: GenuiFields) -> GenuiBody? {
        // `items` and `data` are what models write for `rows`.
        guard let raw = f.array("rows") ?? f.array("items") ?? f.array("data") else { return nil }
        var rows: [GenuiBlocks.Row] = []
        for entry in raw.prefix(GenuiLimits.blocksRows) {
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let rawCells = fields.array("cells") else { continue }
            var cells: [GenuiBlocks.Cell?] = []
            for cell in rawCells.prefix(GenuiLimits.blocksCells) {
                switch cell {
                case .null:
                    cells.append(nil)
                case .string(let text):
                    cells.append(GenuiBlocks.Cell(text: String(text.prefix(GenuiLimits.string))))
                case .object(let holder):
                    let cellFields = GenuiFields(holder)
                    guard let text = cellFields.string("text") else { cells.append(nil); continue }
                    cells.append(GenuiBlocks.Cell(
                        text: text,
                        tone: cellFields.choice("tone"),
                        color: Self.color(cellFields.string("color")),
                        sub: cellFields.string("sub", limit: GenuiLimits.blockCellSub)
                    ))
                default:
                    cells.append(nil)
                }
            }
            rows.append(GenuiBlocks.Row(
                // `title` is what models write for a row's label.
                label: fields.string("label", limit: GenuiLimits.blockRowLabel) ?? fields.string("title", limit: GenuiLimits.blockRowLabel),
                cells: cells,
                color: Self.color(fields.string("color")),
                variant: fields.choice("variant")
            ))
        }
        guard !rows.isEmpty else { return nil }
        return .blocks(GenuiBlocks(
            rows: rows,
            columns: f.int("columns", 1...Double(GenuiLimits.blocksCells)),
            title: f.string("title"),
            caption: f.string("caption")
        ))
    }

    private static func chart(_ f: GenuiFields) -> GenuiBody? {
        let data = chartData(f.array("data"))
        let series = chartSeries(f.array("series"))
        guard data != nil || series != nil else { return nil }
        let points = data ?? []
        let list = series
        // No drawable point at all is no chart: empty containers are dropped, as elsewhere.
        let anySeries = list?.contains { !$0.data.isEmpty } ?? false
        guard !points.isEmpty || anySeries else { return nil }
        var chart = GenuiChart(kind: f.choice("kind") ?? .bars, data: points, series: list)
        chart.horizontal = f.bool("horizontal") ?? false
        chart.stacked = f.bool("stacked") ?? false
        chart.filter = f.string("filter", limit: 64)
        chart.palette = palette(f.array("palette"))
        return .chart(chart)
    }

    /// Chart points: objects `{label, value, color?}` (never bare numbers), at most 60 per series.
    private static func chartData(_ raw: [GenuiValue]?) -> [GenuiChart.Datum]? {
        guard let raw else { return nil }
        var out: [GenuiChart.Datum] = []
        for entry in raw {
            guard out.count < GenuiLimits.chartPoints else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let label = fields.string("label", limit: GenuiLimits.chartDatumLabel),
                  let value = fields.number("value", -1e12...1e12)
            else { continue }
            out.append(GenuiChart.Datum(label: label, value: value, color: Self.color(fields.string("color"))))
        }
        return out
    }

    /// Chart series: `{label, data}` entries, at most 8 series of 60 points.
    private static func chartSeries(_ raw: [GenuiValue]?) -> [GenuiChart.Series]? {
        guard let raw else { return nil }
        var out: [GenuiChart.Series] = []
        for entry in raw {
            guard out.count < GenuiLimits.plotSeries else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let label = fields.string("label", limit: GenuiLimits.chartDatumLabel),
                  let data = chartData(fields.array("data"))
            else { continue }
            out.append(GenuiChart.Series(label: label, color: Self.color(fields.string("color")), data: data))
        }
        return out
    }

    /// An explicit chart palette: up to 12 valid colours; none valid is no palette.
    private static func palette(_ raw: [GenuiValue]?) -> [String]? {
        guard let raw else { return nil }
        var out: [String] = []
        // The plugin takes the first 12 entries, then keeps the ones that are colours.
        for entry in raw.prefix(GenuiLimits.chartPalette) {
            if let text = entry.stringValue, let valid = Self.color(text) { out.append(valid) }
        }
        return out.isEmpty ? nil : out
    }

    private static func plot(_ f: GenuiFields) -> GenuiBody? {
        guard let rawSeries = f.array("series") else { return nil }
        var series: [GenuiPlot.Series] = []
        for entry in rawSeries {
            guard series.count < GenuiLimits.plotSeries else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let expr = fields.string("expr", limit: GenuiLimits.plotExpression) else { continue }
            var params: [GenuiPlot.Param] = []
            if let rawParams = fields.array("params") {
                for entry in rawParams {
                    guard params.count < GenuiLimits.plotParams else { break }
                    guard case .object(let object) = entry else { continue }
                    let fields = GenuiFields(object)
                    guard let name = fields.string("name", limit: 64),
                          let value = fields.number("value", -1e9...1e9)
                    else { continue }
                    params.append(GenuiPlot.Param(
                        name: name,
                        value: value,
                        min: fields.number("min", -1e9...1e9),
                        max: fields.number("max", -1e9...1e9),
                        step: fields.number("step", 1e-9...1e9),
                        animateTo: fields.number("animateTo", -1e9...1e9),
                        durationMs: fields.number("durationMs", 1...120_000),
                        loop: fields.bool("loop") ?? false
                    ))
                }
            }
            series.append(GenuiPlot.Series(
                expr: expr,
                label: fields.string("label", limit: 128),
                color: Self.color(fields.string("color")),
                kind: fields.choice("kind"),
                params: params
            ))
        }
        guard !series.isEmpty else { return nil }
        return .plot(GenuiPlot(
            series: series,
            xMin: f.number("xMin", -1e6...1e6),
            xMax: f.number("xMax", -1e6...1e6),
            yMin: f.number("yMin", -1e9...1e9),
            yMax: f.number("yMax", -1e9...1e9),
            title: f.string("title")
        ))
    }

    private static func entityCard(_ f: GenuiFields) -> GenuiBody? {
        guard let name = f.string("name") else { return nil }
        var metadata: [GenuiEntityCard.Fact] = []
        if let raw = f.array("metadata") {
            for entry in raw.prefix(GenuiLimits.entityMetadata) {
                guard case .object(let object) = entry else { continue }
                let fields = GenuiFields(object)
                guard let label = fields.string("label", limit: GenuiLimits.entityLabel),
                      let value = fields.string("value")
                else { continue }
                metadata.append(GenuiEntityCard.Fact(label: label, value: value))
            }
        }
        var actions: [GenuiEntityCard.Action] = []
        if let raw = f.array("actions") {
            for entry in raw.prefix(GenuiLimits.entityActions) {
                guard case .object(let object) = entry else { continue }
                let fields = GenuiFields(object)
                guard let label = fields.string("label", limit: GenuiLimits.entityLabel),
                      let action = fields.string("action", limit: GenuiLimits.entityActionName)
                else { continue }
                actions.append(GenuiEntityCard.Action(label: label, action: action, tone: fields.choice("tone")))
            }
        }
        return .entityCard(GenuiEntityCard(
            name: name,
            // Media URLs are read whole: one past the policy's length is no URL, not a clipped one.
            image: mediaSrc(f.value("image")?.stringValue),
            imageAlt: f.string("imageAlt"),
            description: f.string("description"),
            metadata: metadata,
            href: linkTarget(f.value("href")?.stringValue),
            sourceLabel: f.string("sourceLabel", limit: GenuiLimits.entityLabel),
            actions: actions
        ))
    }

    private static func socialAuthor(_ raw: GenuiValue?) -> GenuiSocialAuthor? {
        // A bare string is a name only; `username`/`image`/`title` are model aliases for handle/avatar/headline.
        switch raw {
        case .string(let name)?:
            let trimmed = String(name.prefix(GenuiLimits.socialName))
            return GenuiSocialAuthor(name: trimmed)
        case .object(let object)?:
            let fields = GenuiFields(object)
            guard let name = fields.string("name", limit: GenuiLimits.socialName) else { return nil }
            let avatarValue: GenuiValue? = {
                if let avatar = fields.value("avatar"), avatar != .null { return avatar }
                return fields.value("image")
            }()
            let avatarRaw = avatarValue?.stringValue
            return GenuiSocialAuthor(
                name: name,
                handle: fields.string("handle", limit: GenuiLimits.socialHandle) ?? fields.string("username", limit: GenuiLimits.socialHandle),
                headline: fields.string("headline", limit: GenuiLimits.socialHeadline) ?? fields.string("title", limit: GenuiLimits.socialHeadline),
                avatar: mediaSrc(avatarRaw),
                verified: fields.bool("verified") ?? false
            )
        default:
            return nil
        }
    }

    /// Attached images: URL strings (or `{src}` records) under the media policy, at most four. Never fetched here.
    private static func socialImages(_ raw: [GenuiValue]?) -> [String] {
        guard let raw else { return [] }
        var out: [String] = []
        for entry in raw {
            guard out.count < GenuiLimits.socialImages else { break }
            let value: GenuiValue
            switch entry {
            case .object(let object):
                if let src = object["src"] { value = src } else { continue }
            default:
                value = entry
            }
            if let text = value.stringValue, let valid = mediaSrc(text) { out.append(valid) }
        }
        return out
    }

    /// `author` when it holds a value, else the `user` alias a model reaches for.
    private static func socialAuthorOf(_ f: GenuiFields) -> GenuiSocialAuthor? {
        if let author = f.value("author"), author != .null { return socialAuthor(author) }
        return socialAuthor(f.value("user"))
    }

    private static func xPost(_ f: GenuiFields) -> GenuiBody? {
        guard let author = socialAuthorOf(f) else { return nil }
        guard let rawPosts = f.array("posts") ?? f.array("tweets") ?? f.array("thread") else { return nil }
        var posts: [GenuiXPost.Post] = []
        for entry in rawPosts.prefix(GenuiLimits.xThreadPosts) {
            let object: [String: GenuiValue]
            switch entry {
            case .string(let text):
                object = ["text": .string(text)]
            case .object(let value):
                object = value
            default:
                continue
            }
            let fields = GenuiFields(object)
            guard let text = fields.string("text", limit: GenuiLimits.xPostText)
                ?? fields.string("content", limit: GenuiLimits.xPostText)
                ?? fields.string("body", limit: GenuiLimits.xPostText)
            else { continue }
            let images = socialImages(fields.array("images") ?? fields.array("media"))
            var quote: GenuiXPost.Quote?
            if let rawQuote = fields.value("quote")?.objectValue {
                let quoteFields = GenuiFields(rawQuote)
                if let quoteText = quoteFields.string("text", limit: GenuiLimits.xPostText) ?? quoteFields.string("content", limit: GenuiLimits.xPostText) {
                    quote = GenuiXPost.Quote(
                        text: quoteText,
                        name: quoteFields.string("name", limit: GenuiLimits.socialName),
                        handle: quoteFields.string("handle", limit: GenuiLimits.socialHandle)
                    )
                }
            }
            posts.append(GenuiXPost.Post(text: text, images: images, quote: quote))
        }
        guard !posts.isEmpty else { return nil }
        return .xPost(GenuiXPost(
            author: author,
            posts: posts,
            timestamp: f.string("timestamp", limit: GenuiLimits.socialTimestamp),
            limit: f.int("limit", GenuiLimits.xPostLimit)
        ))
    }

    private static func linkedInPost(_ f: GenuiFields) -> GenuiBody? {
        guard let author = socialAuthorOf(f) else { return nil }
        guard let text = f.string("text", limit: GenuiLimits.linkedInText)
            ?? f.string("content", limit: GenuiLimits.linkedInText)
            ?? f.string("body", limit: GenuiLimits.linkedInText)
        else { return nil }
        return .linkedInPost(GenuiLinkedInPost(
            author: author,
            text: text,
            images: socialImages(f.array("images") ?? f.array("media")),
            device: f.choice("device"),
            timestamp: f.string("timestamp", limit: GenuiLimits.socialTimestamp)
        ))
    }

    /// A media URL under the plugin's media policy: http(s) or a same-origin relative path, never a split scheme or
    /// a protocol-relative host. The app does not fetch it either way: the view only learns a URL is there.
    private static func mediaSrc(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let scalars = raw.unicodeScalars
        guard !scalars.contains(where: { $0.value <= 0x1f || $0.value == 0x7f }) else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 2048 else { return nil }
        let lowered = text.lowercased()
        if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") { return text }
        if let colon = text.firstIndex(of: ":"), let first = text.first, first.isASCII, first.isLetter {
            // A scheme is only rejected when the prefix looks like `scheme:` (dot/dash/plus allowed in the scheme).
            let prefix = text[..<colon]
            if prefix.dropFirst().allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) }) { return nil }
        }
        if text.hasPrefix("//") || text.hasPrefix("\\\\") || text.hasPrefix("/\\") { return nil }
        return text
    }

    /// An entity card's source link: an http(s)/mailto href, or a local file path without a scheme. Anything else
    /// is no link at all. The view draws the label, never opens it in wave 3.
    private static func linkTarget(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 2048 else { return nil }
        let lowered = text.lowercased()
        if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") { return text }
        if lowered.hasPrefix("mailto:"), text.count > 7, text.dropFirst(7).contains("@"), !text.contains(where: { $0.isWhitespace }) { return text }
        // A scheme other than a single-letter Windows drive is no file path.
        if let colon = text.firstIndex(of: ":"), let first = text.first, first.isLetter {
            let isDrive = text.index(text.startIndex, offsetBy: 1) == colon && (text.count > 2)
            if !isDrive { return nil }
        }
        let destination = text.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? text
        if destination.contains("?") { return nil }
        if destination.hasPrefix("//") || destination.hasPrefix("\\\\") { return nil }
        return text
    }

    // MARK: Rules

    /// A root that is itself a component (`{type: "callout", ...}`) instead of a block with `items`.
    private static func isComponentRoot(_ object: [String: GenuiValue]) -> Bool {
        guard let type = object["type"]?.stringValue, !type.isEmpty else { return false }
        if object["items"]?.arrayValue == nil { return true }
        return type != "genui" && !(type == "stack" && object["children"]?.arrayValue != nil)
    }

    /// The kinds that carry a `title` of their own, so a single-component root's title is not the block's.
    private static func hasOwnTitle(_ type: String) -> Bool { type == "card" || type == "callout" || type == "hero" }

    /// A node with no `type` whose fields name the one component they fit.
    private static func inferredType(_ object: [String: GenuiValue]) -> String? {
        guard object["type"] == nil else { return nil }
        var matches: [String] = []
        if object["columns"]?.arrayValue != nil, object["rows"]?.arrayValue != nil || object["data"]?.arrayValue != nil { matches.append("table") }
        if object["pairs"]?.arrayValue != nil { matches.append("keyvalue") }
        return matches.count == 1 ? matches[0] : nil
    }

    /// A colour the block may paint with: a hex literal or a short rgb()/rgba() (nothing else reaches a view).
    private static func color(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard text.count <= 64 else { return nil }
        if text.hasPrefix("#") {
            let digits = text.dropFirst()
            let valid = digits.count == 3 || digits.count == 4 || digits.count == 6 || digits.count == 8
            return valid && digits.allSatisfy(\.isHexDigit) ? text : nil
        }
        for prefix in ["rgb(", "rgba(", "hsl(", "hsla("] where text.hasPrefix(prefix) && text.hasSuffix(")") && text.count <= 66 {
            return text
        }
        return nil
    }
}

/// A text value out of a keyvalue's array pair: numbers print as the model wrote them.
private func stringOf(cell value: GenuiValue) -> String {
    switch value {
    case .number(let number): return GenuiTable.format(number)
    case .bool(let on): return on ? "true" : "false"
    case .string(let text): return String(text.prefix(GenuiLimits.string))
    default: return ""
    }
}

// MARK: - Fences

/// A ```dsh-ui code block in an answer, as the app reads it.
public enum GenuiFence {
    /// What a fence's body is right now.
    public enum Parsed: Sendable, Equatable {
        case spec(GenuiSpec)
        /// Nothing written yet.
        case empty
        /// JSON that is not closed yet: the answer is still being written, so the code shows quietly.
        case writing
        /// A finished block that cannot be read: the code stays and this says why.
        case invalid(String)
    }

    /// Whether a fence's language marks a genui block. Trailing punctuation and case are absorbed, as the plugin's
    /// `normalizeFenceLanguage` does (`dsh-ui>`, `DSH-UI`), while `dsh-ui-something` stays another language.
    public static func isGenui(language: String) -> Bool {
        var text = language.trimmingCharacters(in: .whitespaces).lowercased()
        while let last = text.last, ">`\"'.,;:)]】」』".contains(last) { text.removeLast() }
        return text == "dsh-ui"
    }

    /// Reads a fence's body: the spec, or why there is none yet.
    public static func parse(_ raw: String) -> Parsed {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }
        switch balance(text) {
        case .malformed: return .invalid("This block's JSON has a bracket that doesn't match, so it is shown as code.")
        case .unclosed: return .writing
        case .complete: break
        }
        guard let value = decode(text) else {
            return .invalid("This block isn't valid JSON, so it is shown as code.")
        }
        var root = value
        // The model escaped the whole block into a string: read it once more, and only once.
        if case .string(let inner) = value, let decoded = decode(inner) { root = decoded }
        var reader = GenuiReader()
        switch reader.spec(root) {
        case .success(let spec): return .spec(spec)
        case .failure(let failure): return .invalid(failure.message)
        }
    }

    private static func decode(_ text: String) -> GenuiValue? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(GenuiValue.self, from: data)
    }

    private enum Balance { case complete, unclosed, malformed }

    /// Whether the JSON's brackets and strings close, ignoring what is between them.
    private static func balance(_ text: String) -> Balance {
        var open: [Character] = []
        var inString = false
        var escaped = false
        for character in text {
            if inString {
                if escaped { escaped = false }
                else if character == "\\" { escaped = true }
                else if character == "\"" { inString = false }
                continue
            }
            switch character {
            case "\"": inString = true
            case "{": open.append("}")
            case "[": open.append("]")
            case "}", "]":
                if open.popLast() != character { return .malformed }
            default: break
            }
        }
        return inString || !open.isEmpty ? .unclosed : .complete
    }
}
