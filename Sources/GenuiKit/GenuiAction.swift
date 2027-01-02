import Foundation

// MARK: - Action names

/// An action name as a block may carry it: trimmed, 1 to 64 characters of `[A-Za-z0-9_.-]`.
/// A name outside that shape is no action at all — a control that names itself with one cannot be pressed
/// (a newline in a name used to be able to forge `fields.*` lines in the message).
public enum GenuiActionName {
    public static let maxLength = 64

    /// The canonical name, or nil when the text is empty or holds anything but the allowed characters.
    public static func normalized(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return isValid(trimmed) ? trimmed : nil
    }

    /// Whether a trimmed name is a valid action name.
    public static func isValid(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf16.count <= maxLength else { return false }
        return name.unicodeScalars.allSatisfy { scalar in
            let value = scalar.value
            return (value >= 48 && value <= 57) // 0-9
                || (value >= 65 && value <= 90) // A-Z
                || (value >= 97 && value <= 122) // a-z
                || value == 95 || value == 46 || value == 45 // _ . -
        }
    }

    /// Read the `action` a node writes: a valid name, or absent / invalid.
    static func read(_ raw: String?, field: String = "action") -> (name: String?, invalid: Bool) {
        guard let raw else { return (nil, false) }
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return (nil, false) }
        if let valid = normalized(raw) { return (valid, false) }
        return (nil, true)
    }
}

// MARK: - Payload

/// A payload value in the order the block wrote it: `actText` flattens nested objects line by line,
/// so the order of fields is part of the message and is never left to a dictionary.
public indirect enum GenuiActionValue: Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([GenuiActionValue])
    case object([GenuiActionPayload.Field])

    /// A plain JSON value: object keys keep a deterministic order (dictionary order is not kept).
    public init(_ value: GenuiValue) {
        switch value {
        case .string(let text): self = .string(text)
        case .number(let number): self = .number(number)
        case .bool(let on): self = .bool(on)
        case .null: self = .null
        case .array(let items): self = .array(items.map(GenuiActionValue.init))
        case .object(let object):
            self = .object(object.keys.sorted().map { GenuiActionPayload.Field($0, GenuiActionValue(object[$0]!)) })
        }
    }

    /// The value as the block model carries it.
    public var genuiValue: GenuiValue {
        switch self {
        case .string(let text): return .string(text)
        case .number(let number): return .number(number)
        case .bool(let on): return .bool(on)
        case .null: return .null
        case .array(let items): return .array(items.map(\.genuiValue))
        case .object(let fields): return .object(Dictionary(fields.map { ($0.name, $0.value.genuiValue) }, uniquingKeysWith: { _, last in last }))
        }
    }
}

/// What a control sends with its action name: ordered named fields.
public struct GenuiActionPayload: Sendable, Equatable {
    public struct Field: Sendable, Equatable {
        public let name: String
        public let value: GenuiActionValue

        public init(_ name: String, _ value: GenuiActionValue) {
            self.name = name
            self.value = value
        }
    }

    public var fields: [Field]

    public init(_ fields: [Field] = []) {
        self.fields = fields
    }

    public init(_ pairs: [(String, GenuiValue)]) {
        fields = pairs.map { Field($0.0, GenuiActionValue($0.1)) }
    }

    public subscript(name: String) -> GenuiActionValue? {
        fields.first { $0.name == name }?.value
    }

    public var isEmpty: Bool { fields.isEmpty }
}

/// Where a press happened, kept for the host and never written into the message.
public struct GenuiActionOrigin: Sendable, Equatable {
    public var blockKey: String?
    public var itemID: String?
    public var fenceIndex: Int?
    public var nodePath: String?

    public init(blockKey: String? = nil, itemID: String? = nil, fenceIndex: Int? = nil, nodePath: String? = nil) {
        self.blockKey = blockKey
        self.itemID = itemID
        self.fenceIndex = fenceIndex
        self.nodePath = nodePath
    }
}

/// A press in a block as an envelope: the press id (also the message's `requestId`), the action name,
/// what the block holds, and where it came from.
public struct GenuiAction: Sendable, Equatable, Identifiable {
    /// One press. A retry re-sends the same action, so the same id reaches Pi and a retry is taken once.
    public let id: UUID
    public let name: String
    public let payload: GenuiActionPayload
    public let origin: GenuiActionOrigin?

