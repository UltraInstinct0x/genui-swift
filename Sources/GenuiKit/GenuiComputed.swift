import Foundation

// MARK: - Model

/// How a computed value is shown: the web's `Intl.NumberFormat` options.
public struct GenuiComputedFormat: Sendable, Equatable {
    public enum Style: String, Sendable { case decimal, currency, percent }

    public var locale: String?
    public var style: Style
    public var currency: String?
    public var minimumFractionDigits: Int?
    public var maximumFractionDigits: Int?

    public init(locale: String? = nil, style: Style = .decimal, currency: String? = nil, minimumFractionDigits: Int? = nil, maximumFractionDigits: Int? = nil) {
        self.locale = locale
        self.style = style
        self.currency = currency
        self.minimumFractionDigits = minimumFractionDigits
        self.maximumFractionDigits = maximumFractionDigits
    }
}

/// One `computed` field of a block: an id, a safe-math expression and an optional display format.
public struct GenuiComputed: Sendable, Equatable {
    public var id: String
    public var expr: String
    public var format: GenuiComputedFormat?

    public init(id: String, expr: String, format: GenuiComputedFormat? = nil) {
        self.id = id
        self.expr = expr
        self.format = format
    }

    /// The plugin's computed field id rule: `^[A-Za-z_][A-Za-z0-9_]{0,63}$`.
    static func isValidID(_ id: String) -> Bool {
        let scalars = Array(id.unicodeScalars)
        guard (1...64).contains(scalars.count) else { return false }
        func isLetter(_ value: UInt32) -> Bool { (value >= 65 && value <= 90) || (value >= 97 && value <= 122) }
        func isDigit(_ value: UInt32) -> Bool { value >= 48 && value <= 57 }
        guard let first = scalars.first?.value, isLetter(first) || first == 95 else { return false }
        return scalars.dropFirst().allSatisfy { isLetter($0.value) || isDigit($0.value) || $0.value == 95 }
    }
}

/// What a block's computed fields evaluate to from its current fields.
public struct GenuiComputedEvaluation: Sendable, Equatable {
    public var values: [String: Double] = [:]
    public var formatted: [String: String] = [:]
    public var errors: [String: String] = [:]

    public init(values: [String: Double] = [:], formatted: [String: String] = [:], errors: [String: String] = [:]) {
        self.values = values
        self.formatted = formatted
        self.errors = errors
    }
}

// MARK: - Safe math (strict mode, the computed half of the plugin's safe-math.ts)

/// A compiled expression of the plugin's safe math grammar: numbers, field names, constants `pi`, `e`, `tau`,
/// the whitelisted functions and `+ - * / % ^`. No `eval`, no reflection, no property access.
public struct GenuiMathProgram: Sendable {
    public let variables: [String]
    let evaluateFn: @Sendable (Double) -> Double

    public func evaluate(_ x: Double = 0) -> Double { evaluateFn(x) }
}

public enum GenuiSafeMath {
    public static let maxExpressionLength = 512
    public static let maxDepth = 32

    static let constants: [String: Double] = ["pi": Double.pi, "e": M_E, "tau": Double.pi * 2]

    enum Function: String, CaseIterable {
        case sin, cos, tan, asin, acos, atan, sqrt, cbrt, exp, log, ln, abs, floor, ceil, round, min, max, pow

        func apply(_ args: [Double]) -> Double {
            func first(_ fallback: Double) -> Double { args.first ?? fallback }
            switch self {
            case .sin: return Foundation.sin(first(.nan))
            case .cos: return Foundation.cos(first(.nan))
            case .tan: return Foundation.tan(first(.nan))
            case .asin: return Foundation.asin(first(.nan))
            case .acos: return Foundation.acos(first(.nan))
            case .atan: return Foundation.atan(first(.nan))
            case .sqrt: return Foundation.sqrt(first(.nan))
            case .cbrt: return Foundation.cbrt(first(.nan))
            case .exp: return Foundation.exp(first(.nan))
            case .log: return Foundation.log10(first(.nan))
            case .ln: return Foundation.log(first(.nan))
            case .abs: return Swift.abs(first(.nan))
            case .floor: return Foundation.floor(first(.nan))
            case .ceil: return Foundation.ceil(first(.nan))
            case .round: return Foundation.floor(first(.nan) + 0.5) // JavaScript Math.round
            case .min: return args.min() ?? .infinity
            case .max: return args.max() ?? -.infinity
            case .pow: return Foundation.pow(args.first ?? .nan, args.count > 1 ? args[1] : .nan)
            }
        }
    }

