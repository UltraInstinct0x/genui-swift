import Foundation

// MARK: - Interaction types (wave 4)

/// A button that sends its `action` when pressed (never when it has none: a dead affordance is disabled).
public struct GenuiButton: Sendable, Equatable {
    public enum Tone: String, Sendable { case primary, danger, success, ghost }

    public var label: String
    public var tone: Tone?
    public var full: Bool
    public var small: Bool
    public var icon: String?
    public var action: String?
    public var invalidAction: Bool = false

    public init(label: String, tone: Tone? = nil, full: Bool = false, small: Bool = false, icon: String? = nil, action: String? = nil, invalidAction: Bool = false) {
        self.label = label
        self.tone = tone
        self.full = full
        self.small = small
        self.icon = icon
        self.action = action
        self.invalidAction = invalidAction
    }
}

/// Options the reader decides between, each with its cost in `hint`. With a `group` it is a paper question
/// collected by a sibling `submit`; without one it keeps its selection locally and can send its own action.
public struct GenuiChoices: Sendable, Equatable {
    public enum Mode: String, Sendable { case single, multi }

    public struct Item: Sendable, Equatable {
        public var label: String
        public var hint: String?
        public var meta: String?
        public var recommended: Bool
        public var disabled: Bool
        public var reason: String?

        public init(label: String, hint: String? = nil, meta: String? = nil, recommended: Bool = false, disabled: Bool = false, reason: String? = nil) {
            self.label = label
            self.hint = hint
            self.meta = meta
            self.recommended = recommended
            self.disabled = disabled
            self.reason = reason
        }
    }

    public var title: String?
    public var prompt: String?
    public var mode: Mode?
    public var items: [Item]
    public var submit: String?
    public var action: String?
    public var invalidAction: Bool = false
    public var max: Int?
    public var group: String?
    public var answer: GenuiValue?
    public var explanation: String?

    /// A paper question: its selection is the block's answer, not a message per press.
    public var isPaper: Bool { group != nil }
    /// Paper questions are single-select even when the spec says `multi` (that is what the submit grades).
    public var isSingle: Bool { group != nil || (mode ?? .single) == .single }
    public var resolvedMax: Int { isSingle ? 1 : Swift.max(1, Swift.min(max ?? items.count, items.count)) }
}

public struct GenuiInput: Sendable, Equatable {
    public enum InputType: String, Sendable { case text, email, password, color, number }

    public var label: String?
    public var placeholder: String?
    public var value: String?
    public var inputType: InputType?
    public var action: String?
    public var invalidAction: Bool = false
    public var id: String?

    public var isNumeric: Bool { inputType == .number }
    public var isPassword: Bool { inputType == .password }
    public var isColor: Bool { inputType == .color }
}

public struct GenuiTextarea: Sendable, Equatable {
    public var label: String?
    public var placeholder: String?
    public var rows: Int?
    public var value: String?
    public var action: String?
    public var invalidAction: Bool = false
    public var id: String?
}

public struct GenuiEditor: Sendable, Equatable {
    public var id: String
    public var value: String
    public var label: String?
    public var placeholder: String?
    public var rows: Int?
}

public struct GenuiSelect: Sendable, Equatable {
    public var label: String?
    public var options: [String]
    public var action: String?
    public var invalidAction: Bool = false
    public var selected: Int?
    public var id: String?
}

public struct GenuiSegmentedControl: Sendable, Equatable {
    public var label: String?
    public var options: [String]
    public var value: String?
    public var id: String?
    public var action: String?
    public var invalidAction: Bool = false
}

public struct GenuiDatePicker: Sendable, Equatable {
    public enum Mode: String, Sendable { case single, range }

    public var label: String?
    public var mode: Mode?
    public var value: String?
    public var min: String?
    public var max: String?
    public var id: String?

    public var isRange: Bool { mode == .range }

    /// A real calendar date, YYYY-MM-DD (`isIsoDate` in the plugin's `date-picker.ts`).
    public static func isISODate(_ value: String) -> Bool {
        let scalars = Array(value.unicodeScalars)
        guard scalars.count == 10, value.hasPrefix("0000-") == false else { return false }
        for (index, scalar) in scalars.enumerated() {
            if index == 4 || index == 7 {
                guard scalar == "-" else { return false }
            } else if scalar.value < 48 || scalar.value > 57 {
                return false
            }
        }
        guard let date = parse(value) else { return false }
        return iso(from: date) == value
    }