    public init(id: UUID = UUID(), name: String, payload: GenuiActionPayload = GenuiActionPayload(), origin: GenuiActionOrigin? = nil) {
        self.id = id
        self.name = name
        self.payload = payload
        self.origin = origin
    }
}

/// What became of a press: sent, or failed with a short line the block shows beside itself.
public enum GenuiActionOutcome: Sendable, Equatable {
    case sent
    case failed(String)
}

/// The host's action handler: sends the action as the person's message and says what became of it.
public typealias GenuiActionHandler = @MainActor @Sendable (GenuiAction) async -> GenuiActionOutcome

// MARK: - Act text

/// The message a press sends: the web plugin's `actText` (`web/act.ts`), byte for byte.
///
/// `[genui-action] <name>`, then one line per value: nested objects flatten with dots, an empty object or array
/// is skipped, an array is one JSON line, a plain word stays as it is and anything else is JSON, so no value can
/// pass for a second line. `type` is dropped (which component it was is the model's business, not the message's).
/// Past 20 000 characters the text is cut and says how long it was.
public enum GenuiActText {
    public static let maxCharacters = 20_000

    public static func text(for action: GenuiAction) -> String {
        text(name: action.name, payload: action.payload)
    }

    public static func text(name: String, payload: GenuiActionPayload) -> String {
        var lines = ["[genui-action] \(name)"]
        for field in payload.fields where field.name != "type" {
            lines.append(contentsOf: linesOf(field.name, field.value))
        }
        let text = lines.joined(separator: "\n")
        let units = Array(text.utf16)
        guard units.count > maxCharacters else { return text }
        let cut = String(decoding: units.prefix(maxCharacters), as: UTF16.self)
        return "\(cut)\n… (cut: \(units.count) characters)"
    }

    private static func linesOf(_ name: String, _ value: GenuiActionValue) -> [String] {
        switch value {
        case .object(let fields):
            // Nothing filled in is nothing to say.
            guard !fields.isEmpty else { return [] }
            return fields.flatMap { linesOf("\(name).\($0.name)", $0.value) }
        case .array(let items):
            // The web skips any object with no keys, an empty array included.
            guard !items.isEmpty else { return [] }
            return ["\(name): \(shown(value))"]
        case .string, .number, .bool, .null:
            return ["\(name): \(shown(value))"]
        }
    }

    /// A value as it reads on one line: a plain word as it is, everything else as JSON.
    private static func shown(_ value: GenuiActionValue) -> String {
        if case .string(let text) = value {
            let plain = !text.isEmpty
                && text == text.trimmingCharacters(in: .whitespacesAndNewlines)
                && !text.contains("\"")
                && !text.contains("\n")
                && !text.contains("\r")
            if plain { return text }
        }
        return json(value)
    }

    /// `JSON.stringify` for the payload's own values: compact, keys in their written order, no escaped slashes.
    static func json(_ value: GenuiActionValue) -> String {
        switch value {
        case .string(let text): return jsonString(text)
        case .number(let number): return jsonNumber(number)
        case .bool(let on): return on ? "true" : "false"
        case .null: return "null"
        case .array(let items): return "[" + items.map(json).joined(separator: ",") + "]"
        case .object(let fields):
            return "{" + fields.map { jsonString($0.name) + ":" + json($0.value) }.joined(separator: ",") + "}"
        }
    }

    /// A JSON string as `JSON.stringify` writes it: the two quotes and the backslash escaped, control characters
    /// as `\b\f\n\r\t` or `\u00xx`, everything else (non-ASCII, a slash) as it is.
    static func jsonString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
        return out
    }

    /// A number as JavaScript prints it (`String(n)` / `JSON.stringify(n)`): whole numbers without a fraction,
    /// non-finite values as `null` in JSON, exponents without leading zeroes.
    static func jsonNumber(_ number: Double) -> String {
        guard number.isFinite else { return "null" }
        return normalizedNumber(number)
    }

    /// A number as JavaScript's `String(n)` prints it: whole numbers without a trailing `.0`, exponents without
    /// leading zeroes (`1e-7`, where Swift prints `1e-07`).
    static func normalizedNumber(_ number: Double) -> String {
        if number == 0 { return "0" }
        if number == number.rounded(), abs(number) < 1e15 { return String(Int64(number)) }
        var text = String(number)
        if let e = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            let head = text[..<e]
            var exponent = String(text[text.index(after: e)...])
            let sign: String
            if exponent.hasPrefix("+") { sign = "+"; exponent.removeFirst() }
            else if exponent.hasPrefix("-") { sign = "-"; exponent.removeFirst() }
            else { sign = "" }
            while exponent.count > 1, exponent.hasPrefix("0") { exponent.removeFirst() }
            text = "\(head)e\(sign)\(exponent)"
        }
        return text
    }
}