    /// A decimal literal as JavaScript's `Number()` reads one: optional sign, digits with an optional fraction
    /// (or a leading dot), an optional exponent. `0x10`, `Infinity` and blanks are not numbers.
    public static func parseDecimal(_ value: String) -> Double? {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty, normalized.count <= 512 else { return nil }
        let scalars = Array(normalized.unicodeScalars)
        var index = 0
        if index < scalars.count, scalars[index] == "+" || scalars[index] == "-" { index += 1 }
        var digits = 0
        while index < scalars.count, scalars[index].value >= 48, scalars[index].value <= 57 { index += 1; digits += 1 }
        if index < scalars.count, scalars[index] == "." {
            index += 1
            while index < scalars.count, scalars[index].value >= 48, scalars[index].value <= 57 { index += 1; digits += 1 }
        }
        guard digits > 0 else { return nil }
        if index < scalars.count, scalars[index] == "e" || scalars[index] == "E" {
            index += 1
            if index < scalars.count, scalars[index] == "+" || scalars[index] == "-" { index += 1 }
            var exponentDigits = 0
            while index < scalars.count, scalars[index].value >= 48, scalars[index].value <= 57 { index += 1; exponentDigits += 1 }
            guard exponentDigits > 0 else { return nil }
        }
        guard index == scalars.count else { return nil }
        guard let parsed = Double(normalized), parsed.isFinite else { return nil }
        return parsed
    }

    /// Compile in the computed (strict) mode: every name must be a declared variable or a built-in constant.
    /// `variables` lists the variables the expression read, in first-use order.
    public static func compile(_ expression: String, vars: [String: Double]) -> GenuiMathProgram? {
        guard expression.utf16.count <= maxExpressionLength, vars.values.allSatisfy(\.isFinite) else { return nil }
        var parser = Parser(source: Array(expression), vars: vars)
        do {
            let node = try parser.parseExpression()
            parser.skipWhitespace()
            guard parser.atEnd else { return nil }
            let capturedVars = vars
            return GenuiMathProgram(variables: parser.variables) { x in node.evaluate(x, capturedVars) }
        } catch {
            return nil
        }
    }
}

private indirect enum MathNode: Sendable {
    case constant(Double)
    case variable(String)
    case negate(MathNode)
    case binary(Character, MathNode, MathNode)
    case call(GenuiSafeMath.Function, [MathNode])

    func evaluate(_ x: Double, _ vars: [String: Double]) -> Double {
        switch self {
        case .constant(let value): return value
        case .variable(let name): return vars[name] ?? .nan
        case .negate(let operand): return -operand.evaluate(x, vars)
        case .binary(let op, let left, let right):
            let a = left.evaluate(x, vars)
            let b = right.evaluate(x, vars)
            switch op {
            case "+": return a + b
            case "-": return a - b
            case "*": return a * b
            case "/": return a / b
            case "%": return a.truncatingRemainder(dividingBy: b)
            case "^": return Foundation.pow(a, b)
            default: return .nan
            }
        case .call(let fn, let arguments):
            return fn.apply(arguments.map { $0.evaluate(x, vars) })
        }
    }
}

private struct Parser {
    struct Failure: Error {}

    let source: [Character]
    let vars: [String: Double]
    var index = 0
    var depth = 0
    var variables: [String] = []
    var seen: Set<String> = []