    /// A single date or a `start/end` range, complete, ordered and inside `min`...`max`.
    public static func isValidValue(_ value: String, mode: Mode, min: String? = nil, max: String? = nil) -> Bool {
        let parts = value.components(separatedBy: "/")
        guard parts.count == (mode == .range ? 2 : 1), parts.allSatisfy(isISODate) else { return false }
        if mode == .range, parts.count == 2, parts[0] > parts[1] { return false }
        if let min {
            guard isISODate(min), parts.allSatisfy({ $0 >= min }) else { return false }
        }
        if let max {
            guard isISODate(max), parts.allSatisfy({ $0 <= max }) else { return false }
        }
        return true
    }

    static func parse(_ iso: String) -> Date? {
        let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        guard let date = calendar.date(from: components) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return date
    }

    static func iso(from date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 1, parts.month ?? 1, parts.day ?? 1)
    }
}

public struct GenuiSlider: Sendable, Equatable {
    public var label: String?
    public var min: Double
    public var max: Double
    public var step: Double?
    public var value: Double
    public var action: String?
    public var invalidAction: Bool = false
    public var id: String?
}

public struct GenuiCheckbox: Sendable, Equatable {
    public var label: String
    /// The stable identity in a group's answer: the raw label before computed templates resolved.
    public var value: String
    public var checked: Bool
    public var action: String?
    public var invalidAction: Bool = false
    public var group: String?

    public init(label: String, value: String? = nil, checked: Bool = false, action: String? = nil, invalidAction: Bool = false, group: String? = nil) {
        self.label = label
        self.value = value ?? label
        self.checked = checked
        self.action = action
        self.invalidAction = invalidAction
        self.group = group
    }
}

public struct GenuiRadio: Sendable, Equatable {
    public var label: String?
    public var options: [String]
    public var selected: Int?
    public var action: String?
    public var invalidAction: Bool = false
    public var group: String?
    public var answer: GenuiValue?
    public var explanation: String?
}

public struct GenuiSubmit: Sendable, Equatable {
    public var label: String
    public var action: String?
    public var invalidAction: Bool = false
    public var resetAction: String?
    public var groups: [String]?
}

public struct GenuiTabs: Sendable, Equatable {
    public struct Tab: Sendable, Equatable {
        public var label: String
        public var items: [GenuiNode]

        public init(label: String, items: [GenuiNode]) {
            self.label = label
            self.items = items
        }
    }

    public var tabs: [Tab]
}

public struct GenuiAccordion: Sendable, Equatable {
    public struct Item: Sendable, Equatable {
        public var title: String
        public var items: [GenuiNode]

        public init(title: String, items: [GenuiNode]) {
            self.title = title
            self.items = items
        }
    }

    public var items: [Item]
}

public struct GenuiPopover: Sendable, Equatable {
    public enum Trigger: String, Sendable { case click, hover }
    public enum Placement: String, Sendable {
        case top, topStart = "top-start", topEnd = "top-end"
        case right, rightStart = "right-start", rightEnd = "right-end"
        case bottom, bottomStart = "bottom-start", bottomEnd = "bottom-end"
        case left, leftStart = "left-start", leftEnd = "left-end"
    }

    public var label: String
    public var content: String
    public var trigger: Trigger?
    public var placement: Placement?
}

public struct GenuiCopy: Sendable, Equatable {
    public var label: String?
    public var text: String
    public var expandable: Bool
    public var previewLines: Int?

    /// The first `lines` logical lines, keeping their own line endings (`firstCopyLines` in the plugin).
    public static func firstLines(_ text: String, _ lines: Int) -> String {
        guard lines > 0 else { return "" }
        let scalars = Array(text.unicodeScalars)
        var remaining = lines
        var out: [Unicode.Scalar] = []
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if scalar == "\r" {
                remaining -= 1
                if remaining == 0 { return String(String.UnicodeScalarView(out)) }
                out.append(scalar)
                if index + 1 < scalars.count, scalars[index + 1] == "\n" {
                    out.append(scalars[index + 1])
                    index += 2
                } else {
                    index += 1
                }
                continue
            }
            if scalar == "\n" {
                remaining -= 1
                if remaining == 0 { return String(String.UnicodeScalarView(out)) }
                out.append(scalar)
                index += 1
                continue
            }
            out.append(scalar)
            index += 1
        }
        return text
    }
}

