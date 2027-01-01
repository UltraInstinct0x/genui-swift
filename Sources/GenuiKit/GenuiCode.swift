import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Puts text on the pasteboard, where the system keeps copies.
func genuiCopy(_ text: String) {
    #if canImport(UIKit)
    UIPasteboard.general.string = text
    #elseif canImport(AppKit)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}

// MARK: - Code

/// Code or a command to copy: a monospaced block, its language named quietly above when it has one.
struct GenuiCodeBlockView: View {
    let code: GenuiCode
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let lang = code.lang, !lang.isEmpty, lang.lowercased() != "dsh-ui" {
                Text(lang)
                    .font(theme.fonts.font(.caption2).weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
            }
            ScrollView(.horizontal) {
                Text(text)
                    .font(theme.fonts.font(.footnote).monospaced())
                    .padding(12)
                    .textSelection(.enabled)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.wash, in: .rect(cornerRadius: max(6, theme.cornerRadius - 2)))
        .overlay(RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 2)).strokeBorder(theme.border, lineWidth: 1))
    }

    /// A last line break is no line of its own, as the page draws it.
    private var text: String {
        code.code.hasSuffix("\n") ? String(code.code.dropLast()) : code.code
    }
}

// MARK: - JSON

/// Any JSON value as a folding tree: branches open to two levels, long lists page in, and the whole copies out.
struct GenuiJSONView: View {
    let json: GenuiJSON
    @Environment(\.genuiTheme) private var theme
    @State private var copied = false

    var body: some View {
        if json.value.isContainer {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text("JSON")
                        .font(theme.fonts.font(.caption))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button(copied ? "Copied" : "Copy JSON") {
                        genuiCopy(json.value.jsonString(pretty: true))
                        copied = true
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.2))
                            copied = false
                        }
                    }
                    .buttonStyle(.plain)
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(theme.accent)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                Divider()
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 0) {
                        GenuiJSONNode(value: json.value, name: nil, depth: 0)
                    }
                    .padding(12)
                    .textSelection(.enabled)
                }
                .scrollIndicators(.hidden)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.wash, in: .rect(cornerRadius: max(6, theme.cornerRadius - 4)))
            .overlay(RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 4)).strokeBorder(theme.border, lineWidth: 1))
        } else {
            Text(json.value.plainText)
                .font(theme.fonts.font(.callout).monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct GenuiJSONNode: View {
    let value: GenuiValue
    let name: String?
    let depth: Int
    @Environment(\.genuiTheme) private var theme
    @State private var open: Bool
    @State private var shown = 100

    init(value: GenuiValue, name: String?, depth: Int) {
        self.value = value
        self.name = name
        self.depth = depth
        _open = State(initialValue: depth < 2)
    }

    var body: some View {
        switch value {
        case .array, .object:
            branch
        default:
            row {
                keyText
                Text(value.jsonText).foregroundStyle(scalarColor)
            }
        }
    }

    private var branch: some View {
        let entries = value.entries
        let (from, to) = value.isArray ? ("[", "]") : ("{", "}")
        return VStack(alignment: .leading, spacing: 0) {
            if entries.isEmpty {
                row {
                    keyText
                    Text("\(from)\(to)")
                }
            } else {
                row {
                    Button {
                        open.toggle()
                    } label: {
                        HStack(spacing: 0) {
                            Text(open ? "▾" : "▸")
                                .frame(width: 14, alignment: .leading)
                                .foregroundStyle(.tertiary)
                            keyText
                            Text(open ? from : "\(from)… \(entries.count) …\(to)")
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(name.map { "\($0) " } ?? "")\(open ? "collapse" : "expand")")
                }
                if open {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(entries.prefix(shown).enumerated()), id: \.offset) { _, entry in
                            GenuiJSONNode(value: entry.value, name: entry.key, depth: depth + 1)
                        }
                        if entries.count > shown {
                            Button("+\(entries.count - shown)") { shown += 100 }
                                .buttonStyle(.plain)
                                .foregroundStyle(theme.accent)
                                .padding(.leading, 14)
                        }
                    }
                    .padding(.leading, 14)
                    row { Text(to) }
                }
            }
        }
    }

    @ViewBuilder private var keyText: some View {
        if let name {
            Text("\(name): ").foregroundStyle(.secondary)
        }
    }

    private var scalarColor: Color {
        switch value {
        case .string: theme.success
        case .number, .bool: theme.accent
        case .null: .secondary
        default: .primary
        }
    }

    private func row(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 0) { content() }
            .font(theme.fonts.font(.footnote).monospaced())
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Diff

/// A change to a file: its changed lines with a little of what is around them, long stretches folded.
struct GenuiDiffView: View {
    let diff: GenuiDiff

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(diff.diffs.enumerated()), id: \.offset) { _, change in
                GenuiDiffFileView(change: change)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GenuiDiffFileView: View {
    let change: GenuiDiff.Change
    @Environment(\.genuiTheme) private var theme
    @State private var whole = false
    private static let foldAt = 40

    var body: some View {
        let lines = GenuiLineDiff.lines(before: change.oldText ?? "", after: change.newText)
        let rows = GenuiLineDiff.hunks(lines)
        let shown = whole ? rows : Array(rows.prefix(Self.foldAt))
        let hidden = rows.count - shown.count
        let added = lines.compactMap { $0.kind == .add ? 1 : nil }.count
        let removed = lines.compactMap { $0.kind == .del ? 1 : nil }.count
        let shape = RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 4))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(change.path)
                    .font(theme.fonts.font(.caption).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Text("+\(added)").foregroundStyle(theme.success)
                Text("−\(removed)").foregroundStyle(theme.danger)
            }
            .font(theme.fonts.font(.caption))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            Divider()
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, row in
                        switch row {
                        case .gap:
                            Text("⋯")
                                .font(theme.fonts.font(.footnote).monospaced())
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 1)
                        case .line(let line):
                            lineView(line)
                        }
                    }
                }
                .padding(.vertical, 6)
                .textSelection(.enabled)
            }
            .scrollIndicators(.hidden)
            if rows.count > Self.foldAt {
                Divider()
                Button(whole ? "Collapse" : "\(hidden) more lines") { whole.toggle() }
                    .buttonStyle(.plain)
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.wash, in: shape)
        .overlay(shape.strokeBorder(theme.border, lineWidth: 1))
        .clipShape(shape)
    }

    private func lineView(_ line: GenuiDiffLine) -> some View {
        HStack(spacing: 0) {
            Text("\(line.after ?? line.before ?? 0)")
                .foregroundStyle(.tertiary)
                .frame(minWidth: 32, alignment: .trailing)
                .padding(.horizontal, 8)
            Text(sign(line.kind))
                .foregroundStyle(.secondary)
                .frame(width: 16, alignment: .leading)
            Text(line.text.isEmpty ? " " : line.text)
                .foregroundStyle(.primary)
                .padding(.trailing, 12)
            Spacer(minLength: 0)
        }
        .font(theme.fonts.font(.footnote).monospaced())
        .padding(.vertical, 1)
        .background(lineBackground(line.kind))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func sign(_ kind: GenuiDiffLine.Kind) -> String {
        switch kind {
        case .same: " "
        case .add: "+"
        case .del: "−"
        }
    }

    private func lineBackground(_ kind: GenuiDiffLine.Kind) -> Color {
        switch kind {
        case .same: .clear
        case .add: theme.success.opacity(0.14)
        case .del: theme.danger.opacity(0.14)
        }
    }
}