    var atEnd: Bool { index >= source.count }

    func peek() -> Character? { index < source.count ? source[index] : nil }

    mutating func skipWhitespace() {
        while index < source.count, source[index].isWhitespace { index += 1 }
    }

    mutating func parseExpression() throws -> MathNode {
        var left = try parseTerm()
        while true {
            skipWhitespace()
            guard let op = peek(), op == "+" || op == "-" else { return left }
            index += 1
            let right = try parseTerm()
            left = .binary(op, left, right)
        }
    }

    mutating func parseTerm() throws -> MathNode {
        var left = try parseUnary()
        while true {
            skipWhitespace()
            guard let op = peek(), op == "*" || op == "/" || op == "%" else { return left }
            index += 1
            let right = try parseUnary()
            left = .binary(op, left, right)
        }
    }

    mutating func parseUnary() throws -> MathNode {
        skipWhitespace()
        guard let c = peek() else { throw Failure() }
        if c == "-" || c == "+" {
            index += 1
            try enterDepth()
            defer { depth -= 1 }
            let operand = try parseUnary()
            return c == "-" ? .negate(operand) : operand
        }
        return try parsePower()
    }

    mutating func parsePower() throws -> MathNode {
        let base = try parseAtom()
        skipWhitespace()
        if peek() == "^" {
            index += 1
            try enterDepth()
            defer { depth -= 1 }
            let exponent = try parsePower()
            return .binary("^", base, exponent)
        }
        return base
    }

    mutating func parseAtom() throws -> MathNode {
        skipWhitespace()
        guard let c = peek() else { throw Failure() }
        if c == "(" {
            index += 1
            try enterDepth()
            let inner: MathNode
            do {
                defer { depth -= 1 }
                inner = try parseExpression()
            }
            skipWhitespace()
            guard peek() == ")" else { throw Failure() }
            index += 1
            return inner
        }
        if c.isNumber && c.isASCII || c == "." { return try parseNumber() }
        if isIdentifierStart(c) { return try parseIdentifier() }
        throw Failure()
    }

    mutating func parseNumber() throws -> MathNode {
        let start = index
        var sawDigit = false
        while index < source.count, isDigit(source[index]) { sawDigit = true; index += 1 }
        if peek() == "." {
            index += 1
            while index < source.count, isDigit(source[index]) { sawDigit = true; index += 1 }
        }
        guard sawDigit else { throw Failure() }
        if peek() == "e" || peek() == "E" {
            index += 1
            if peek() == "+" || peek() == "-" { index += 1 }
            let exponentStart = index
            while index < source.count, isDigit(source[index]) { index += 1 }
            guard index > exponentStart else { throw Failure() }
        }
        let text = String(source[start..<index])
        guard let value = Double(text), value.isFinite else { throw Failure() }
        return .constant(value)
    }

    mutating func parseIdentifier() throws -> MathNode {
        let start = index
        while index < source.count, isIdentifierChar(source[index]) { index += 1 }
        let name = String(source[start..<index])
        skipWhitespace()
        if peek() == "(" {
            guard let fn = GenuiSafeMath.Function(rawValue: name) else { throw Failure() }
            index += 1
            var args: [MathNode] = []
            skipWhitespace()
            if peek() == ")" {
                index += 1
            } else {
                while true {
                    try enterDepth()
                    do {
                        defer { depth -= 1 }
                        args.append(try parseExpression())
                    }
                    skipWhitespace()
                    if peek() == "," { index += 1; continue }
                    if peek() == ")" { index += 1; break }
                    throw Failure()
                }
            }
            return .call(fn, args)
        }
        if let value = vars[name] {
            if !seen.contains(name) { seen.insert(name); variables.append(name) }
            return .constant(value)
        }
        if let constant = GenuiSafeMath.constants[name] { return .constant(constant) }
        throw Failure()
    }