/// A link destination: an external URL (http/https/mailto), a workspace file with an optional line, or nothing.
public enum GenuiLinkTarget: Sendable, Equatable {
    case external(String)
    case file(path: String, line: Int?)
    case invalid

    /// The plugin's `classifyLinkTarget`: external safe href first, then a file path, else invalid.
    public static func classify(_ raw: String?) -> GenuiLinkTarget {
        if let external = safeHref(raw) { return .external(external) }
        guard let raw else { return .invalid }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let file = parseFileLink(trimmed) else { return .invalid }
        return .file(path: file.path, line: file.line)
    }

    /// Only `http(s)` and `mailto` links open in a browser; at most 2048 characters.
    public static func safeHref(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty, normalized.utf16.count <= 2048 else { return nil }
        if normalized.unicodeScalars.contains(where: { $0.value <= 0x1F || $0.value == 0x7F }) { return nil }
        let lower = normalized.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return normalized }
        if lower.hasPrefix("mailto:") {
            let address = String(normalized.dropFirst("mailto:".count))
            let parts = address.split(separator: "@", omittingEmptySubsequences: false)
            if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty,
               !address.contains(where: { $0.isWhitespace }) { return normalized }
        }
        return nil
    }

    /// A decoded local path with an optional first line from a `#L12` / `#L12-L14` fragment.
    public static func parseFileLink(_ value: String) -> (path: String, line: Int?)? {
        guard value.utf16.count <= 2048 else { return nil }
        let hashIndex = value.firstIndex(of: "#")
        let destination = hashIndex.map { String(value[..<$0]) } ?? value
        if destination.contains("?") { return nil }
        guard let path = destination.removingPercentEncoding else { return nil }
        if path.isEmpty || path.unicodeScalars.contains(where: { $0.value <= 0x1F || $0.value == 0x7F }) { return nil }
        if path.hasPrefix("//") || path.hasPrefix("\\\\") || path.hasPrefix("\\") { return nil }
        if let scheme = schemePrefix(path), !isDriveLetter(path) { _ = scheme; return nil }
        guard let hashIndex else { return (path, nil) }
        let fragment = String(value[value.index(after: hashIndex)...])
        guard let match = parseLineFragment(fragment) else { return nil }
        let (line, end) = match
        guard line >= 1, end >= line else { return nil }
        return (path, line)
    }

    private static func isDriveLetter(_ path: String) -> Bool {
        let scalars = Array(path.unicodeScalars)
        guard scalars.count >= 2 else { return false }
        let first = scalars[0].value
        let isLetter = (first >= 65 && first <= 90) || (first >= 97 && first <= 122)
        return isLetter && (scalars[1] == ":" || scalars[1] == "\\") && scalars.count >= 3 && (scalars[1] == ":" && (scalars[2] == "\\" || scalars[2] == "/"))
    }

    private static func schemePrefix(_ path: String) -> String? {
        let scalars = Array(path.unicodeScalars)
        guard let first = scalars.first, (first.value >= 65 && first.value <= 90) || (first.value >= 97 && first.value <= 122) else { return nil }
        var index = 1
        while index < scalars.count {
            let value = scalars[index].value
            let isAllowed = (value >= 65 && value <= 90) || (value >= 97 && value <= 122) || (value >= 48 && value <= 57) || value == 43 || value == 46 || value == 45
            if !isAllowed { break }
            index += 1
        }
        guard index < scalars.count, scalars[index] == ":" else { return nil }
        return String(String.UnicodeScalarView(scalars[0..<index]))
    }

    /// `^L([1-9]\d*)(?:-L([1-9]\d*))?$`
    private static func parseLineFragment(_ fragment: String) -> (Int, Int)? {
        let bytes = Array(fragment.utf8)
        func number(from start: Int) -> (Int, Int)? {
            var index = start
            guard index < bytes.count, bytes[index] >= 49, bytes[index] <= 57 else { return nil }
            var value = 0
            while index < bytes.count, bytes[index] >= 48, bytes[index] <= 57 {
                let digit = Int(bytes[index] - 48)
                if value > (Int.max - digit) / 10 { return nil }
                value = value * 10 + digit
                index += 1
            }
            return (value, index)
        }
        guard bytes.first == 76 else { return nil } // L
        guard let (line, afterLine) = number(from: 1) else { return nil }
        if afterLine == bytes.count { return (line, line) }
        guard afterLine + 2 <= bytes.count, bytes[afterLine] == 45, bytes[afterLine + 1] == 76 else { return nil }
        guard let (end, afterEnd) = number(from: afterLine + 2), afterEnd == bytes.count else { return nil }
        return (line, end)
    }
}