// MARK: - Payload builders

/// The payloads the interaction controls send, in the plugin's shapes (the `type` line is written here and
/// dropped by `GenuiActText`). Pim adds `label` to the bare toggles and radios so the agent can tell which one
/// was pressed.
public enum GenuiPayloadBuilder {
    public static func button(label: String) -> GenuiActionPayload {
        GenuiActionPayload([.init("type", .string("button")), .init("label", .string(label))])
    }

    public static func choices(question: String, selected: [String], mode: String) -> GenuiActionPayload {
        GenuiActionPayload([
            .init("question", .string(question)),
            .init("selected", .array(selected.map(GenuiActionValue.string))),
            .init("mode", .string(mode)),
        ])
    }

    public static func field(type: String, value: String, id: String? = nil, submit: Bool = false) -> GenuiActionPayload {
        var fields: [GenuiActionPayload.Field] = [.init("type", .string(type)), .init("value", .string(value))]
        if let id { fields.append(.init("id", .string(id))) }
        if submit { fields.append(.init("submit", .bool(true))) }
        return GenuiActionPayload(fields)
    }

    public static func input(value: String, id: String? = nil, submit: Bool = false) -> GenuiActionPayload {
        field(type: "input", value: value, id: id, submit: submit)
    }

    public static func textarea(value: String, id: String? = nil, submit: Bool = false) -> GenuiActionPayload {
        field(type: "textarea", value: value, id: id, submit: submit)
    }

    public static func select(value: String, id: String? = nil) -> GenuiActionPayload {
        field(type: "select", value: value, id: id)
    }

    public static func segmentedControl(value: String, id: String? = nil) -> GenuiActionPayload {
        field(type: "segmented-control", value: value, id: id)
    }

    public static func slider(value: Double, id: String? = nil) -> GenuiActionPayload {
        var fields: [GenuiActionPayload.Field] = [.init("type", .string("slider")), .init("value", .number(value))]
        if let id { fields.append(.init("id", .string(id))) }
        return GenuiActionPayload(fields)
    }

    public static func checkbox(checked: Bool, label: String? = nil) -> GenuiActionPayload {
        var fields: [GenuiActionPayload.Field] = [.init("type", .string("checkbox")), .init("checked", .bool(checked))]
        if let label { fields.append(.init("label", .string(label))) }
        return GenuiActionPayload(fields)
    }

    public static func switchToggle(checked: Bool, label: String? = nil) -> GenuiActionPayload {
        var fields: [GenuiActionPayload.Field] = [.init("type", .string("switch")), .init("checked", .bool(checked))]
        if let label { fields.append(.init("label", .string(label))) }
        return GenuiActionPayload(fields)
    }

    public static func radio(value: String, label: String? = nil) -> GenuiActionPayload {
        var fields: [GenuiActionPayload.Field] = [.init("type", .string("radio")), .init("value", .string(value))]
        if let label { fields.append(.init("label", .string(label))) }
        return GenuiActionPayload(fields)
    }

    /// `answers` and `fields` keep the order given; `total` and `answered` follow.
    public static func submit(answers: [GenuiActionPayload.Field], fields: [GenuiActionPayload.Field] = [], total: Int, answered: Int) -> GenuiActionPayload {
        var out: [GenuiActionPayload.Field] = [
            .init("type", .string("submit")),
            .init("answers", .object(answers)),
        ]
        if !fields.isEmpty { out.append(.init("fields", .object(fields))) }
        out.append(.init("total", .number(Double(total))))
        out.append(.init("answered", .number(Double(answered))))
        return GenuiActionPayload(out)
    }

    public static func submitReset(groups: [String]) -> GenuiActionPayload {
        GenuiActionPayload([
            .init("type", .string("submit-reset")),
            .init("groups", .array(groups.map(GenuiActionValue.string))),
        ])
    }
}