    mutating func enterDepth() throws {
        depth += 1
        if depth > GenuiSafeMath.maxDepth {
            depth -= 1
            throw Failure()
        }
    }

    func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
    func isIdentifierStart(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c == "_") }
    func isIdentifierChar(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber || c == "_") }
}

// MARK: - Evaluation

public enum GenuiComputedEvaluator {
    /// The field ids computed may read: inputs (never a password), selects, sliders and textareas with a
    /// computed-field id.
    public static func inputIDs(in spec: GenuiSpec) -> [String] {
        var ids: [String] = []
        forEachNode(in: spec.items) { node in
            switch node.body {
            case .input(let input):
                guard input.inputType != .password, let id = input.id, GenuiComputed.isValidID(id) else { return }
                ids.append(id)
            case .textarea(let textarea):
                guard let id = textarea.id, GenuiComputed.isValidID(id) else { return }
                ids.append(id)
            case .slider(let slider):
                guard let id = slider.id, GenuiComputed.isValidID(id) else { return }
                ids.append(id)
            case .select(let select):
                guard let id = select.id, GenuiComputed.isValidID(id) else { return }
                ids.append(id)
            default:
                break
            }
        }
        return ids
    }

    static func collectInputDefaults(in spec: GenuiSpec) -> [String: String] {
        var defaults: [String: String] = [:]
        forEachNode(in: spec.items) { node in
            switch node.body {
            case .input(let input):
                if input.inputType != .password, let id = input.id, let value = input.value { defaults[id] = value }
            case .textarea(let textarea):
                if let id = textarea.id, let value = textarea.value { defaults[id] = value }
            case .slider(let slider):
                if let id = slider.id { defaults[id] = GenuiActText.normalizedNumber(slider.value) }
            case .select(let select):
                if let id = select.id, let selected = select.selected, select.options.indices.contains(selected) {
                    defaults[id] = select.options[selected]
                }
            default:
                break
            }
        }
        return defaults
    }