public struct GenuiLink: Sendable, Equatable {
    public var label: String
    /// The destination kept by repair: an external href or a file path; nil when the raw href was invalid.
    public var href: String?

    public var target: GenuiLinkTarget { GenuiLinkTarget.classify(href) }
}

// MARK: - Reading the interaction fields

enum GenuiInteractionReader {
    static func action(_ f: GenuiFields, _ key: String = "action") -> (String?, Bool) {
        GenuiActionName.read(f.string(key, limit: 200))
    }

    static func button(_ f: GenuiFields) -> GenuiBody? {
        guard let label = f.string("label") else { return nil }
        let action = action(f)
        return .button(GenuiButton(
            label: label,
            tone: f.choice("tone"),
            full: f.bool("full") == true,
            small: f.bool("small") == true,
            icon: f.string("icon", limit: 64),
            action: action.0,
            invalidAction: action.1
        ))
    }

    static func choices(_ f: GenuiFields) -> GenuiBody? {
        guard let rawItems = f.array("items") else { return nil }
        var items: [GenuiChoices.Item] = []
        for entry in rawItems where items.count < GenuiLimits.choicesItems {
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard let label = fields.string("label", limit: 120) else { continue }
            items.append(GenuiChoices.Item(
                label: label,
                hint: fields.string("hint", limit: 200),
                meta: fields.string("meta", limit: 40),
                recommended: fields.bool("recommended") == true,
                disabled: fields.bool("disabled") == true,
                reason: fields.string("reason", limit: 200)
            ))
        }
        guard !items.isEmpty else { return nil }
        var choices = GenuiChoices(items: items)
        choices.title = f.string("title")
        choices.prompt = f.string("prompt", limit: 400)
        choices.mode = f.choice("mode")
        choices.submit = f.string("submit", limit: 60)
        let action = action(f)
        choices.action = action.0
        choices.invalidAction = action.1
        if let max = f.int("max", 1...Double(items.count)) { choices.max = max }
        choices.group = f.string("group", limit: 60)
        choices.explanation = f.string("explanation")
        switch f.value("answer") {
        case .number(let number)? where number.isFinite: choices.answer = .number(number)
        case .string(let text)?: choices.answer = .string(String(text.prefix(512)))
        default: break
        }
        return .choices(choices)
    }

    static func input(_ f: GenuiFields) -> GenuiBody {
        var input = GenuiInput(inputType: f.choice("inputType"))
        input.label = f.string("label")
        input.placeholder = f.string("placeholder")
        input.value = f.string("value")
        let action = action(f)
        input.action = action.0
        input.invalidAction = action.1
        input.id = f.string("id", limit: 200)
        return .input(input)
    }

    static func textarea(_ f: GenuiFields) -> GenuiBody {
        var textarea = GenuiTextarea()
        textarea.label = f.string("label")
        textarea.placeholder = f.string("placeholder")
        textarea.rows = f.int("rows", 1...30)
        textarea.value = f.string("value")
        let action = action(f)
        textarea.action = action.0
        textarea.invalidAction = action.1
        textarea.id = f.string("id", limit: 200)
        return .textarea(textarea)
    }

    static func editor(_ f: GenuiFields) -> GenuiBody? {
        guard let id = f.string("id", limit: 200), let value = f.string("value", limit: GenuiLimits.editorChars) else { return nil }
        var editor = GenuiEditor(id: id, value: value)
        editor.label = f.string("label")
        editor.placeholder = f.string("placeholder")
        editor.rows = f.int("rows", 3...24)
        return .editor(editor)
    }

    static func select(_ f: GenuiFields) -> GenuiBody? {
        guard let options = optionStrings(f.array("options") ?? f.array("items")) else { return nil }
        var select = GenuiSelect(options: options)
        select.label = f.string("label")
        let action = action(f)
        select.action = action.0
        select.invalidAction = action.1
        if let selected = f.int("selected", 0...Double(max(0, options.count - 1))) { select.selected = selected }
        select.id = f.string("id", limit: 200)
        return .select(select)
    }

