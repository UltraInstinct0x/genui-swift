import Foundation
import SwiftUI

// MARK: - Shared avatar styling

/// The plugin's avatar palette and hash: a name picks one of eight colours, and its initials fill the circle.
enum GenuiAvatarStyle {
    static let palette: [Color] = [
        Color(red: 0.47, green: 0.42, blue: 0.90),
        Color(red: 0.40, green: 0.36, blue: 0.82),
        Color(red: 0.29, green: 0.56, blue: 0.93),
        Color(red: 0.25, green: 0.78, blue: 0.55),
        Color(red: 0.93, green: 0.67, blue: 0.23),
        Color(red: 0.92, green: 0.38, blue: 0.38),
        Color(red: 0.57, green: 0.53, blue: 0.95),
        Color(red: 0.48, green: 0.55, blue: 0.68),
    ]

    /// The plugin's hash: h = (h * 31 + charCode) mod 2^32, one of eight colours.
    static func color(for name: String) -> Color {
        var hash: UInt32 = 0
        for unit in name.utf16 {
            hash = hash &* 31 &+ UInt32(unit)
        }
        return palette[Int(hash % UInt32(palette.count))]
    }

    /// One initial, as an entity card shows it.
    static func initial(_ name: String) -> String {
        String(name.prefix(1)).uppercased()
    }

    /// First and last word initials, as a social post avatar shows them.
    static func initials(_ name: String) -> String {
        let words = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !words.isEmpty else { return "?" }
        if words.count > 1 {
            let first = words[0].prefix(1)
            let last = words[words.count - 1].prefix(1)
            return (String(first) + String(last)).uppercased()
        }
        return String(words[0].prefix(1)).uppercased()
    }
}

// MARK: - Blocks