    /// Evaluate every computed field the block declares from its current field values.
    public static func evaluate(spec: GenuiSpec, fields: [String: String]) -> GenuiComputedEvaluation {
        let inputList = inputIDs(in: spec)
        let inputIDs = Set(inputList)
        let counts = inputList.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        let duplicates = Set(counts.filter { $0.value > 1 }.map(\.key))
        var errors: [String: String] = [:]
        if spec.computed.count > GenuiLimits.computedFields {
            let excess = spec.computed[GenuiLimits.computedFields]
            errors[excess.id] = "计算字段数量超过 \(GenuiLimits.computedFields) 个"
        }
        let definitions = Array(spec.computed.prefix(GenuiLimits.computedFields))

        // Build the formula graph: valid ids, no clash with an input or another formula, compilable, ordered by dependency.
        var formulas: [GenuiComputed] = []
        var formulaIDs = Set<String>()
        var declaredIDs = Set<String>()
        for definition in definitions {
            guard GenuiComputed.isValidID(definition.id) else {
                errors[definition.id] = "计算字段 ID 格式无效"
                continue
            }
            declaredIDs.insert(definition.id)
            if inputIDs.contains(definition.id) || formulaIDs.contains(definition.id) {
                errors[definition.id] = "计算字段 ID 重复"
                continue
            }
            formulaIDs.insert(definition.id)
            formulas.append(definition)
        }

        var symbols: [String: Double] = [:]
        for id in inputList { symbols[id] = 0 }
        for definition in formulas { symbols[definition.id] = 0 }
        var dependencies: [String: [String]] = [:]
        for definition in formulas {
            guard let program = GenuiSafeMath.compile(definition.expr, vars: symbols) else {
                errors[definition.id] = "表达式无效或引用了未声明字段"
                continue
            }
            if let duplicate = program.variables.first(where: { duplicates.contains($0) }) {
                errors[definition.id] = "输入字段 \(duplicate) ID 重复，无法计算"
            }
            dependencies[definition.id] = program.variables.filter { declaredIDs.contains($0) }
        }

        var order: [GenuiComputed] = []
        var state: [String: Int] = [:] // 1 visiting, 2 visited
        var path: [String] = []
        func visit(_ id: String) {
            if state[id] == 2 || errors[id] != nil { return }
            if state[id] == 1 {
                if let start = path.firstIndex(of: id) {
                    for cycleID in path[start...] { errors[cycleID] = "存在循环依赖" }
                }
                return
            }
            state[id] = 1
            path.append(id)
            for dependency in dependencies[id] ?? [] {
                visit(dependency)
                if errors[dependency] != nil, errors[id] == nil { errors[id] = "依赖字段 \(dependency) 无效" }
            }
            path.removeLast()
            state[id] = 2
            if let definition = formulas.first(where: { $0.id == id }), errors[id] == nil { order.append(definition) }
        }
        for definition in formulas { visit(definition.id) }

        // Evaluate in dependency order.
        var fieldValues = collectInputDefaults(in: spec)
        for (key, value) in fields { fieldValues[key] = value }
        let allIDs = inputList + formulas.map(\.id)
        var symbolsForCheck: [String: Double] = [:]
        for id in Set(allIDs) { symbolsForCheck[id] = 0 }
        var numericValues: [String: Double] = [:]
        var formatted: [String: String] = [:]

        for definition in order {
            guard let references = GenuiSafeMath.compile(definition.expr, vars: symbolsForCheck) else {
                errors[definition.id] = "表达式无效或引用了未声明字段"
                continue
            }
            var programVariables: [String: Double] = [:]
            var invalidInput: String?
            for name in references.variables {
                if let existing = numericValues[name] {
                    programVariables[name] = existing
                    continue
                }
                guard inputIDs.contains(name) else {
                    invalidInput = name
                    break
                }
                let raw = fieldValues[name]
                let value = raw.flatMap { GenuiSafeMath.parseDecimal($0) }
                guard let value else {
                    invalidInput = name
                    break
                }
                numericValues[name] = value
                programVariables[name] = value
            }
            if let invalidInput {
                errors[definition.id] = "字段 \(invalidInput) 需要有效数值"
                continue
            }
            guard let program = GenuiSafeMath.compile(definition.expr, vars: programVariables) else {
                errors[definition.id] = "表达式无效或引用了未声明字段"
                continue
            }
            let value = program.evaluate(0)
            guard value.isFinite else {
                errors[definition.id] = "计算结果超出有效数值范围"
                continue
            }
            numericValues[definition.id] = value
            formatted[definition.id] = format(value, definition.format)
        }

        let values = numericValues.filter { !inputIDs.contains($0.key) }
        return GenuiComputedEvaluation(values: values, formatted: formatted, errors: errors)
    }

    /// `Intl.NumberFormat` through Foundation's number formatter, with the web's defaults.
    public static func format(_ value: Double, _ format: GenuiComputedFormat?) -> String {
        guard let format else { return GenuiActText.normalizedNumber(value) }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: format.locale ?? "en-US")
        switch format.style {
        case .decimal: formatter.numberStyle = .decimal
        case .percent: formatter.numberStyle = .percent
        case .currency:
            formatter.numberStyle = .currency
            formatter.currencyCode = format.currency ?? "USD"
        }
        if let minimum = format.minimumFractionDigits { formatter.minimumFractionDigits = minimum }
        if let maximum = format.maximumFractionDigits { formatter.maximumFractionDigits = maximum }
        return formatter.string(from: NSNumber(value: value)) ?? GenuiActText.normalizedNumber(value)
    }

    static func forEachNode(in items: [GenuiNode], _ visit: (GenuiNode) -> Void) {
        for node in items {
            visit(node)
            switch node.body {
            case .row(let row): forEachNode(in: row.items, visit)
            case .col(let col): forEachNode(in: col.items, visit)
            case .grid(let grid): forEachNode(in: grid.items, visit)
            case .card(let card): forEachNode(in: card.items, visit)
            case .list(let list):
                for item in list.items { if case .node(let child) = item { forEachNode(in: [child], visit) } }
            case .tabs(let tabs): for tab in tabs.tabs { forEachNode(in: tab.items, visit) }
            case .accordion(let accordion): for item in accordion.items { forEachNode(in: item.items, visit) }
            case .table(let table):
                for details in table.details { if let details { forEachNode(in: details, visit) } }
            default: break
            }
        }
    }
}