    static func segmentedControl(_ f: GenuiFields) -> GenuiBody? {
        guard let options = optionStrings(f.array("options")), !options.isEmpty else { return nil }
        var control = GenuiSegmentedControl(options: options)
        control.label = f.string("label")
        control.value = f.string("value")
        control.id = f.string("id", limit: 200)
        let action = action(f)
        control.action = action.0
        control.invalidAction = action.1
        return .segmentedControl(control)
    }

    static func datePicker(_ f: GenuiFields) -> GenuiBody {
        var picker = GenuiDatePicker()
        picker.label = f.string("label")
        picker.mode = f.choice("mode")
        picker.value = f.string("value", limit: 21)
        picker.min = f.string("min", limit: 10)
        picker.max = f.string("max", limit: 10)
        picker.id = f.string("id", limit: 200)
        return .datePicker(picker)
    }

    static func slider(_ f: GenuiFields) -> GenuiBody {
        let rawMin = f.number("min", -1e9...1e9) ?? 0
        let rawMax = f.number("max", -1e9...1e9) ?? 100
        let lo = min(rawMin, rawMax)
        let hi = max(rawMin, rawMax)
        var step: Double?
        if let raw = f.number("step"), raw >= 1e-9, raw <= max(hi - lo, 1e-9) { step = raw }
        let value = f.number("value", lo...hi) ?? lo
        var slider = GenuiSlider(min: lo, max: hi, step: step, value: value)
        slider.label = f.string("label")
        let action = action(f)
        slider.action = action.0
        slider.invalidAction = action.1
        slider.id = f.string("id", limit: 200)
        return .slider(slider)
    }

    static func checkbox(_ f: GenuiFields) -> GenuiBody? {
        guard let label = f.string("label") else { return nil }
        let action = action(f)
        return .checkbox(GenuiCheckbox(
            label: label,
            value: f.string("$checkboxValue") ?? label,
            checked: f.bool("checked") == true,
            action: action.0,
            invalidAction: action.1,
            group: f.string("group", limit: 200)
        ))
    }

    /// `computed`: up to 50 definitions, each with a valid field id, a safe-math expression up to 512 characters
    /// and an optional number format (`repairComputedFields` in the plugin's guard).
    static func computed(_ f: GenuiFields) -> [GenuiComputed] {
        guard let raw = f.array("computed") else { return [] }
        var out: [GenuiComputed] = []
        for entry in raw.prefix(GenuiLimits.computedFields) {
            guard case .object(let object) = entry else { continue }
            let fields = GenuiFields(object)
            guard case .string(let id)? = fields.value("id"), GenuiComputed.isValidID(id) else { continue }
            guard case .string(let expr)? = fields.value("expr"), expr.utf16.count <= GenuiSafeMath.maxExpressionLength else { continue }
            out.append(GenuiComputed(id: id, expr: expr, format: computedFormat(fields.value("format"))))
        }
        return out
    }