/// A figure of cells in rows: a recursion ladder, equal parts, a lane grid. One node draws a whole diagram.
struct GenuiBlocksView: View {
    @Environment(\.genuiTheme) private var theme
    let blocks: GenuiBlocks

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title = blocks.title, !title.isEmpty {
                Text(genuiInline(title))
                    .font(theme.fonts.font(.callout).weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(blocks.rows.prefix(GenuiLimits.blocksRows).enumerated()), id: \.offset) { _, row in
                    rowView(row)
                }
            }
            if let caption = blocks.caption?.trimmingCharacters(in: .whitespacesAndNewlines), !caption.isEmpty {
                Text(genuiInline(caption))
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rowView(_ row: GenuiBlocks.Row) -> some View {
        let count = blocks.columns ?? max(1, min(GenuiLimits.blocksCells, row.cells.count))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: max(1, count))
        return HStack(alignment: .center, spacing: 10) {
            if let label = row.label, !label.isEmpty {
                Text(genuiInline(label))
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(minWidth: 44, alignment: .leading)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
                ForEach(Array(row.cells.prefix(count).enumerated()), id: \.offset) { _, cell in
                    if let cell {
                        cellView(cell, row: row)
                    } else {
                        // `null` is a blank lane slot: no dash, no fill.
                        Color.clear.frame(minHeight: 32)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func cellView(_ cell: GenuiBlocks.Cell, row: GenuiBlocks.Row) -> some View {
        let variant = row.variant ?? .fill
        VStack(spacing: 4) {
            Text(genuiInline(cell.text))
                .font(cellFont(variant: variant))
                .fontWeight(variant == .outline ? .semibold : .bold)
                .foregroundStyle(ink(cell: cell, row: row))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, variant == .plain && cell.tone == nil && cell.color == nil ? 2 : 4)
                .padding(.vertical, variant == .plain && cell.tone == nil && cell.color == nil ? 2 : 6)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(background(cell: cell, row: row, variant: variant), in: RoundedRectangle(cornerRadius: variant == .plain ? 10 : 6))
                .overlay {
                    if let stroke = stroke(cell: cell, row: row, variant: variant) {
                        RoundedRectangle(cornerRadius: variant == .plain ? 10 : 6)
                            .strokeBorder(stroke, lineWidth: 1)
                    }
                }
            if let sub = cell.sub, !sub.isEmpty {
                Text(genuiInline(sub))
                    .font(theme.fonts.font(.caption2))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
    }

    private func cellFont(variant: GenuiBlocks.Row.Variant) -> Font {
        variant == .plain
            ? theme.fonts.font(.title3)
            : theme.fonts.font(.caption)
    }

    private func toneColor(_ tone: GenuiBlocks.Cell.Tone) -> Color {
        switch tone {
        case .accent: theme.accent
        case .success: theme.success
        case .warning: theme.warning
        case .danger: theme.danger
        case .muted: .secondary
        }
    }

    private func ink(cell: GenuiBlocks.Cell, row: GenuiBlocks.Row) -> AnyShapeStyle {
        if let color = GenuiBlockInk.readable(on: cell.color) { return AnyShapeStyle(color) }
        if cell.color != nil { return AnyShapeStyle(.primary) }
        if cell.tone != nil { return AnyShapeStyle(.primary) }
        let variant = row.variant ?? .fill
        if variant != .fill { return AnyShapeStyle(.primary) }
        if let ink = GenuiBlockInk.readable(on: row.color) { return AnyShapeStyle(ink) }
        return AnyShapeStyle(.primary)
    }

    private func background(cell: GenuiBlocks.Cell, row: GenuiBlocks.Row, variant: GenuiBlocks.Row.Variant) -> Color {
        if let fill = genuiColor(cell.color) { return fill }
        if let tone = cell.tone { return toneColor(tone).opacity(0.28) }
        switch variant {
        case .plain: return .clear
        case .outline: return .clear
        case .fill:
            if let fill = genuiColor(row.color) { return fill }
            return theme.accent.opacity(0.28)
        }
    }

    private func stroke(cell: GenuiBlocks.Cell, row: GenuiBlocks.Row, variant: GenuiBlocks.Row.Variant) -> Color? {
        if cell.color != nil { return nil }
        if let tone = cell.tone {
            return variant == .plain ? nil : toneColor(tone).opacity(0.5)
        }
        switch variant {
        case .plain: return nil
        case .outline: return theme.border
        case .fill: return nil
        }
    }
}

/// Contrast-aware ink for opaque literal fills: WCAG relative luminance, the exact crossover at 0.179 where white
/// and near-black score the same. Contextual/translucent fills keep the host's primary ink.
enum GenuiBlockInk {
    static func readable(on raw: String?) -> Color? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespaces)
        var red: Double, green: Double, blue: Double
        if text.hasPrefix("#") {
            let digits = String(text.dropFirst())
            guard digits.allSatisfy(\.isHexDigit), digits.count == 3 || digits.count == 6 else { return nil }
            var value: UInt64 = 0
            guard Scanner(string: digits).scanHexInt64(&value) else { return nil }
            if digits.count == 3 {
                let r = (value >> 8) & 0xf, g = (value >> 4) & 0xf, b = value & 0xf
                red = Double(r * 17) / 255
                green = Double(g * 17) / 255
                blue = Double(b * 17) / 255
            } else {
                red = Double((value >> 16) & 0xff) / 255
                green = Double((value >> 8) & 0xff) / 255
                blue = Double(value & 0xff) / 255
            }
        } else {
            let lowered = text.lowercased()
            guard lowered.hasPrefix("rgb("), text.hasSuffix(")") else { return nil }
            let parts = text.dropFirst(4).dropLast().split(whereSeparator: { ", ".contains($0) }).map(String.init)
            guard parts.count == 3, let r = Double(parts[0]), let g = Double(parts[1]), let b = Double(parts[2]) else { return nil }
            red = min(255, max(0, r)) / 255
            green = min(255, max(0, g)) / 255
            blue = min(255, max(0, b)) / 255
        }
        func channel(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
        return luminance > 0.179 ? Color(red: 0.05, green: 0.05, blue: 0.05) : .white
    }
}

// MARK: - Entity card

/// A person, a place or a product with its facts. Static: the image URL is a placeholder (never fetched), the
/// source is a label, and the card's `actions` wait for the interaction wave.
struct GenuiEntityCardView: View {
    @Environment(\.genuiTheme) private var theme
    let card: GenuiEntityCard

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 5) {
                Text(genuiInline(card.name))
                    .font(theme.fonts.font(.callout).weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if let description = card.description, !description.isEmpty {
                    Text(genuiInline(description))
                        .font(theme.fonts.font(.subheadline))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !card.metadata.isEmpty {
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                        ForEach(Array(card.metadata.prefix(GenuiLimits.entityMetadata).enumerated()), id: \.offset) { _, fact in
                            GridRow(alignment: .firstTextBaseline) {
                                Text(genuiInline(fact.label))
                                    .foregroundStyle(.secondary)
                                    .gridColumnAlignment(.leading)
                                Text(genuiInline(fact.value))
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                    .font(theme.fonts.font(.caption))
                    .padding(.top, 2)
                }
                if card.href != nil {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right.square")
                            .font(theme.fonts.font(.caption2))
                        Text(genuiInline(card.sourceLabel ?? "Source"))
                            .font(theme.fonts.font(.caption))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(theme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var leading: some View {
        if card.image != nil {
            // A URL is present, and nothing is fetched: a neutral placeholder tile stands in for the picture.
            RoundedRectangle(cornerRadius: 10)
                .fill(theme.wash)
                .frame(width: 52, height: 52)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.border, lineWidth: 1))
                .overlay(Image(systemName: "photo").font(.system(size: 18)).foregroundStyle(.tertiary))
                .accessibilityLabel(card.imageAlt ?? "Image placeholder")
        } else {
            ZStack {
                Circle().fill(GenuiAvatarStyle.color(for: card.name))
                Text(GenuiAvatarStyle.initial(card.name))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Social text, counting and folding

/// Social preview helpers kept from the web renderer's own text measurement: entity colouring, X's weighted
/// character count (approximated in Swift) and LinkedIn's "see more" fold (an estimate, as on the web).
enum GenuiSocialText {
    enum XLevel { case ok, near, over }

    struct XStatus {
        var weightedLength: Int
        var limit: Int
        var remaining: Int
        var level: XLevel
        var permillage: Double
    }

    enum FoldCut { case chars, lines }

    struct LinkedInFold {
        var visible: String
        var truncated: Bool
        var visibleChars: Int
        var totalChars: Int
        var cutBy: FoldCut?
    }

    static let linkedInPostLimit = 3000

    // MARK: Entity colouring

    /// Plain text with URLs, @mentions and #hashtags coloured like the platforms. No Markdown, and no link
    /// attribute: the preview is text, not a way out to the network.
    static func attributed(_ raw: String, accent: Color) -> AttributedString {
        let text = raw.precomposedStringWithCanonicalMapping
        let ns = text as NSString
        var output = AttributedString()
        let urls = urlRanges(in: text)
        var cursor = 0
        let mentionPattern = try? NSRegularExpression(pattern: #"(^|[^\p{L}\p{N}_])([@#][\p{L}\p{N}_]+)"#)
        for url in urls {
            if url.location > cursor {
                let plain = ns.substring(with: NSRange(location: cursor, length: url.location - cursor))
                output += styledPlain(plain, accent: accent, pattern: mentionPattern)
            }
            let urlText = ns.substring(with: url)
            output += entity(xDisplayURL(urlText), accent: accent)
            cursor = url.location + url.length
        }
        if cursor < ns.length {
            output += styledPlain(ns.substring(with: NSRange(location: cursor, length: ns.length - cursor)), accent: accent, pattern: mentionPattern)
        }
        return output
    }

    private static func styledPlain(_ text: String, accent: Color, pattern: NSRegularExpression?) -> AttributedString {
        guard let pattern else { return AttributedString(text) }
        let ns = text as NSString
        var output = AttributedString()
        var cursor = 0
        for match in pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges > 2 else { continue }
            let entityRange = match.range(at: 2)
            if entityRange.location > cursor {
                output += AttributedString(ns.substring(with: NSRange(location: cursor, length: entityRange.location - cursor)))
            }
            output += entity(ns.substring(with: entityRange), accent: accent)
            cursor = entityRange.location + entityRange.length
        }
        if cursor < ns.length {
            output += AttributedString(ns.substring(with: NSRange(location: cursor, length: ns.length - cursor)))
        }
        return output
    }

    private static func entity(_ text: String, accent: Color) -> AttributedString {
        var piece = AttributedString(text)
        piece.foregroundColor = accent
        return piece
    }

    /// The URLs X auto-links: http(s) URLs or domain-like hosts, without trailing sentence punctuation.
    private static func urlRanges(in text: String) -> [NSRange] {
        let pattern = try? NSRegularExpression(pattern: #"(?i)(?<![\w@])(?:https?://[^\s]+|(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,24}(?::\d+)?(?:/[^\s]*)?)"#)
        guard let pattern else { return [] }
        let ns = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            var range = match.range
            // Trim trailing punctuation, but keep a closing parenthesis when it balances the URL's own.
            while range.length > 0 {
                let last = ns.substring(with: NSRange(location: range.location + range.length - 1, length: 1))
                if ".,;:!?\"'".contains(last) {
                    range.length -= 1
                } else if last == ")" {
                    let candidate = ns.substring(with: range)
                    if candidate.filter({ $0 == "(" }).count >= candidate.filter({ $0 == ")" }).count { break }
                    range.length -= 1
                } else if last == "]" || last == "}" {
                    range.length -= 1
                } else {
                    break
                }
            }
            return range.length > 0 ? range : nil
        }
    }

    /// How X shows a wrapped link: scheme and `www.` dropped, cut at 30 characters.
    static func xDisplayURL(_ raw: String) -> String {
        var text = raw
        if let range = text.range(of: #"^(?i)https?://(www\.)?"#, options: .regularExpression) {
            text.removeSubrange(range)
        }
        return text.count > 30 ? String(text.prefix(29)) + "…" : text
    }

    // MARK: X character counting

    /// X's counter for one post, approximating twitter-text's weights: a URL is 23, CJK and emoji are 2, the rest 1.
    static func xStatus(_ text: String, limit: Int = GenuiXPost.defaultLimit) -> XStatus {
        let normalized = text.precomposedStringWithCanonicalMapping
        let ns = normalized as NSString
        var weighted = 0
        var cursor = 0
        for range in urlRanges(in: normalized) {
            weighted += 23
            if range.location > cursor {
                weighted += plainWeight(ns.substring(with: NSRange(location: cursor, length: range.location - cursor)))
            }
            cursor = range.location + range.length
        }
        if cursor < ns.length {
            weighted += plainWeight(ns.substring(with: NSRange(location: cursor, length: ns.length - cursor)))
        }
        let remaining = limit - weighted
        let level: XLevel = remaining < 0 ? .over : remaining <= 20 ? .near : .ok
        let permillage = limit > 0 ? Double(weighted) / Double(limit) * 1000 : 0
        return XStatus(weightedLength: weighted, limit: limit, remaining: remaining, level: level, permillage: permillage)
    }

    private static func plainWeight(_ text: String) -> Int {
        var weight = 0
        for character in text {
            weight += isHeavy(character) ? 2 : 1
        }
        return weight
    }

    private static func isHeavy(_ character: Character) -> Bool {
        for scalar in character.unicodeScalars {
            let value = scalar.value
            if value >= 0x1100, value <= 0x115F { return true }
            if value >= 0x2E80, value <= 0xA4CF { return true }
            if value >= 0xAC00, value <= 0xD7A3 { return true }
            if value >= 0xF900, value <= 0xFAFF { return true }
            if value >= 0xFE30, value <= 0xFE4F { return true }
            if value >= 0xFF00, value <= 0xFF60 { return true }
            if value >= 0xFFE0, value <= 0xFFE6 { return true }
            if value >= 0x1F000, value <= 0x1FAFF { return true }
            if value >= 0x2600, value <= 0x27BF { return true }
            if value >= 0x20000, value <= 0x3FFFD { return true }
            if value == 0xFE0F { return true }
        }
        return false
    }

    // MARK: LinkedIn fold

    static func linkedInChars(_ text: String) -> Int {
        text.unicodeScalars.count
    }

    /// Where LinkedIn puts "…see more": about 3 rendered lines or a character budget, whichever runs out first.
    static func linkedInFold(_ raw: String, device: GenuiLinkedInPost.Device) -> LinkedInFold {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let chars = Array(normalized.unicodeScalars)
        let budget: (chars: Int, lines: Int, charsPerLine: Int) = device == .mobile ? (140, 3, 47) : (210, 3, 70)
        let totalChars = chars.count
        var linesLeft = budget.lines
        var index = 0
        var lineCut: Int?
        while index < chars.count {
            var end = index
            while end < chars.count, chars[end] != "\n" { end += 1 }
            let length = end - index
            let rendered = max(1, Int(ceil(Double(length) / Double(budget.charsPerLine))))
            if rendered > linesLeft {
                lineCut = index + linesLeft * budget.charsPerLine
                break
            }
            linesLeft -= rendered
            index = end + 1
            if linesLeft == 0 {
                if index < chars.count { lineCut = end }
                break
            }
        }
        let charCut: Int? = totalChars > budget.chars ? budget.chars : nil
        let rawCut = min(lineCut ?? Int.max, charCut ?? Int.max)
        if rawCut == Int.max || restIsBlank(chars, from: rawCut) {
            return LinkedInFold(visible: String(String.UnicodeScalarView(chars)), truncated: false, visibleChars: totalChars, totalChars: totalChars, cutBy: nil)
        }
        let cutBy: FoldCut = (lineCut != nil && lineCut! < (charCut ?? Int.max)) ? .lines : .chars
        let snapped = snapToWordBoundary(chars, cut: rawCut)
        let visible = trimTrailingSpace(String(String.UnicodeScalarView(chars[0..<snapped])))
        return LinkedInFold(visible: visible, truncated: true, visibleChars: visible.unicodeScalars.count, totalChars: totalChars, cutBy: cutBy)
    }

    private static func restIsBlank(_ chars: [UnicodeScalar], from: Int) -> Bool {
        guard from < chars.count else { return true }
        return chars[from...].allSatisfy { isSpace($0) }
    }

    private static func isSpace(_ scalar: UnicodeScalar) -> Bool {
        Character(scalar).isWhitespace || scalar == "\n" || scalar == "\r" || scalar == "\u{0B}" || scalar == "\u{0C}"
    }

    private static func snapToWordBoundary(_ chars: [UnicodeScalar], cut: Int) -> Int {
        if cut >= chars.count { return cut }
        if cut > 0, isSpace(chars[cut]) || isSpace(chars[cut - 1]) { return cut }
        var index = cut - 1
        while index > 0 {
            if isSpace(chars[index]) { return index }
            index -= 1
        }
        return cut
    }

    private static func trimTrailingSpace(_ text: String) -> String {
        String(text.reversed().drop(while: { $0.isWhitespace }).reversed())
    }

    static func foldNote(_ fold: LinkedInFold, device: GenuiLinkedInPost.Device, total: Int) -> String {
        let deviceName = device == .mobile ? "mobile" : "desktop"
        let budget = device == .mobile ? 140 : 210
        if fold.truncated {
            let reason = fold.cutBy == .lines ? "cut by the 3-line limit" : "cut by the character budget"
            return "≈ First \(fold.visibleChars) of \(total) characters visible before “see more” on \(deviceName) (estimate; LinkedIn doesn’t publish the cut-off. Modeled on about \(budget) characters or 3 lines: \(reason))."
        }
        return "≈ Whole post visible on \(deviceName) (\(total) characters, no “see more”; estimate, LinkedIn doesn’t publish the cut-off)."
    }
}

// MARK: - X post

/// A draft post or thread for X, as it will look: each post's text verbatim, its images as placeholders, its
/// weighted counter, and the thread line joining posts.
struct GenuiXPostView: View {
    @Environment(\.genuiTheme) private var theme
    let post: GenuiXPost

    private var limit: Int { post.limit ?? GenuiXPost.defaultLimit }

    var body: some View {
        let posts = Array(post.posts.prefix(GenuiLimits.xThreadPosts))
        let rejected = posts.filter { GenuiSocialText.xStatus($0.text, limit: limit).level == .over }.count
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(posts.enumerated()), id: \.offset) { index, entry in
                postRow(entry, isLast: index == posts.count - 1)
                    .padding(.bottom, index == posts.count - 1 ? 0 : 14)
            }
            if posts.count > 1, rejected > 0 {
                Text("\(posts.count) posts · X would reject \(rejected)")
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(theme.danger)
                    .padding(.top, 8)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(theme.border, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func postRow(_ entry: GenuiXPost.Post, isLast: Bool) -> some View {
        let handle = handleOf(post.author.handle)
        return HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle().fill(GenuiAvatarStyle.color(for: post.author.name))
                Text(GenuiAvatarStyle.initials(post.author.name))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(post.author.name)
                        .font(theme.fonts.font(.callout).weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if post.author.verified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(theme.fonts.font(.caption))
                            .foregroundStyle(theme.accent)
                            .accessibilityLabel("Verified account")
                    }
                    if let handle {
                        Text(handle)
                            .font(theme.fonts.font(.callout))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let timestamp = post.timestamp {
                        if handle != nil {
                            Text("·").font(theme.fonts.font(.callout)).foregroundStyle(.secondary)
                        }
                        Text(timestamp)
                            .font(theme.fonts.font(.callout))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                if !entry.text.isEmpty {
                    Text(GenuiSocialText.attributed(entry.text, accent: theme.accent))
                        .font(theme.fonts.font(.callout))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !entry.images.isEmpty {
                    GenuiSocialImageGrid(count: entry.images.count)
                }
                if let quote = entry.quote {
                    quoteView(quote)
                }
                HStack {
                    Spacer(minLength: 0)
                    GenuiXCounter(text: entry.text, limit: limit)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(alignment: .topLeading) {
            if !isLast {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(theme.border)
                        .frame(width: 2, height: max(0, proxy.size.height - 44))
                        .offset(x: 19, y: 44)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func quoteView(_ quote: GenuiXPost.Quote) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            let handle = handleOf(quote.handle)
            if quote.name != nil || handle != nil {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let name = quote.name {
                        Text(name)
                            .font(theme.fonts.font(.caption).weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                    if let handle {
                        Text(handle)
                            .font(theme.fonts.font(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Text(GenuiSocialText.attributed(quote.text, accent: theme.accent))
                .font(theme.fonts.font(.footnote))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Quoted post")
    }

    private func handleOf(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var text = raw.trimmingCharacters(in: .whitespaces)
        while text.hasPrefix("@") { text.removeFirst() }
        return text.isEmpty ? nil : "@\(text)"
    }
}

/// X's circular counter: the ring fills by weighted length / limit; amber in the last 20, red past the limit.
struct GenuiXCounter: View {
    @Environment(\.genuiTheme) private var theme
    let text: String
    let limit: Int

    var body: some View {
        let status = GenuiSocialText.xStatus(text, limit: limit)
        let color: Color = switch status.level {
        case .ok: theme.accent
        case .near: theme.warning
        case .over: theme.danger
        }
        let fraction = min(1, max(0, status.permillage / 1000))
        HStack(spacing: 5) {
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 18, height: 18)
            Text(status.level == .over ? "\(status.remaining)" : "\(status.weightedLength)/\(limit)")
                .font(theme.fonts.font(.caption2).monospacedDigit())
                .foregroundStyle(status.level == .over ? color : Color.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(for: status))
    }

    private func label(for status: GenuiSocialText.XStatus) -> String {
        switch status.level {
        case .over:
            let over = -status.remaining
            return over == 1 ? "1 character over the \(limit) limit" : "\(over) characters over the \(limit) limit"
        case .ok, .near:
            return text.isEmpty ? "Empty post: 0 / \(limit) characters" : "\(status.weightedLength) / \(limit) characters"
        }
    }
}

// MARK: - LinkedIn post

/// A draft post for LinkedIn, folded where the feed folds it (an estimate, opened locally) with its placeholder
/// images, decorative action row and the fold note the web preview shows.
struct GenuiLinkedInPostView: View {
    @Environment(\.genuiTheme) private var theme
    let post: GenuiLinkedInPost
    @State private var expanded = false

    var body: some View {
        let device = post.device ?? .desktop
        let fold = GenuiSocialText.linkedInFold(post.text, device: device)
        let total = GenuiSocialText.linkedInChars(post.text)
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                header
                textView(fold)
                if !post.images.isEmpty {
                    GenuiSocialImageGrid(count: post.images.count)
                }
                actionsRow
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(theme.border, lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(GenuiSocialText.foldNote(fold, device: device, total: total))
                    .font(theme.fonts.font(.caption2))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if total > GenuiSocialText.linkedInPostLimit {
                    Text("\(total) / \(GenuiSocialText.linkedInPostLimit) characters: over LinkedIn’s limit")
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(theme.danger)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                Circle().fill(GenuiAvatarStyle.color(for: post.author.name))
                Text(GenuiAvatarStyle.initials(post.author.name))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(post.author.name)
                    .font(theme.fonts.font(.callout).weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let headline = post.author.headline, !headline.isEmpty {
                    Text(headline)
                        .font(theme.fonts.font(.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 3) {
                    Text(post.timestamp ?? "1h")
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary)
                    Text("•").font(theme.fonts.font(.caption2)).foregroundStyle(.secondary)
                    Image(systemName: "globe")
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private func textView(_ fold: GenuiSocialText.LinkedInFold) -> some View {
        if fold.truncated, !expanded {
            Button {
                expanded = true
            } label: {
                Text(expandedText(fold))
                    .font(theme.fonts.font(.callout))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("See more")
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(GenuiSocialText.attributed(post.text, accent: theme.accent))
                    .font(theme.fonts.font(.callout))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if fold.truncated {
                    Button("show less") {
                        expanded = false
                    }
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(theme.accent)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func expandedText(_ fold: GenuiSocialText.LinkedInFold) -> AttributedString {
        var text = GenuiSocialText.attributed(fold.visible, accent: theme.accent)
        var more = AttributedString(" …see more")
        more.foregroundColor = theme.accent
        more.font = theme.fonts.font(.callout).weight(.medium)
        text += more
        return text
    }

    private var actionsRow: some View {
        VStack(spacing: 8) {
            Rectangle().fill(theme.border).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(["Like", "Comment", "Repost", "Send"], id: \.self) { label in
                    Text(label)
                        .font(theme.fonts.font(.caption))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Social image placeholders

/// Attached images as neutral placeholder tiles: the block's image URLs are validated when read, and never
/// fetched — the preview says a picture is there without reaching the network or showing where it points.
struct GenuiSocialImageGrid: View {
    @Environment(\.genuiTheme) private var theme
    let count: Int

    var body: some View {
        let tiles = Array(0..<min(count, GenuiLimits.socialImages))
        let columns = tiles.count == 1 ? 1 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 4) {
            ForEach(tiles, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 8)
                    .fill(theme.wash)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(theme.border, lineWidth: 1))
                    .overlay(
                        Image(systemName: "photo")
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                    )
                    .frame(height: tiles.count == 1 ? 110 : 84)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Attached images: \(tiles.count), not loaded")
    }
}
