// Generative UI: the `dsh-ui` blocks Pi Roam's genui plugin puts in an answer, read into the kinds this app draws
// itself. The schema, the field aliases, the repair and the limits follow the plugin's own (`schema.ts`, `limits.ts`,
// `guard.ts`, `fence-repair.ts`), with one difference: a component whose type the app has no view for yet is named in
// place where the web renderer would only show nothing; components the plugin's repair drops are dropped here too,
// and a block with no drawable component left falls back to its code with a note.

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
    /// A block is model output: its raw body is checked before JSON decoding so a pathological fence cannot stall a
    /// view's body evaluation. The plugin's own node/string budgets sit below this; these only stop the decode.
    static let rawBytes = 262_144
    static let rawTypeMarkers = 1_000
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
    // Wave 4: interactions, forms and computed fields.
    public static let maxOptions = 50
    public static let choicesItems = 8
    public static let tabs = 12
    public static let accordionItems = 24
    public static let editorChars = 12_000
    public static let maxCopyPreview = 2000
    public static let maxCopyPreviewLines = 30
    public static let computedFields = 50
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
    public func holds(in state: [String: GenuiValue]?, hidden: Set<String> = []) -> Bool {
        guard let state else { return true }
        let actual: GenuiValue? = hidden.contains(field) ? nil : state[field]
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
    /// `computed` fields the block declares: safe-math expressions evaluated from its fields.
    public var computed: [GenuiComputed] = []
    /// The raw items before decoding, kept only when computed templates must be resolved per field state.
    public var rawNodes: [GenuiValue]?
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
    // Wave 4: the interaction family.
    case button(GenuiButton)
    case choices(GenuiChoices)
    case input(GenuiInput)
    case textarea(GenuiTextarea)
    case editor(GenuiEditor)
    case select(GenuiSelect)
    case segmentedControl(GenuiSegmentedControl)
    case datePicker(GenuiDatePicker)
    case slider(GenuiSlider)
    case checkbox(GenuiCheckbox)
    case radio(GenuiRadio)
    case submit(GenuiSubmit)
    case tabs(GenuiTabs)
    case accordion(GenuiAccordion)
    case popover(GenuiPopover)
    case copy(GenuiCopy)
    case link(GenuiLink)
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
        /// A `{$computed: "id"}` reference: kept in its column as a placeholder until computed fields are drawn.
        case computed(String)
        /// A resolved computed cell: its numeric value for sums and sorting, its formatted text for display.
        case computedValue(Double, String)

        var text: String {
            switch self {
            case .text(let text): return text
            case .number(let number): return GenuiTable.format(number)
            case .computed: return "—"
            case .computedValue(_, let formatted): return formatted
            }
        }

        /// The cell read as a number for ordering, the way the web reads `-4.1%`, `1,204` and `2.4k`.
        var sortable: Double? {
            switch self {
            case .number(let number): return number
            case .computed: return nil
            case .computedValue(let value, _): return value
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

    /// The footer only exists when `total` is set and at least one column adds up.
    public var hasTotals: Bool { total && numericColumns.contains(true) }

    /// A total formatted as the web's `toLocaleString('en-US')`: whole numbers with thousands separators, others to
    /// two places.
    public static func formatTotal(_ number: Double) -> String {
        if number == number.rounded() && abs(number) < 1e15 { return grouped(Int(number)) }
        return String((number * 100).rounded() / 100)
    }

    private static func grouped(_ value: Int) -> String {
        let digits = String(abs(value))
        var out = ""
        for (index, character) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 { out.append(",") }
            out.append(character)
        }
        return (value < 0 ? "-" : "") + out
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
struct GenuiFields {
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
            // Up to 12 entries; strings and numbers are kept, the rest are filtered out (as the plugin's repair does).
            guard !entries.isEmpty, entries.count <= 12 else { target = nil; break }
            var scalars: [GenuiValue] = []
            for entry in entries {
                switch entry {
                case .string(let text):
                    let clipped = String(text.prefix(120))
                    if !clipped.isEmpty { scalars.append(.string(clipped)) }
                case .number(let number):
                    scalars.append(.number(number))
                default:
                    break
                }
            }
            target = scalars.isEmpty ? nil : .array(scalars)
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
    /// Components a declared item named but whose own fields could not be read.
    private var dropped = 0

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
        spec.computed = GenuiInteractionReader.computed(fields)
        if !spec.computed.isEmpty { spec.rawNodes = rawItems }
        // Every declared component failed to read: the web falls back to the code with a diagnostic, not a blank.
        if spec.items.isEmpty, dropped > 0 {
            return .failure(GenuiFailure(message: "This block has no components the app can draw, so it is shown as code."))
        }
        return .success(spec)
    }

    /// A node's children, within the budget.
    private mutating func nodes(_ values: [GenuiValue], depth: Int) -> [GenuiNode] {
        var out: [GenuiNode] = []
        for value in values {
            if let node = node(value, depth: depth) {
                out.append(node)
            } else {
                dropped += 1
            }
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
        case "button": body = GenuiInteractionReader.button(fields)
        case "choices": body = GenuiInteractionReader.choices(fields)
        case "input": body = GenuiInteractionReader.input(fields)
        case "textarea": body = GenuiInteractionReader.textarea(fields)
        case "editor": body = GenuiInteractionReader.editor(fields)
        case "select": body = GenuiInteractionReader.select(fields)
        case "segmented-control": body = GenuiInteractionReader.segmentedControl(fields)
        case "date-picker": body = GenuiInteractionReader.datePicker(fields)
        case "slider": body = GenuiInteractionReader.slider(fields)
        case "checkbox": body = GenuiInteractionReader.checkbox(fields)
        case "radio": body = GenuiInteractionReader.radio(fields)
        case "submit": body = GenuiInteractionReader.submit(fields)
        case "tabs": body = tabs(fields, depth: depth)
        case "accordion": body = accordion(fields, depth: depth)
        case "popover": body = GenuiInteractionReader.popover(fields)
        case "copy": body = GenuiInteractionReader.copy(fields)
        case "link": body = GenuiInteractionReader.link(fields)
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

    /// `tabs`: up to twelve, each label and its children (a `content` single node or array is adopted as `items`).
    private mutating func tabs(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let raw = f.array("tabs") else { return nil }
        var tabs: [GenuiTabs.Tab] = []
        for entry in raw {
            guard tabs.count < GenuiLimits.tabs else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let label = fields.string("label", limit: 128) else { continue }
            let rawItems: [GenuiValue]
            if case .array(let items)? = fields.value("items") {
                rawItems = items
            } else if case .array(let items)? = fields.value("content") {
                rawItems = items
            } else if let content = fields.value("content"), content != .null {
                rawItems = [content]
            } else if let items = fields.value("items"), items != .null {
                rawItems = [items]
            } else {
                rawItems = []
            }
            tabs.append(GenuiTabs.Tab(label: label, items: nodes(rawItems, depth: depth + 1)))
        }
        guard !tabs.isEmpty else { return nil }
        return .tabs(GenuiTabs(tabs: tabs))
    }

    /// `accordion`: up to 24 sections, each a title and its children.
    private mutating func accordion(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let raw = f.array("items") else { return nil }
        var items: [GenuiAccordion.Item] = []
        for entry in raw {
            guard items.count < GenuiLimits.accordionItems else { break }
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let title = fields.string("title", limit: 256) else { continue }
            let rawItems = fields.array("items") ?? []
            items.append(GenuiAccordion.Item(title: title, items: nodes(rawItems, depth: depth + 1)))
        }
        guard !items.isEmpty else { return nil }
        return .accordion(GenuiAccordion(items: items))
    }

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

    // An empty container is still a component the plugin's repair keeps (and validation accepts). Its children, not
    // the container, are what drops.
    private mutating func row(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let items = f.array("items") else { return nil }
        var row = GenuiRow(items: nodes(items, depth: depth + 1))
        row.wrap = f.bool("wrap") ?? false
        row.spacer = f.bool("spacer") ?? false
        row.justify = f.choice("justify")
        return .row(row)
    }

    private mutating func col(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let items = f.array("items") else { return nil }
        return .col(GenuiCol(items: nodes(items, depth: depth + 1), gap: f.number("gap", 0...GenuiLimits.gap), width: f.number("width", 1...100)))
    }

    private mutating func grid(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let items = f.array("items") else { return nil }
        let cols = f.int("cols", 1...Double(GenuiLimits.gridColumns)) ?? f.int("columns", 1...Double(GenuiLimits.gridColumns)) ?? 1
        return .grid(GenuiGrid(cols: cols, items: nodes(items, depth: depth + 1)))
    }

    private mutating func card(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        // The schema requires an items array; content and body are its aliases. An empty one is kept.
        guard let items = f.array("items") ?? f.array("content") ?? f.array("body") else { return nil }
        var card = GenuiCard(items: nodes(items, depth: depth + 1))
        card.title = f.string("title") ?? f.string("label")
        card.eyebrow = f.string("eyebrow", limit: GenuiLimits.eyebrow)
        card.tone = f.choice("tone")
        card.accent = Self.color(f.string("accent"))
        card.flat = f.bool("flat") ?? false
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
        // The plugin only treats an items list as a stat group when the node itself has neither label nor value.
        guard f.value("label") == nil, f.value("value") == nil, let items = f.array("items"), !items.isEmpty else { return nil }
        var stats: [GenuiNode] = []
        for entry in items {
            if case .object(let object) = entry, object["type"]?.stringValue != nil {
                if let node = node(entry, depth: depth + 1) { stats.append(node) }
                continue
            }
            guard let object = entry.objectValue else { continue }
            let fields = GenuiFields(object)
            guard let label = fields.string("label") ?? fields.string("name"), let value = fields.string("value", limit: 128) else { continue }
            var stat = GenuiStat(label: label, value: value)
            stat.delta = fields.string("delta", limit: 64)
            stat.spark = Self.spark(fields.value("spark"))
            stat.hero = (fields.string("size", limit: 16) ?? "") == "hero"
            stats.append(GenuiNode(body: .stat(stat)))
        }
        return stats.isEmpty ? nil : .row(GenuiRow(items: stats))
    }

    /// A spark is at least two points and at most 60, each read as a number the way JavaScript's Number() does
    /// (the plugin's sparkValues): booleans are 1/0, an empty string is 0, anything unreadable rejects the series.
    private static func spark(_ value: GenuiValue?) -> [Double]? {
        guard case .array(let items)? = value, items.count >= 2 else { return nil }
        var numbers: [Double] = []
        for item in items.prefix(GenuiLimits.sparkPoints) {
            let number: Double
            switch item {
            case .number(let n): number = n
            case .string(let text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty { number = 0 }
                else if let parsed = Double(trimmed) { number = parsed }
                else { return nil }
            case .bool(let on): number = on ? 1 : 0
            case .null: number = 0
            default: return nil
            }
            guard number.isFinite else { return nil }
            numbers.append(number)
        }
        return numbers.count >= 2 ? numbers : nil
    }

    private mutating func list(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        guard let raw = f.array("items") else { return nil }
        var items: [GenuiList.Item] = []
        for entry in raw {
            guard items.count < GenuiLimits.listItems else { break }
            switch entry {
            case .string(let text):
                items.append(.text(String(text.prefix(GenuiLimits.string))))
            case .array(let cells):
                // A one-string array is the list's plain-point spelling (the plugin's normalize unwraps it).
                if cells.count == 1, case .string(let text) = cells[0] {
                    items.append(.text(String(text.prefix(GenuiLimits.string))))
                }
            case .object(let object):
                if object["type"]?.stringValue != nil || Self.inferredType(object) != nil {
                    if let node = node(entry, depth: depth + 1) { items.append(.node(node)) }
                } else {
                    let fields = GenuiFields(object)
                    // label and name alias the title; description, content, text, body and detail alias the
                    // description; a desc with no title becomes the title, as the plugin's normalize does.
                    let title = fields.string("title") ?? fields.string("label") ?? fields.string("name")
                    var desc = fields.string("desc")
                    if desc == nil {
                        for key in ["description", "content", "text", "body", "detail"] {
                            if let value = fields.string(key) { desc = value; break }
                        }
                    }
                    if let title {
                        items.append(.entry(title: title, desc: desc))
                    } else if let desc {
                        items.append(.entry(title: desc, desc: nil))
                    }
                }
            default:
                continue
            }
        }
        return .list(GenuiList(items: items, filter: f.string("filter", limit: 64)))
    }

    private mutating func table(_ f: GenuiFields, depth: Int) -> GenuiBody? {
        // headers and data are what models write for columns and rows.
        let declaredColumns = f.array("columns") ?? f.array("headers")
        guard let rawRows = f.array("rows") ?? f.array("data") ?? f.array("items") else { return nil }
        let columnsSpecified = !(declaredColumns?.isEmpty ?? true)
        var columns = Self.columns(declaredColumns)
        var keys = columnsSpecified ? Self.columnKeys(declaredColumns) : []
        if let first = rawRows.first?.objectValue, keys.isEmpty { keys = first.keys.sorted() }
        var rows: [[GenuiTable.Cell]] = []
        for entry in rawRows {
            guard rows.count < GenuiLimits.tableRows else { break }
            switch entry {
            case .array(let cells):
                let converted = Self.cells(cells)
                if !converted.isEmpty { rows.append(converted) }
            case .object(let object):
                guard !keys.isEmpty else { continue }
                let converted = keys.prefix(GenuiLimits.tableColumns).map { Self.cell(object[$0]) }
                if !converted.isEmpty { rows.append(converted) }
            default:
                continue
            }
        }
        // No columns declared (or an empty list): the first row is the header, as the plugin derives it.
        if !columnsSpecified, let first = rawRows.first?.arrayValue, !first.isEmpty {
            let header = first.prefix(GenuiLimits.tableColumns).map { Self.cell($0).text.trimmingCharacters(in: .whitespaces) }
            let body = rows.dropFirst()
            if rows.count <= 1 || body.allSatisfy({ $0.count == header.count }) {
                columns = header.map { String($0.prefix(GenuiLimits.tableHeader)) }
                if !rows.isEmpty { rows.removeFirst() }
            } else {
                columns = header.indices.map { "列\($0 + 1)" }
            }
        }
        // A table needs its columns array, even an empty one declared; without columns it cannot be drawn.
        guard !columns.isEmpty || declaredColumns != nil else { return nil }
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

    /// Column headers: a string as written, an object by the plugin's header priority (title, label, key,
    /// dataIndex, name), or the object's JSON when none of those names is a non-empty string.
    private static func columns(_ raw: [GenuiValue]?) -> [String] {
        guard let raw else { return [] }
        var out: [String] = []
        for entry in raw {
            guard out.count < GenuiLimits.tableColumns else { break }
            switch entry {
            case .string(let text):
                out.append(String(text.prefix(GenuiLimits.tableHeader)))
            case .object(let object):
                let header = columnHeaderText(object)
                out.append(String(header.prefix(GenuiLimits.tableHeader)))
            default:
                continue
            }
        }
        return out
    }

    private static func columnHeaderText(_ object: [String: GenuiValue]) -> String {
        for key in ["title", "label", "key", "dataIndex", "name"] {
            if let text = object[key]?.stringValue, !text.isEmpty { return text }
        }
        return genuiJSON(.object(object))
    }

    /// The record keys object rows read by: the plugin's columnKeyOf priority (key, dataIndex, title, label, name).
    private static func columnKeys(_ raw: [GenuiValue]?) -> [String] {
        var out: [String] = []
        for entry in raw ?? [] {
            guard out.count < GenuiLimits.tableColumns, case .object(let object) = entry else { continue }
            for key in ["key", "dataIndex", "title", "label", "name"] {
                if let text = object[key]?.stringValue, !text.isEmpty {
                    out.append(text)
                    break
                }
            }
        }
        return out
    }

    /// A row of array cells, positions kept: an unreadable or null cell is an empty cell, never a dropped one.
    private static func cells(_ raw: [GenuiValue]) -> [GenuiTable.Cell] {
        raw.prefix(GenuiLimits.tableColumns).map { cell($0) }
    }

    /// One cell, read as the plugin's cellText does: strings and finite numbers stay, a computed reference keeps its
    /// slot as a placeholder, null/missing is empty, anything else is its JSON text.
    private static func cell(_ value: GenuiValue?) -> GenuiTable.Cell {
        switch value {
        case .string(let text)?:
            return .text(String(text.prefix(GenuiLimits.tableCell)))
        case .number(let number)?:
            return number.isFinite ? .number(number) : .text("")
        case .bool(let on)?:
            return .text(on ? "true" : "false")
        case .object(let object)?:
            if object.count == 1, let id = object["$computed"]?.stringValue, isComputedName(id) {
                return .computed(id)
            }
            if case .bool(true)? = object["$computedCell"],
               case .number(let number)? = object["value"], number.isFinite,
               let formatted = object["formatted"]?.stringValue {
                return .computedValue(number, String(formatted.prefix(GenuiLimits.tableCell)))
            }
            return .text(String(genuiJSON(.object(object)).prefix(GenuiLimits.tableCell)))
        case .array?:
            return .text(String(genuiJSON(value!).prefix(GenuiLimits.tableCell)))
        case nil, .null?:
            return .text("")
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
        // Key-value pairs written as cell arrays are normalized to records first (only when every entry is an array,
        // as the plugin's normalize does). Records then validate strictly: a non-string value fails the node.
        let normalized: [GenuiValue]
        if !raw.isEmpty, raw.allSatisfy({ $0.arrayValue != nil }) {
            normalized = raw.map { entry in
                let cells = entry.arrayValue ?? []
                return .object(["key": cells.first ?? .string(""), "value": cells.count > 1 ? cells[1] : .string("")])
            }
        } else {
            normalized = raw
        }
        var pairs: [GenuiKeyValue.Pair] = []
        for entry in normalized {
            guard pairs.count < GenuiLimits.keyValuePairs else { break }
            guard case .object(let object) = entry else { return nil }
            let fields = GenuiFields(object)
            // label is what models write for key.
            guard let key = fields.string("key", limit: GenuiLimits.keyValueKey) ?? fields.string("label", limit: GenuiLimits.keyValueKey),
                  let value = fields.string("value")
            else { return nil }
            pairs.append(.init(key: key, value: value))
        }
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

    /// A colour the block may paint with: exactly what the one parser can read (`GenuiColor`), so an accent that
    /// passes here is also drawn.
    private static func color(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard text.count <= 64, GenuiColor.parse(text) != nil else { return nil }
        return text
    }
}

/// The one colour parser behind both the decoder's validation and the view's paint: `#RGB`, `#RGBA`, `#RRGGBB`,
/// `#RRGGBBAA`, and short `rgb()`/`rgba()`/`hsl()`/`hsla()` literals.
public struct GenuiColor: Sendable, Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public static func parse(_ raw: String) -> GenuiColor? {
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

    private static func hex(_ digits: String) -> GenuiColor? {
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
        return GenuiColor(red: r, green: g, blue: b, alpha: a)
    }

    private static func components(_ inner: String, hsl: Bool) -> GenuiColor? {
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
        return GenuiColor(red: r / 255, green: g / 255, blue: b / 255, alpha: alpha)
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

    private static func hslToRGB(_ hue: Double, _ saturation: Double, _ lightness: Double, _ alpha: Double) -> GenuiColor {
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
        return GenuiColor(red: r + m, green: g + m, blue: b + m, alpha: alpha)
    }
}

/// A value as compact JSON text, for table object columns, unreadable cells, and the plugin's fallback headers.
private func genuiJSON(_ value: GenuiValue) -> String {
    switch value {
    case .string(let text):
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 { out += String(format: "\\u%04x", scalar.value) }
                else { out.unicodeScalars.append(scalar) }
            }
        }
        return out + "\""
    case .number(let number):
        if number == number.rounded() && abs(number) < 1e15 { return String(Int(number)) }
        return String(number)
    case .bool(let on):
        return on ? "true" : "false"
    case .null:
        return "null"
    case .array(let items):
        return "[" + items.map(genuiJSON).joined(separator: ",") + "]"
    case .object(let object):
        return "{" + object.keys.sorted().map { genuiJSON(.string($0)) + ":" + genuiJSON(object[$0]!) }.joined(separator: ",") + "}"
    }
}

/// Whether a `$computed` reference names a field: the plugin's field-name pattern.
private func isComputedName(_ name: String) -> Bool {
    let scalars = Array(name.unicodeScalars)
    guard (1...64).contains(scalars.count) else { return false }
    func letter(_ scalar: Unicode.Scalar) -> Bool {
        (scalar.value >= 65 && scalar.value <= 90) || (scalar.value >= 97 && scalar.value <= 122) || scalar.value == 95
    }
    func digit(_ scalar: Unicode.Scalar) -> Bool { scalar.value >= 48 && scalar.value <= 57 }
    guard letter(scalars[0]) else { return false }
    return scalars.dropFirst().allSatisfy { letter($0) || digit($0) }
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

    /// Reads a fence's body: the spec, or why there is none yet. A still-growing body (settled false) only accepts
    /// tier-1 repairs that make the whole body parse; a settled body also gets the plugin's tier-2 completion
    /// (missing closing quote/brackets, mismatched closers) and flags trailing text after the JSON root.
    public static func parse(_ raw: String, settled: Bool = false) -> Parsed {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }
        // Cheap guards before JSON decoding: a block is model output and the view body must not stall on it.
        guard text.utf8.count <= GenuiLimits.rawBytes, typeMarkerCount(text) <= GenuiLimits.rawTypeMarkers else {
            return .invalid("This block is too large to draw, so it is shown as code.")
        }
        if let value = decode(text) { return read(value) }
        let characters = Array(text)
        if let repaired = repairFence(characters, complete: false), let value = decode(repaired.text) {
            return read(value)
        }
        if !settled {
            switch balance(text) {
            case .malformed: return .invalid("This block's JSON has a bracket that doesn't match, so it is shown as code.")
            case .unclosed: return .writing
            case .complete: return .invalid("This block isn't valid JSON, so it is shown as code.")
            }
        }
        if let completed = repairFence(characters, complete: true) {
            if let unconsumed = completed.unconsumed, !unconsumed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .invalid("This block has text after its JSON, so it is shown as code.")
            }
            if let value = decode(completed.text) { return read(value) }
        }
        switch balance(text) {
        case .malformed: return .invalid("This block's JSON has a bracket that doesn't match, so it is shown as code.")
        default: return .invalid("This block isn't valid JSON, so it is shown as code.")
        }
    }

    private static func read(_ value: GenuiValue) -> Parsed {
        var root = value
        // The model escaped the whole block into a string: read it once more, and only once.
        if case .string(let inner) = value, let decoded = decode(inner) { root = decoded }
        var reader = GenuiReader()
        switch reader.spec(root) {
        case .success(let spec): return .spec(spec)
        case .failure(let failure): return .invalid(failure.message)
        }
    }

    /// Counts the JSON member name "type" cheaply, stopping at the cap: a block over the node budget is refused
    /// before its whole JSON tree is built.
    private static func typeMarkerCount(_ text: String) -> Int {
        let needle = Array("\"type\"".utf16)
        let haystack = Array(text.utf16)
        guard haystack.count >= needle.count else { return 0 }
        var count = 0
        var index = 0
        while index + needle.count <= haystack.count {
            var matched = true
            for offset in 0..<needle.count where haystack[index + offset] != needle[offset] {
                matched = false
                break
            }
            if matched {
                count += 1
                if count > GenuiLimits.rawTypeMarkers { return count }
                index += needle.count
            } else {
                index += 1
            }
        }
        return count
    }

    // MARK: Fence repair (the plugin's fence-repair.ts, tier-1 and tier-2)

    private struct FenceRepair {
        let text: String
        let repairs: Int
        let unconsumed: String?
    }

    private enum Expecting { case key, colon, value, comma }

    private struct Scope {
        let closer: Character
        var expecting: Expecting
    }

    private struct Scan {
        var text: [Character]
        var repairs: Int
        var rootEnd: Int
        var rawRootEnd: Int
        var unfinishedString: Bool
        var invalidValue: Bool
        var choices: [Int]
    }

    private static func isSpace(_ character: Character?) -> Bool {
        guard let character else { return false }
        return character == " " || character == "\t" || character == "\n" || character == "\r"
    }

    private static func structure(_ character: Character) -> Character {
        switch character {
        case "：": return ":"
        case "，", "、", "；": return ","
        default: return character
        }
    }

    private static func invalidEscape(_ raw: [Character], _ slash: Int) -> Bool {
        let next = slash + 1 < raw.count ? raw[slash + 1] : nil
        guard let next else { return false }
        if next == "u" {
            guard slash + 5 < raw.count else { return true }
            for offset in 2...5 where !raw[slash + offset].isHexDigit { return true }
            return false
        }
        return !"\"\\/bfnrt".contains(next)
    }

    private static func isValidToken(_ token: String) -> Bool {
        if token == "true" || token == "false" || token == "null" { return true }
        guard let first = token.first else { return false }
        if first != "-" && !first.isNumber { return false }
        return Double(token) != nil
    }

    private static func quoteCanClose(_ raw: [Character], _ index: Int, key: Bool, scopes: [Scope], complete: Bool) -> Bool {
        let limit = min(raw.count, index + 4096)
        var cursor = index + 1
        func skipSpace() { while cursor < limit, isSpace(raw[cursor]) { cursor += 1 } }
        skipSpace()
        if cursor >= limit { return true }
        if key {
            let next = structure(raw[cursor])
            let scope = scopes.last
            return next == ":" || (scope?.closer == "}" && next == "}")
        }
        var scopeIndex = scopes.count - 1
        if structure(raw[cursor]) == ":" { return false }
        while cursor < limit, raw[cursor] == "}" || raw[cursor] == "]" {
            guard scopeIndex >= 0, scopeIndex < scopes.count else { return false }
            let scope = scopes[scopeIndex]
            if raw[cursor] == scope.closer { scopeIndex -= 1 }
            else if !complete { return false }
            cursor += 1
            skipSpace()
            if cursor >= limit { return true }
            if scopeIndex < 0 { return complete }
        }
        guard cursor < raw.count else { return false }
        if structure(raw[cursor]) != "," { return false }
        guard scopeIndex >= 0, scopeIndex < scopes.count else { return false }
        let scope = scopes[scopeIndex]
        cursor += 1
        skipSpace()
        if cursor >= limit { return true }
        if raw[cursor] == scope.closer { return true }
        if scope.closer == "]" { return "[{\"tfn-0123456789".contains(raw[cursor]) }
        if raw[cursor] != "\"" { return false }
        cursor += 1
        while cursor < limit {
            if raw[cursor] == "\\" { cursor += 2; continue }
            if raw[cursor] == "\"" {
                cursor += 1
                skipSpace()
                return cursor >= limit || structure(raw[cursor]) == ":"
            }
            if (raw[cursor].asciiValue ?? 0) < 0x20 { return false }
            cursor += 1
        }
        return true
    }

    private static func scanCandidate(_ raw: [Character], complete: Bool, forced: Set<Int>) -> Scan {
        var out: [Character] = []
        out.reserveCapacity(raw.count + 16)
        var scopes: [Scope] = []
        var inString = false
        var key = false
        var interiorQuote = false
        var escaped = false
        var repairs = 0
        var rootEnd = 0
        var rawRootEnd = 0
        var invalidValue = false
        var choices: [Int] = []
        func finishValue() {
            if !scopes.isEmpty { scopes[scopes.count - 1].expecting = .comma }
        }

        var i = 0
        while i < raw.count {
            var ch = raw[i]
            if escaped {
                if inString && ch == "\"" { interiorQuote = true }
                out.append(ch)
                escaped = false
                i += 1
                continue
            }
            if inString {
                if ch == "\\" {
                    if invalidEscape(raw, i) { out.append("\\"); repairs += 1 }
                    out.append(ch)
                    escaped = true
                    i += 1
                    continue
                }
                if ch != "\"" {
                    out.append(ch)
                    i += 1
                    continue
                }
                var next = i + 1
                while next < raw.count, isSpace(raw[next]) { next += 1 }
                let nextChar: Character? = next < raw.count ? raw[next] : nil
                let inDelims = nextChar.map { ",}]:".contains($0) } ?? false
                let arrayComma = scopes.last?.closer == "]" && nextChar == ","
                let ordinaryEnd = !key && ((!interiorQuote && inDelims) || arrayComma)
                if !forced.contains(i) && (ordinaryEnd || quoteCanClose(raw, i, key: key, scopes: scopes, complete: complete)) {
                    inString = false
                    out.append(ch)
                    if key {
                        if !scopes.isEmpty { scopes[scopes.count - 1].expecting = .colon }
                    } else {
                        finishValue()
                        if !scopes.isEmpty && interiorQuote {
                            if choices.count == 32 { choices.removeFirst() }
                            choices.append(i)
                        }
                    }
                } else {
                    out.append("\\")
                    out.append("\"")
                    interiorQuote = true
                    repairs += 1
                }
                i += 1
                continue
            }
            let structural = structure(ch)
            if structural != ch { ch = structural; repairs += 1 }
            if ch == "\"" {
                key = scopes.last?.expecting == .key
                interiorQuote = false
                inString = true
                out.append(ch)
                i += 1
                continue
            }
            if ch == "{" || ch == "[" {
                finishValue()
                scopes.append(Scope(closer: ch == "{" ? "}" : "]", expecting: ch == "{" ? .key : .value))
                out.append(ch)
                i += 1
                continue
            }
            if ch == "}" || ch == "]" {
                if scopes.last?.closer == ch {
                    scopes.removeLast()
                    out.append(ch)
                    if scopes.isEmpty && rootEnd == 0 {
                        rootEnd = out.count
                        rawRootEnd = i + 1
                    }
                } else if complete {
                    repairs += 1
                } else {
                    out.append(ch)
                }
                i += 1
                continue
            }
            if ch == "," {
                var j = i + 1
                while j < raw.count, isSpace(raw[j]) { j += 1 }
                if j == raw.count || raw[j] == "}" || raw[j] == "]" {
                    repairs += 1
                    i += 1
                    continue
                }
                if let last = scopes.last { scopes[scopes.count - 1].expecting = last.closer == "}" ? .key : .value }
                out.append(ch)
                i += 1
                continue
            }
            if ch == ":" {
                if !scopes.isEmpty { scopes[scopes.count - 1].expecting = .value }
                out.append(ch)
                i += 1
                continue
            }
            if !isSpace(ch) && scopes.last?.expecting == .value {
                // Invalid bare values stay invalid: never let a finished string swallow a broken token.
                var j = i + 1
                while j < raw.count, !isSpace(raw[j]), !"{}[],:\"".contains(structure(raw[j])) { j += 1 }
                let token = String(raw[i..<j])
                if !isValidToken(token) { invalidValue = true }
                finishValue()
                out.append(contentsOf: token)
                i = j
                continue
            }
            out.append(ch)
            i += 1
        }
        let unfinishedString = inString
        if complete {
            if inString { out.append("\""); repairs += 1 }
            while let scope = scopes.popLast() { out.append(scope.closer); repairs += 1 }
        }
        return Scan(text: out, repairs: repairs, rootEnd: rootEnd, rawRootEnd: rawRootEnd, unfinishedString: unfinishedString, invalidValue: invalidValue, choices: choices)
    }

    /// An already-valid object/array prefix followed by something else, as the plugin's originalJsonPrefix finds it.
    private static func originalJSONPrefix(_ raw: [Character]) -> (text: String, rawEnd: Int)? {
        var scopes: [Character] = []
        var inString = false
        var escaped = false
        var started = false
        for index in 0..<raw.count {
            let ch = raw[index]
            if escaped { escaped = false; continue }
            if inString {
                if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
                continue
            }
            if !started {
                if isSpace(ch) { continue }
                if ch != "{" && ch != "[" { return nil }
                started = true
            }
            if ch == "\"" { inString = true; continue }
            if ch == "{" || ch == "[" { scopes.append(ch == "{" ? "}" : "]") }
            else if ch == "}" || ch == "]" {
                if scopes.popLast() != ch { return nil }
                if scopes.isEmpty {
                    let text = String(raw[0...index]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if decode(text) != nil { return (text, index + 1) }
                    return nil
                }
            }
        }
        return nil
    }

    private static func repairFence(_ raw: [Character], complete: Bool) -> FenceRepair? {
        if let original = originalJSONPrefix(raw) {
            guard complete else { return nil }
            let tail = original.rawEnd < raw.count ? String(raw[original.rawEnd...]) : ""
            let unconsumed = tail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : tail
            return FenceRepair(text: original.text, repairs: 1, unconsumed: unconsumed)
        }
        var pending: [[Int]] = [[]]
        var prefix: (text: String, repairs: Int, rawEnd: Int)?
        var attempts = 0
        while attempts < 32, !pending.isEmpty {
            attempts += 1
            let forced = pending.removeLast()
            let scanned = scanCandidate(raw, complete: complete, forced: Set(forced))
            let text = String(scanned.text)
            if scanned.repairs > 0, !(!forced.isEmpty && scanned.unfinishedString), decode(text) != nil {
                return FenceRepair(text: text, repairs: scanned.repairs, unconsumed: nil)
            }
            if complete, scanned.rootEnd > 0, prefix == nil || scanned.rawRootEnd > prefix!.rawEnd {
                let prefixText = String(scanned.text[0..<scanned.rootEnd])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if decode(prefixText) != nil {
                    prefix = (prefixText, scanned.repairs + 1, scanned.rawRootEnd)
                }
            }
            if scanned.invalidValue { continue }
            let last = forced.last ?? -1
            for quote in scanned.choices where quote > last {
                pending.append(forced + [quote])
            }
            if pending.count > 32 { pending.removeFirst(pending.count - 32) }
        }
        if complete, let prefix {
            let remainder = prefix.rawEnd < raw.count ? String(raw[prefix.rawEnd...]) : ""
            let unconsumed = remainder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : remainder
            return FenceRepair(text: prefix.text, repairs: prefix.repairs, unconsumed: unconsumed)
        }
        return nil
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