    static func computedFormat(_ raw: GenuiValue?) -> GenuiComputedFormat? {
        guard case .object(let object)? = raw else { return nil }
        let fields = GenuiFields(object)
        let style = fields.choice("style", as: GenuiComputedFormat.Style.self) ?? .decimal
        var currency: String?
        if case .string(let code)? = fields.value("currency"), code.utf16.count == 3,
           code.unicodeScalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) {
            currency = code
        }
        var locale: String?
        if case .string(let tag)? = fields.value("locale"), isValidLocale(tag) { locale = String(tag.prefix(35)) }
        let minimum = fields.int("minimumFractionDigits", 0...12)
        let maximum = fields.int("maximumFractionDigits", 0...12)
        if style == .currency, currency == nil { return nil }
        if let minimum, let maximum, minimum > maximum { return nil }
        return GenuiComputedFormat(locale: locale, style: style, currency: currency, minimumFractionDigits: minimum, maximumFractionDigits: maximum)
    }

    /// A language tag `Intl.getCanonicalLocales` would accept: at least a 2-letter language and alphanumeric subtags.
    static func isValidLocale(_ tag: String) -> Bool {
        guard !tag.isEmpty, tag.utf16.count <= 35 else { return false }
        let parts = tag.split(separator: "-", omittingEmptySubsequences: false)
        guard let first = parts.first, (2...8).contains(first.count), first.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
        for part in parts.dropFirst() {
            guard (1...8).contains(part.count), part.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return false }
        }
        return true
    }

    /// `Intl.NumberFormat` through Foundation's number formatter, with the web's defaults.


    static func radio(_ f: GenuiFields) -> GenuiBody? {
        guard let options = optionStrings(f.array("options") ?? f.array("items")) else { return nil }
        var radio = GenuiRadio(options: options)
        radio.label = f.string("label")
        if let selected = f.int("selected", 0...Double(max(0, options.count - 1))) { radio.selected = selected }
        let action = action(f)
        radio.action = action.0
        radio.invalidAction = action.1
        radio.group = f.string("group", limit: 200)
        switch f.value("answer") {
        case .number(let number)?:
            if number.isFinite, number >= 0 {
                let index = Int(number.rounded(.towardZero))
                if index >= 0, index < options.count, number == Double(index) || number == number.rounded(.towardZero) { radio.answer = .number(Double(index)) }
            }
        case .string(let text)?: radio.answer = .string(String(text.prefix(512)))
        default: break
        }
        radio.explanation = f.string("explanation")
        return .radio(radio)
    }

    static func submit(_ f: GenuiFields) -> GenuiBody? {
        guard let label = f.string("label") else { return nil }
        let action = action(f)
        var submit = GenuiSubmit(label: label, action: action.0, invalidAction: action.1)
        submit.resetAction = GenuiActionName.normalized(f.string("resetAction", limit: 200)?.trimmingCharacters(in: .whitespacesAndNewlines))
        if let groups = f.array("groups") {
            submit.groups = optionStrings(groups, cap: GenuiLimits.maxOptions, length: 200)
        }
        return .submit(submit)
    }

    static func popover(_ f: GenuiFields) -> GenuiBody? {
        guard let label = f.string("label", limit: 200), let content = f.string("content") else { return nil }
        var popover = GenuiPopover(label: label, content: content)
        popover.trigger = f.choice("trigger")
        popover.placement = f.choice("placement")
        return .popover(popover)
    }

    static func copy(_ f: GenuiFields) -> GenuiBody? {
        guard let text = f.string("text", limit: GenuiLimits.code) ?? f.string("content", limit: GenuiLimits.code) ?? f.string("code", limit: GenuiLimits.code) ?? f.string("value", limit: GenuiLimits.code) else { return nil }
        var copy = GenuiCopy(text: text, expandable: f.bool("expandable") == true)
        copy.label = f.string("label", limit: 128)
        copy.previewLines = f.int("previewLines", 0...Double(GenuiLimits.maxCopyPreviewLines))
        return .copy(copy)
    }

    static func link(_ f: GenuiFields) -> GenuiBody? {
        guard let label = f.string("label") else { return nil }
        let raw = f.value("href")
        let href: String?
        switch GenuiLinkTarget.classify(raw?.stringValue) {
        case .external(let target): href = target
        case .file: href = raw?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        case .invalid: href = nil
        }
        return .link(GenuiLink(label: label, href: href))
    }

    /// `repairStrings`: strings as they are; an object option contributes its `label` / `value` / `title`, or its
    /// JSON text when it holds nothing readable. Non-array input is no options at all.
    static func optionStrings(_ raw: [GenuiValue]?, cap: Int = GenuiLimits.maxOptions, length: Int = GenuiLimits.string) -> [String]? {
        guard let raw else { return nil }
        var out: [String] = []
        for entry in raw {
            guard out.count < cap else { break }
            switch entry {
            case .string(let text):
                out.append(String(text.prefix(length)))
            case .object(let object):
                if let label = object["label"]?.stringValue ?? object["value"]?.stringValue ?? object["title"]?.stringValue {
                    out.append(String(label.prefix(length)))
                } else {
                    out.append(String(genuiPlainJSON(entry).prefix(length)))
                }
            default:
                continue
            }
        }
        return out
    }
}

/// A compact JSON text with sorted keys, for object options that carry no readable label.
private func genuiPlainJSON(_ value: GenuiValue) -> String {
    switch value {
    case .string(let text): return GenuiActText.jsonString(text)
    case .number(let number): return GenuiActText.jsonNumber(number)
    case .bool(let on): return on ? "true" : "false"
    case .null: return "null"
    case .array(let items): return "[" + items.map(genuiPlainJSON).joined(separator: ",") + "]"
    case .object(let object):
        return "{" + object.keys.sorted().map { GenuiActText.jsonString($0) + ":" + genuiPlainJSON(object[$0]!) }.joined(separator: ",") + "}"
    }
}