// MARK: - Resolving a block's templates

public enum GenuiComputedResolver {
    static let referencePattern = try! NSRegularExpression(pattern: "\\{\\{([A-Za-z_][A-Za-z0-9_]*)\\}\\}")

    /// Which fields of which components accept `{{id}}` templates (the plugin's `COMPUTED_TEMPLATE_FIELDS`).
    static let templateFields: [String: Set<String>] = [
        "text": ["content"], "button": ["label"], "input": ["label", "placeholder"], "select": ["label"],
        "checkbox": ["label"], "link": ["label"], "badge": ["label"],
        "hero": ["title", "subtitle", "value", "label", "delta"],
        "stat": ["label", "value", "delta"], "progress": ["label", "valueLabel"],
        "divider": ["label"], "arrow": ["label"], "icon": ["label"], "avatar": ["name"],
        "copy": ["label"], "breadcrumb": ["items"], "radio": ["label", "explanation"],
        "card": ["title", "eyebrow"], "list": ["items"], "table": ["columns", "rows"],
        "blocks": ["title", "caption"], "accordion": ["items"], "tabs": ["tabs"],
        "plot": ["title"], "callout": ["title", "content"], "steps": ["steps"], "keyvalue": ["pairs"],
        "submit": ["label"], "switch": ["label"], "slider": ["label"],
        "textarea": ["label", "placeholder"], "timeline": ["items"],
    ]

    static func isTemplateField(_ type: String?, _ key: String) -> Bool {
        guard let type else { return false }
        return templateFields[type]?.contains(key) ?? false
    }

    enum TemplateScope: Equatable { case none, all, blocksRow, blocksCell }
    enum NodeScope: Equatable { case none, all, nestedItems }

    static func childScope(_ type: String?, _ key: String, _ parent: NodeScope) -> NodeScope {
        if parent == .nestedItems { return key == "items" ? .all : .none }
        guard parent == .all else { return .none }
        if type == "tabs" { return key == "tabs" ? .nestedItems : .none }
        if type == "accordion" { return key == "items" ? .nestedItems : .none }
        if type == "table" { return key == "details" ? .all : .none }
        if key == "items", let type, ["row", "col", "grid", "card", "list"].contains(type) { return .all }
        return .none
    }

    static func templateScope(_ type: String?, _ key: String, _ parent: TemplateScope) -> TemplateScope {
        if let type {
            if type == "blocks" && key == "rows" { return .blocksRow }
            return isTemplateField(type, key) ? .all : .none
        }
        if parent == .blocksRow { return key == "cells" ? .blocksCell : (key == "label" ? .all : .none) }
        if parent == .blocksCell { return key == "text" || key == "sub" ? .all : .none }
        return parent
    }

    static let skipTemplateKeys: Set<String> = ["id", "type", "expr", "action", "href", "src", "poster"]

    /// Replace `{{id}}`, `{$computed: id}` and a table row's computed cells in a block's items with what the
    /// computed fields hold today (the plugin's `resolveComputedSpec`).
    public static func resolve(items: [GenuiValue], title: String?, result: GenuiComputedEvaluation) -> (items: [GenuiValue], title: String?) {
        let resolvedItems = resolveValue(.array(items), key: nil, result: result, referenceAllowed: false, chartReference: false, tableCellReference: false, templateAllowed: .none, nodeScope: .all)
        let resolvedTitle: String?
        if let title {
            if case .string(let text) = resolveValue(.string(title), key: nil, result: result, referenceAllowed: false, chartReference: false, tableCellReference: false, templateAllowed: .all, nodeScope: .none) {
                resolvedTitle = text
            } else {
                resolvedTitle = title
            }
        } else {
            resolvedTitle = nil
        }
        guard case .array(let out) = resolvedItems else { return (items, title) }
        return (out, resolvedTitle)
    }