// MARK: - Reading values out

extension GenuiValue {
    var isContainer: Bool {
        switch self {
        case .array, .object: true
        default: false
        }
    }

    var isArray: Bool {
        if case .array = self { return true }
        return false
    }

    /// The child entries of a branch: array items by index, object members by key (sorted, so a drawing is stable).
    /// A scalar has none.
    var entries: [(key: String?, value: GenuiValue)] {
        switch self {
        case .array(let items):
            return items.map { (key: nil, value: $0) }
        case .object(let object):
            return object.keys.sorted().map { (key: $0, value: object[$0]!) }
        default:
            return []
        }
    }

    /// One scalar as JSON prints it: strings quoted and escaped, numbers plain, literals bare.
    var jsonText: String {
        switch self {
        case .string(let text): return Self.quoted(text)
        case .number(let number):
            if number == number.rounded(), abs(number) < 1e15 { return String(Int(number)) }
            return String(number)
        case .bool(let on): return on ? "true" : "false"
        case .null: return "null"
        case .array(let items): return "[" + items.map(\.jsonText).joined(separator: ",") + "]"
        case .object(let object):
            return "{" + object.keys.sorted().map { "\(Self.quoted($0)):\(object[$0]!.jsonText)" }.joined(separator: ",") + "}"
        }
    }

    /// A scalar root as the page prints it: a string bare, anything else as JSON.
    var plainText: String {
        if case .string(let text) = self { return text }
        return jsonText
    }

    /// The value written out as JSON, two spaces to a level when `pretty`.
    func jsonString(pretty: Bool) -> String {
        pretty ? prettyText(indent: 0) : jsonText
    }

    private func prettyText(indent: Int) -> String {
        let pad = String(repeating: "  ", count: indent)
        let inner = String(repeating: "  ", count: indent + 1)
        switch self {
        case .array(let items):
            if items.isEmpty { return "[]" }
            let body = items.map { inner + $0.prettyText(indent: indent + 1) }.joined(separator: ",\n")
            return "[\n\(body)\n\(pad)]"
        case .object(let object):
            if object.isEmpty { return "{}" }
            let body = object.keys.sorted().map { key in
                inner + Self.quoted(key) + ": " + object[key]!.prettyText(indent: indent + 1)
            }.joined(separator: ",\n")
            return "{\n\(body)\n\(pad)}"
        default:
            return jsonText
        }
    }

    static func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }
}