    static func resolveValue(_ value: GenuiValue, key: String?, result: GenuiComputedEvaluation, referenceAllowed: Bool, chartReference: Bool, tableCellReference: Bool, templateAllowed: TemplateScope, nodeScope: NodeScope) -> GenuiValue {
        if case .string(let text) = value {
            guard templateAllowed != .none else { return value }
            if let key, skipTemplateKeys.contains(key) { return value }
            return .string(replaceTemplates(text, result: result))
        }
        guard nodeScope != .none || referenceAllowed || templateAllowed != .none else { return value }
        if case .array(let entries) = value {
            return .array(entries.map {
                resolveValue($0, key: nil, result: result, referenceAllowed: referenceAllowed, chartReference: chartReference, tableCellReference: tableCellReference, templateAllowed: templateAllowed, nodeScope: nodeScope)
            })
        }
        guard case .object(let object) = value else { return value }
        let nodeType: String? = nodeScope == .all ? object["type"]?.stringValue : nil
        if referenceAllowed, object.count == 1, let id = object["$computed"]?.stringValue {
            guard let computedValue = result.values[id] else {
                return chartReference ? .null : .string("Invalid input")
            }
            if tableCellReference {
                return .object([
                    "$computedCell": .bool(true),
                    "value": .number(computedValue),
                    "formatted": .string(result.formatted[id] ?? GenuiActText.normalizedNumber(computedValue)),
                ])
            }
            if chartReference, Swift.abs(computedValue) > 1e12 { return .null }
            return .number(computedValue)
        }
        var resolved: [String: GenuiValue] = [:]
        var rawLabel: String?
        if nodeType == "checkbox", let label = object["label"]?.stringValue { rawLabel = label }
        for (entryKey, entryValue) in object {
            let refAllowed = (nodeType == "table" && entryKey == "rows")
                || ((nodeType == "chart" || nodeType == "echart") && (entryKey == "data" || entryKey == "series"))
                || (nodeType == "echart" && entryKey == "option")
                || referenceAllowed
            let chartRef = ((nodeType == "chart" || nodeType == "echart") && (entryKey == "data" || entryKey == "series" || entryKey == "option"))
                || chartReference
            let cellRef = (nodeType == "table" && entryKey == "rows") || tableCellReference
            resolved[entryKey] = resolveValue(
                entryValue,
                key: entryKey,
                result: result,
                referenceAllowed: refAllowed,
                chartReference: chartRef,
                tableCellReference: cellRef,
                templateAllowed: templateScope(nodeType, entryKey, templateAllowed),
                nodeScope: childScope(nodeType, entryKey, nodeScope)
            )
        }
        if let rawLabel { resolved["$checkboxValue"] = .string(rawLabel) }
        if nodeType == "chart", case .array(let data)? = resolved["data"] {
            // Chart data keeps its positions; entries that did not resolve are dropped, as the web does.
            resolved["data"] = .array(data.filter { entry in
                if case .object(let item) = entry, case .number? = item["value"] { return true }
                return false
            })
        }
        return .object(resolved)
    }

    static func replaceTemplates(_ text: String, result: GenuiComputedEvaluation) -> String {
        let ns = text as NSString
        let matches = referencePattern.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var out = ""
        var last = 0
        for match in matches {
            let range = match.range
            let idRange = match.range(at: 1)
            out += ns.substring(with: NSRange(location: last, length: range.location - last))
            let id = ns.substring(with: idRange)
            out += result.formatted[id] ?? "Invalid input"
            last = range.location + range.length
        }
        out += ns.substring(from: last)
        return out
    }
}
