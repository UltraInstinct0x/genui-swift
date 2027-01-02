import SwiftUI

/// A Generative UI block drawn natively: Pi Roam's `dsh-ui` fence as the app's own components.
///
/// Pass a block as the fence holds it (`raw:`) or as a whole JSON object (`specJSON:` / `spec:`), and with the host's
/// own palette and face in a `GenuiTheme`:
///
/// ```swift
/// GenuiView(raw: body, theme: .default)
/// ```
///
/// A block still being written stays the code it is; one that cannot be read says why, and keeps its code. A type this
/// library has no view for yet is named where it would have been drawn, never dropped in silence.
public struct GenuiView: View {
    enum Source {
        case raw(String)
        case spec(GenuiSpec)
        case invalid(raw: String, reason: String)
    }

    let source: Source
    var theme: GenuiTheme?
    var onAction: GenuiActionHandler?
    /// The message this block sits in (a transcript item's id), part of the state key so two blocks never share state.
    var itemID: String?
    /// This fence's index in the message, part of the state key.
    var fenceIndex: Int
    /// `itemId/fenceIndex:djb2(raw)`: the same body keeps its interaction state across redraws.
    var blockKey: String?
    /// A finished answer may use the plugin's tier-2 fence repair (missing closers, a mismatched bracket); a body
    /// still being written passes false so a half-written fence stays quiet code.
    var settled = true
    @Environment(\.genuiTheme) private var inheritedTheme
    @Environment(\.genuiAction) private var inheritedAction

    /// A `dsh-ui` fence's body, exactly as the answer wrote it. `settled` is false while the answer is still being
    /// written: only tier-1 repairs apply, so a half-written block stays quiet code. Pass the transcript item's
    /// `itemID` and the fence's `fenceIndex` so interaction state is keyed by `itemId/fenceIndex:hash(raw)`.
    public init(raw: String, settled: Bool = true, theme: GenuiTheme? = nil, itemID: String? = nil, fenceIndex: Int = 0, onAction: GenuiActionHandler? = nil) {
        source = .raw(raw)
        self.settled = settled
        self.theme = theme
        self.onAction = onAction
        self.itemID = itemID
        self.fenceIndex = fenceIndex
        self.blockKey = GenuiBlockKey.make(itemID: itemID ?? "", fenceIndex: fenceIndex, raw: raw)
    }

    /// A whole block as JSON (`{"items":[…]}`): read once; a block that cannot be read shows its code and why.
    public init(specJSON: String, theme: GenuiTheme? = nil, itemID: String? = nil, fenceIndex: Int = 0, onAction: GenuiActionHandler? = nil) {
        switch GenuiFence.parse(specJSON, settled: true) {
        case .spec(let spec): source = .spec(spec)
        case .empty: source = .spec(GenuiSpec())
        case .writing: source = .invalid(raw: specJSON, reason: "This block is not finished JSON, so it is shown as code.")
        case .invalid(let reason): source = .invalid(raw: specJSON, reason: reason)
        }
        self.theme = theme
        self.onAction = onAction
        self.itemID = itemID
        self.fenceIndex = fenceIndex
        self.blockKey = GenuiBlockKey.make(itemID: itemID ?? "", fenceIndex: fenceIndex, raw: specJSON)
    }

    /// A block already read into its model. `blockKey` names its interaction state when a host keeps a shared store.
    public init(spec: GenuiSpec, theme: GenuiTheme? = nil, blockKey: String? = nil, onAction: GenuiActionHandler? = nil) {
        source = .spec(spec)
        self.theme = theme
        self.onAction = onAction
        self.itemID = nil
        self.fenceIndex = 0
        self.blockKey = blockKey
    }

    public var body: some View {
        Group {
            switch source {
            case .raw(let raw):
                GenuiFenceView(raw: raw, settled: settled, blockKey: blockKey)
            case .spec(let spec):
                GenuiBlockView(spec: spec, blockKey: blockKey)
            case .invalid(let raw, let reason):
                VStack(alignment: .leading, spacing: 8) {
                    GenuiNote(text: reason, icon: "exclamationmark.triangle")
                    GenuiCodeView(raw: raw)
                }
            }
        }
        .environment(\.genuiTheme, theme ?? inheritedTheme)
        .environment(\.genuiAction, onAction ?? inheritedAction)
    }
}

/// One `dsh-ui` block in an answer. A block still being written, or one that cannot be read, stays the code it is;
/// anything else the library draws itself, component by component.
struct GenuiFenceView: View {
    let raw: String
    /// A settled answer may use the plugin's tier-2 fence repair; a body still being written stays quiet code.
    var settled = false
    var blockKey: String?

    var body: some View {
        switch GenuiFence.parse(raw, settled: settled) {
        case .spec(let spec):
            GenuiBlockView(spec: spec, blockKey: blockKey)
        case .empty:
            EmptyView()
        case .writing:
            GenuiCodeView(raw: raw)
        case .invalid(let reason):
            VStack(alignment: .leading, spacing: 8) {
                GenuiNote(text: reason, icon: "exclamationmark.triangle")
                GenuiCodeView(raw: raw)
            }
        }
    }
}

/// The block's own code, as a Markdown code block draws it.
private struct GenuiCodeView: View {
    @Environment(\.genuiTheme) private var theme
    let raw: String

    var body: some View {
        ScrollView(.horizontal) {
            Text(raw).font(theme.fonts.font(.footnote).monospaced()).padding(12)
        }
        .scrollIndicators(.hidden)
        .background(theme.wash, in: .rect(cornerRadius: max(6, theme.cornerRadius - 2)))
    }
}

/// A block's components, top to bottom, under its title when it has one.
public struct GenuiBlockView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiAction) private var inheritedAction
    @Environment(\.genuiInteractionStore) private var inheritedStore
    @State private var localStore = GenuiInteractionStore()
    @State private var localKey = GenuiBlockKey.make(itemID: "spec", fenceIndex: 0, raw: UUID().uuidString)
    @Environment(\.genuiController) private var inheritedController
    let spec: GenuiSpec
    var customTheme: GenuiTheme?
    var onAction: GenuiActionHandler?
    var blockKey: String?

    public init(spec: GenuiSpec, theme: GenuiTheme? = nil, blockKey: String? = nil, onAction: GenuiActionHandler? = nil) {
        self.spec = spec
        customTheme = theme
        self.onAction = onAction
        self.blockKey = blockKey
    }

    public var body: some View {
        let handler = onAction ?? inheritedAction
        let store = inheritedStore ?? localStore
        let controller = inheritedController ?? store.controller(forKey: blockKey ?? localKey, spec: spec)
        let display = controller.resolvedSpec
        VStack(alignment: .leading, spacing: display.gap ?? 10) {
            if let title = display.title, !title.isEmpty {
                Text(genuiInline(title))
                    .font(theme.fonts.font(.footnote).weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(display.items.enumerated()), id: \.offset) { index, node in
                GenuiNodeView(node: node, path: "\(index)")
            }
            if let failure = controller.failure {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    GenuiNote(text: failure, icon: "exclamationmark.triangle")
                    if controller.failedAction != nil {
                        Button("Retry") {
                            Task { await controller.retry(handler: handler) }
                        }
                        .buttonStyle(.plain)
                        .font(theme.fonts.font(.footnote).weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .disabled(handler == nil || controller.isSending)
                        .accessibilityLabel("Retry sending the action")
                    }
                }
            }
            if controller.isSending {
                Text("Sending…")
                    .font(theme.fonts.font(.footnote))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Sending")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.genuiTheme, customTheme ?? theme)
        .environment(\.genuiAction, handler)
        .environment(\.genuiController, controller)
    }
}

/// One node: its body, plus the layout gate every node carries. `when` hides the node while its condition fails;
/// `enableWhen` keeps it on screen, dimmed, with the reason it waits. With no field state (nothing in the block is
/// answered here yet) conditions are not read, and the node stays visible, as it does on the web without state.
struct GenuiNodeView: View {
    @Environment(\.genuiController) private var controller
    let node: GenuiNode
    var depth = 0
    var path = ""
    var state: [String: GenuiValue]?

    private func holds(_ when: GenuiWhen) -> Bool {
        if let controller { return controller.evaluateWhen(when) }
        return when.holds(in: state)
    }

    var body: some View {
        if let when = node.when, !holds(when) {
            EmptyView()
        } else if let enableWhen = node.enableWhen, !holds(enableWhen) {
            VStack(alignment: .leading, spacing: 4) {
                content.opacity(0.45).allowsHitTesting(false)
                GenuiNote(text: node.disabledReason ?? "Waiting for another field", icon: "lock")
            }
        } else {
            content
        }
    }

    @ViewBuilder private var content: some View {
        switch node.body {
        case .text(let text): GenuiTextView(text: text)
        case .row(let row): GenuiRowView(row: row, depth: depth, path: path)
        case .col(let col): GenuiColView(col: col, depth: depth, path: path)
        case .grid(let grid): GenuiGridView(grid: grid, depth: depth, path: path)
        case .card(let card): GenuiCardView(card: card, depth: depth, path: path)
        case .stat(let stat): GenuiStatView(stat: stat)
        case .list(let list): GenuiListView(list: list, depth: depth, path: path)
        case .table(let table): GenuiTableView(table: table, depth: depth, path: path)
        case .callout(let callout): GenuiCalloutView(callout: callout)
        case .badge(let badge): GenuiBadgeChip(label: badge.label, tone: badge.tone, icon: badge.icon)
        case .keyValue(let keyValue): GenuiKeyValueView(keyValue: keyValue)
        case .divider(let divider): GenuiDividerView(divider: divider)
        case .spacer: GenuiSpacerView()
        case .arrow(let arrow): GenuiArrowView(arrow: arrow)
        case .hero(let hero): GenuiHeroView(hero: hero)
        case .progress(let progress): GenuiProgressView(progress: progress)
        case .avatar(let avatar): GenuiAvatarView(avatar: avatar)
        case .timeline(let timeline): GenuiTimelineView(timeline: timeline)
        case .steps(let steps): GenuiStepsView(steps: steps)
        case .breadcrumb(let breadcrumb): GenuiBreadcrumbView(breadcrumb: breadcrumb)
        case .icon(let icon): GenuiIconView(icon: icon)
        case .code(let code): GenuiCodeBlockView(code: code)
        case .json(let json): GenuiJSONView(json: json)
        case .diff(let diff): GenuiDiffView(diff: diff)
        case .fileTree(let tree): GenuiFileTreeView(tree: tree)
        case .blocks(let blocks): GenuiBlocksView(blocks: blocks)
        case .chart(let chart): GenuiChartView(chart: chart)
        case .plot(let plot): GenuiPlotView(plot: plot)
        case .entityCard(let card): GenuiEntityCardView(card: card)
        case .xPost(let post): GenuiXPostView(post: post)
        case .linkedInPost(let post): GenuiLinkedInPostView(post: post)
        case .button(let button): GenuiButtonView(node: button, path: path)
        case .choices(let choices): GenuiChoicesView(node: choices, path: path)
        case .input(let input): GenuiInputView(node: input, path: path)
        case .textarea(let textarea): GenuiTextareaView(node: textarea, path: path)
        case .editor(let editor): GenuiEditorView(node: editor, path: path)
        case .select(let select): GenuiSelectView(node: select, path: path)
        case .segmentedControl(let control): GenuiSegmentedControlView(node: control, path: path)
        case .datePicker(let picker): GenuiDatePickerView(node: picker, path: path)
        case .slider(let slider): GenuiSliderView(node: slider, path: path)
        case .checkbox(let checkbox): GenuiCheckboxView(node: checkbox, path: path)
        case .radio(let radio): GenuiRadioView(node: radio, path: path)
        case .submit(let submit): GenuiSubmitView(node: submit, path: path)
        case .tabs(let tabs): GenuiTabsView(node: tabs, depth: depth, path: path)
        case .accordion(let accordion): GenuiAccordionView(node: accordion, depth: depth, path: path)
        case .popover(let popover): GenuiPopoverView(node: popover)
        case .copy(let copy): GenuiCopyView(node: copy)
        case .link(let link): GenuiLinkView(node: link)
        case .unsupported(let type): GenuiUnsupportedView(type: type)
        }
    }
}

// MARK: - Text

struct GenuiTextView: View {
    @Environment(\.genuiTheme) private var theme
    let text: GenuiText

    var body: some View {
        Text(genuiInline(text.content))
            .font(font)
            .foregroundStyle(tone ?? (text.size == .muted || text.size == .caption ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary)))
            .multilineTextAlignment(textAlign)
            .frame(maxWidth: .infinity, alignment: alignment)
    }

    private var font: Font {
        let base: Font = switch text.size {
        case .display: theme.fonts.font(.largeTitle).weight(.bold)
        case .h1: theme.fonts.font(.title).weight(.bold)
        case .h2: theme.fonts.font(.title2).weight(.semibold)
        case .h3: theme.fonts.font(.title3).weight(.semibold)
        case .body: theme.fonts.font(.body)
        case .muted: theme.fonts.font(.callout)
        case .caption: theme.fonts.font(.footnote)
        }
        return text.mono ? base.monospaced() : base
    }

    private var tone: AnyShapeStyle? {
        switch text.tone {
        case .danger: AnyShapeStyle(theme.danger)
        case .success: AnyShapeStyle(theme.success)
        case .warning: AnyShapeStyle(theme.warning)
        case .info: AnyShapeStyle(theme.accent)
        case .muted: AnyShapeStyle(.secondary)
        case nil: nil
        }
    }

    private var textAlign: TextAlignment {
        switch effectiveAlign {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }

    private var alignment: Alignment {
        switch effectiveAlign {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }

    private var effectiveAlign: GenuiText.Align { text.align ?? .left }
}

// MARK: - Layout

/// A share of a row: a column's `width` in percent, or a card taking the rest (as cards do on the web).
struct GenuiRowItem: LayoutValueKey, Equatable {
    var percent: Double?
    var grows: Bool

    static let defaultValue = GenuiRowItem(percent: nil, grows: false)
}

/// A row's children side by side: `justify` places them, `wrap` moves what does not fit to the next line, and a
/// column's `width` claims its share of the line.
struct GenuiRowLayout: Layout {
    var spacing: CGFloat = 8
    var justify: GenuiRow.Justify = .start
    var wrap = false
    var spacer = false

    private struct Lines {
        var widths: [CGFloat]
        var heights: [CGFloat]
        /// Each item's x in the row and the line it sits on.
        var xs: [CGFloat]
        var lineOf: [Int]
        var lineTops: [CGFloat]
        var lineHeights: [CGFloat]
        var used: CGFloat
        var height: CGFloat
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let lines = arrange(subviews, in: width)
        return CGSize(width: width.isFinite ? width : lines.used, height: lines.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lines = arrange(subviews, in: bounds.width)
        for (index, subview) in subviews.enumerated() {
            let height = lines.heights[index]
            let line = lines.lineOf[index]
            // A row centres its children on the line, as the web's `align-items: center` does.
            let y = bounds.minY + lines.lineTops[line] + (lines.lineHeights[line] - height) / 2
            subview.place(at: CGPoint(x: bounds.minX + lines.xs[index], y: y), anchor: .topLeading, proposal: ProposedViewSize(width: lines.widths[index], height: height))
        }
    }

    private func arrange(_ subviews: Subviews, in width: CGFloat) -> Lines {
        let count = subviews.count
        guard count > 0 else { return Lines(widths: [], heights: [], xs: [], lineOf: [], lineTops: [0], lineHeights: [0], used: 0, height: 0) }
        let items = subviews.map { $0[GenuiRowItem.self] }
        let gaps = CGFloat(count - 1) * spacing

        // Intrinsic widths first: what each child asks for on its own.
        let intrinsic: [CGFloat] = subviews.map { $0.sizeThatFits(.unspecified).width }
        var widths = intrinsic

        if width.isFinite {
            var fixed: CGFloat = 0
            var growers: [Int] = []
            for index in 0..<count {
                if let percent = items[index].percent {
                    widths[index] = max(0, min(CGFloat(percent), 100)) / 100 * width
                    fixed += widths[index]
                } else if items[index].grows {
                    growers.append(index)
                    fixed += intrinsic[index]
                } else {
                    fixed += intrinsic[index]
                }
            }
            var space = width - fixed - gaps
            if space > 0, !growers.isEmpty {
                let share = space / CGFloat(growers.count)
                for index in growers { widths[index] = intrinsic[index] + share }
                space = 0
            }
            // Over-full: the children that asked for their own width give way together.
            if space < 0 {
                let absorbable = (0..<count).filter { items[$0].percent == nil }
                let total = absorbable.reduce(0) { $0 + intrinsic[$1] }
                if total > 0 {
                    let factor = max(0, (total + space) / total)
                    for index in absorbable { widths[index] = intrinsic[index] * factor }
                }
            }
        }
        // Lines: one, or as many as `wrap` needs.
        var starts: [[Int]] = [[]]
        var lineUsed: [CGFloat] = [0]
        for index in 0..<count {
            let needed = widths[index] + (starts[starts.count - 1].isEmpty ? 0 : spacing)
            if wrap, width.isFinite, !starts[starts.count - 1].isEmpty, lineUsed[starts.count - 1] + needed > width + 0.5 {
                starts.append([index])
                lineUsed.append(widths[index])
            } else {
                starts[starts.count - 1].append(index)
                lineUsed[starts.count - 1] += needed
            }
        }

        // Where each line's children start: `justify` places them within the width.
        var xs = [CGFloat](repeating: 0, count: count)
        var heights = [CGFloat](repeating: 0, count: count)
        var lineOf = [Int](repeating: 0, count: count)
        var lineTops: [CGFloat] = []
        var lineHeights: [CGFloat] = []
        var top: CGFloat = 0
        for (lineIndex, indices) in starts.enumerated() {
            for index in indices { lineOf[index] = lineIndex }
            let content = lineUsed[lineIndex]
            let free = width.isFinite ? max(0, width - content) : 0
            var x: CGFloat = 0
            var gap = spacing
            switch justify {
            case .center: x = free / 2
            case .end: x = free
            case .between: gap = indices.count > 1 ? spacing + free / CGFloat(indices.count - 1) : spacing
            case .start: break
            }
            var height: CGFloat = 0
            for (position, index) in indices.enumerated() {
                heights[index] = subviews[index].sizeThatFits(ProposedViewSize(width: widths[index], height: nil)).height
                height = max(height, heights[index])
                xs[index] = x
                x += widths[index] + (position < indices.count - 1 ? gap : 0)
            }
            lineTops.append(top)
            lineHeights.append(height)
            top += height + (lineIndex < starts.count - 1 ? spacing : 0)
        }
        return Lines(widths: widths, heights: heights, xs: xs, lineOf: lineOf, lineTops: lineTops, lineHeights: lineHeights, used: lineUsed.max() ?? 0, height: top)
    }
}

extension String {
    /// A child node's path under this container's path.
    func genuiChild(_ index: Int) -> String {
        isEmpty ? "\(index)" : "\(self).\(index)"
    }
}

struct GenuiRowView: View {
    let row: GenuiRow
    var depth = 0
    var path = ""

    var body: some View {
        GenuiRowLayout(spacing: 8, justify: row.justify ?? .start, wrap: row.wrap, spacer: row.spacer) {
            ForEach(Array(row.items.enumerated()), id: \.offset) { index, child in
                GenuiNodeView(node: child, depth: depth + 1, path: path.genuiChild(index))
                    .layoutValue(key: GenuiRowItem.self, value: GenuiRowItem(percent: child.share, grows: child.grows))
            }
            if row.spacer {
                Color.clear.layoutValue(key: GenuiRowItem.self, value: GenuiRowItem(percent: nil, grows: true))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension GenuiNode {
    /// Its width as a share of its row, when it is a column with `width`.
    var share: Double? {
        if case .col(let col) = body { return col.width }
        return nil
    }

    /// Whether it takes the rest of its row: a card and a spacer do, as on the web.
    var grows: Bool {
        switch body {
        case .card, .spacer: return true
        default: return false
        }
    }
}

struct GenuiColView: View {
    let col: GenuiCol
    var depth = 0
    var path = ""

    var body: some View {
        VStack(alignment: .leading, spacing: col.gap ?? 8) {
            ForEach(Array(col.items.enumerated()), id: \.offset) { index, child in
                GenuiNodeView(node: child, depth: depth + 1, path: path.genuiChild(index))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GenuiGridView: View {
    let grid: GenuiGrid
    var depth = 0
    var path = ""

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: max(1, min(grid.cols, GenuiLimits.gridColumns))), alignment: .leading, spacing: 10) {
            ForEach(Array(grid.items.enumerated()), id: \.offset) { index, child in
                GenuiNodeView(node: child, depth: depth + 1, path: path.genuiChild(index))
                    .gridCellColumns(min(max(child.span ?? 1, 1), max(1, grid.cols)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Card, stat, badge

struct GenuiCardView: View {
    @Environment(\.genuiTheme) private var theme
    let card: GenuiCard
    var depth = 0
    var path = ""

    var body: some View {
        if card.items.isEmpty {
            // No box around nothing: a titled card with no children is its title said plainly.
            VStack(alignment: .leading, spacing: 2) {
                if let eyebrow = card.eyebrow { eyebrowText(eyebrow) }
                if let title = card.title { titleText(title) }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let eyebrow = card.eyebrow { eyebrowText(eyebrow) }
                if let title = card.title { titleText(title) }
                ForEach(Array(card.items.enumerated()), id: \.offset) { index, child in
                    GenuiNodeView(node: child, depth: depth + 1, path: path.genuiChild(index))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(wash, in: .rect(cornerRadius: theme.cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(border, lineWidth: 1))
        }
    }

    private var toneColor: Color? {
        if let accent = genuiColor(card.accent) { return accent }
        switch card.tone {
        case .info: return theme.accent
        case .success: return theme.success
        case .warning: return theme.warning
        case .danger: return theme.danger
        case nil: return nil
        }
    }

    private var wash: Color {
        guard !card.flat, let toneColor else { return theme.surface }
        return toneColor.opacity(0.09)
    }

    private var border: Color {
        guard let toneColor else { return theme.border }
        return toneColor.opacity(card.flat ? 0.18 : 0.28)
    }

    private func eyebrowText(_ text: String) -> some View {
        Text(genuiInline(text))
            .font(theme.fonts.font(.caption).weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.secondary)
    }

    private func titleText(_ text: String) -> some View {
        Text(genuiInline(text))
            .font(theme.fonts.font(.callout).weight(.semibold))
            .foregroundStyle(toneColor.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
    }
}

struct GenuiStatView: View {
    @Environment(\.genuiTheme) private var theme
    let stat: GenuiStat

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(genuiInline(stat.label))
                .font(theme.fonts.font(.caption).weight(.semibold))
                .textCase(.uppercase)
                .kerning(0.4)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(stat.value)
                    .font((stat.hero ? theme.fonts.font(.largeTitle) : theme.fonts.font(.title2)).weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                if let delta = stat.delta { deltaText(delta) }
            }
            if let spark = stat.spark {
                GenuiSparkline(values: spark, line: theme.accent)
                    .frame(height: 24)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.wash, in: .rect(cornerRadius: theme.cornerRadius))
        .accessibilityElement(children: .combine)
    }

    private func deltaText(_ delta: String) -> some View {
        let color = stat.falling ? theme.danger : theme.success
        return Text(genuiInline(delta))
            .font(theme.fonts.font(.footnote).weight(.medium).monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(color.opacity(0.14), in: .rect(cornerRadius: 5))
    }
}

/// A trend line in a 96 × 24 box stretched to its width: the area wash, the line, and its last point.
struct GenuiSparkline: View {
    let values: [Double]
    let line: Color

    /// The line's points in the view's box: the web's max - min || 1, so a flat series is finite (never NaN).
    static func points(values: [Double], size: CGSize, pad: CGFloat = 3) -> [CGPoint] {
        guard values.count >= 2 else { return [] }
        let low = values.min() ?? 0
        let span = (values.max() ?? 0) - low
        let scale = span == 0 ? 1 : span
        let step = (size.width - pad * 2) / CGFloat(values.count - 1)
        return values.enumerated().map { index, value in
            CGPoint(x: pad + CGFloat(index) * step, y: size.height - pad - CGFloat((value - low) / scale) * (size.height - pad * 2))
        }
    }

    var body: some View {
        Canvas { context, size in
            guard values.count >= 2 else { return }
            let pad: CGFloat = 3
            let points = Self.points(values: values, size: size, pad: pad)
            guard let first = points.first, let last = points.last else { return }
            var area = Path()
            area.move(to: CGPoint(x: first.x, y: size.height - pad))
            for point in points { area.addLine(to: point) }
            area.addLine(to: CGPoint(x: last.x, y: size.height - pad))
            area.closeSubpath()
            context.fill(area, with: .color(line.opacity(0.14)))
            var path = Path()
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
            context.stroke(path, with: .color(line), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)), with: .color(line))
        }
        .accessibilityHidden(true)
    }
}

struct GenuiBadgeChip: View {
    @Environment(\.genuiTheme) private var theme
    let label: String
    var tone: GenuiBadge.Tone?
    var icon: String?

    var body: some View {
        HStack(spacing: 4) {
            if let icon, !icon.isEmpty { Text(icon) }
            Text(genuiInline(label))
        }
        .font(theme.fonts.font(.caption).weight(.medium))
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 2)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 1))
        .fixedSize(horizontal: true, vertical: false)
    }

    private var color: Color {
        switch tone {
        case .success: theme.success
        case .warn: theme.warning
        case .danger: theme.danger
        case .accent: theme.accent
        case nil: Color.secondary
        }
    }
}

// MARK: - Callout, key-value, list

struct GenuiCalloutView: View {
    @Environment(\.genuiTheme) private var theme
    let callout: GenuiCallout

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(theme.fonts.font(.callout).weight(.semibold))
                .foregroundStyle(color)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                if let title = callout.title, !title.isEmpty {
                    Text(genuiInline(title))
                        .font(theme.fonts.font(.callout).weight(.semibold))
                        .foregroundStyle(color)
                }
                Text(genuiInline(callout.content))
                    .font(theme.fonts.font(.callout))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.10), in: .rect(cornerRadius: theme.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(color.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch callout.tone {
        case .info: theme.accent
        case .success: theme.success
        case .warning: theme.warning
        case .error: theme.danger
        }
    }

    private var icon: String {
        switch callout.tone {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "exclamationmark.octagon.fill"
        }
    }
}

struct GenuiKeyValueView: View {
    @Environment(\.genuiTheme) private var theme
    let keyValue: GenuiKeyValue

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
            ForEach(Array(keyValue.pairs.enumerated()), id: \.offset) { _, pair in
                GridRow(alignment: .firstTextBaseline) {
                    Text(genuiInline(pair.key))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(genuiInline(pair.value))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .font(theme.fonts.font(.subheadline))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GenuiListView: View {
    @Environment(\.genuiTheme) private var theme
    let list: GenuiList
    var depth = 0
    var path = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(list.items.enumerated()), id: \.offset) { index, item in
                switch item {
                case .text(let text):
                    point(Text(genuiInline(text)))
                case .entry(let title, let desc):
                    point(VStack(alignment: .leading, spacing: 2) {
                        Text(genuiInline(title)).foregroundStyle(.primary)
                        if let desc, !desc.isEmpty {
                            Text(genuiInline(desc)).font(theme.fonts.font(.subheadline)).foregroundStyle(.secondary)
                        }
                    })
                case .node(let node):
                    GenuiNodeView(node: node, depth: depth + 1, path: path.genuiChild(index))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func point(_ content: some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•").foregroundStyle(.secondary)
            content
        }
        .font(theme.fonts.font(.callout))
    }
}

// MARK: - Table

struct GenuiTableView: View {
    @Environment(\.genuiTheme) private var theme
    let table: GenuiTable
    var depth = 0
    var path = ""
    @State private var sort: Sort?
    @State private var expanded: Set<Int> = []

    private struct Sort: Equatable {
        var column: Int
        var ascending: Bool
    }

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow(alignment: .firstTextBaseline) {
                    ForEach(table.columns.indices, id: \.self) { column in
                        header(column)
                    }
                }
                Divider().gridCellUnsizedAxes(.horizontal)
                ForEach(Array(rows.enumerated()), id: \.offset) { position, row in
                    rowView(row, index: position)
                    if position < rows.count - 1 || table.hasTotals {
                        Divider().gridCellUnsizedAxes(.horizontal)
                    }
                }
                if table.hasTotals {
                    GridRow(alignment: .firstTextBaseline) { totalRow }
                }
            }
            .font(theme.fonts.font(.subheadline))
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The rows as shown: sections kept whole, and each section's rows in the column the reader chose.
    private var rows: [(row: [GenuiTable.Cell], index: Int)] {
        var sections: [(header: (row: [GenuiTable.Cell], index: Int)?, children: [(row: [GenuiTable.Cell], index: Int)])] = []
        for (index, row) in table.rows.enumerated() {
            if table.isGroupRow(row) {
                sections.append((header: (row, index), children: []))
            } else {
                if sections.isEmpty { sections.append((header: nil, children: [])) }
                sections[sections.count - 1].children.append((row, index))
            }
        }
        var out: [(row: [GenuiTable.Cell], index: Int)] = []
        for section in sections {
            if let header = section.header { out.append(header) }
            let children: [(row: [GenuiTable.Cell], index: Int)]
            if let sort {
                children = section.children.sorted { left, right in
                    compare(left.row, right.row, column: sort.column, ascending: sort.ascending)
                }
            } else {
                children = section.children
            }
            out.append(contentsOf: children)
        }
        return out
    }

    private func compare(_ left: [GenuiTable.Cell], _ right: [GenuiTable.Cell], column: Int, ascending: Bool) -> Bool {
        let first = left.indices.contains(column) ? left[column] : .text("")
        let second = right.indices.contains(column) ? right[column] : .text("")
        let order: Bool
        if let a = first.sortable, let b = second.sortable, a != b {
            order = a < b
        } else {
            order = first.text.localizedStandardCompare(second.text) == .orderedAscending
        }
        return ascending ? order : !order
    }

    @ViewBuilder private func header(_ column: Int) -> some View {
        let sorted = sort?.column == column
        Button {
            if let sort, sort.column == column {
                self.sort = sort.ascending ? Sort(column: column, ascending: false) : nil
            } else {
                sort = Sort(column: column, ascending: true)
            }
        } label: {
            HStack(spacing: 4) {
                Text(genuiInline(table.columns[column]))
                    .fontWeight(.semibold)
                    .foregroundStyle(column == 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                if sorted, let sort {
                    Image(systemName: sort.ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: alignment(column))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(table.columns[column]), sorted \(sorted ? (sort?.ascending == true ? "ascending" : "descending") : "none")")
    }

    @ViewBuilder private func rowView(_ entry: (row: [GenuiTable.Cell], index: Int), index position: Int) -> some View {
        let row = entry.row
        GridRow(alignment: .firstTextBaseline) {
            if table.isGroupRow(row) {
                Text(genuiInline(row.first?.text ?? ""))
                    .fontWeight(.semibold)
                    .gridCellColumns(max(1, table.columns.count))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, position > 0 ? 4 : 0)
            } else {
                ForEach(table.columns.indices, id: \.self) { column in
                    cellView(column < row.count ? row[column] : .text(""), column: column, row: entry.index, first: column == 0)
                }
            }
        }
        if !table.isGroupRow(row), let details = table.details.indices.contains(entry.index) ? table.details[entry.index] : nil, !details.isEmpty, expanded.contains(entry.index) {
            GridRow {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(details.enumerated()), id: \.offset) { index, node in
                        GenuiNodeView(node: node, depth: depth + 1, path: "\(path).details[\(entry.index)].\(index)")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.wash, in: .rect(cornerRadius: max(6, theme.cornerRadius - 2)))
                .gridCellColumns(max(1, table.columns.count))
            }
        }
    }

    @ViewBuilder private func cellView(_ cell: GenuiTable.Cell, column: Int, row: Int, first: Bool) -> some View {
        let type = table.types.indices.contains(column) ? table.types[column] : .text
        let row = row
        HStack(spacing: 6) {
            if first, table.details.indices.contains(row), let details = table.details[row], !details.isEmpty {
                Button {
                    if expanded.contains(row) { expanded.remove(row) } else { expanded.insert(row) }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded.contains(row) ? 90 : 0))
                        .frame(width: 18, height: 24)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(expanded.contains(row) ? "Hide details" : "Show details")
            }
            switch type {
            case .index:
                Text("\(row + 1)").monospacedDigit().foregroundStyle(.secondary)
            case .badge:
                let tone = GenuiTableView.badgeTone(cell.text)
                GenuiBadgeChip(label: cell.text, tone: tone == nil ? .accent : tone)
            case .bar:
                HStack(spacing: 6) {
                    ProgressView(value: min(100, max(0, cell.sortable ?? 0)), total: 100)
                        .progressViewStyle(.linear)
                        .frame(width: 64)
                        .tint(theme.accent)
                    Text(genuiInline(cell.text)).monospacedDigit()
                }
            case .ring:
                HStack(spacing: 6) {
                    ring(value: min(100, max(0, cell.sortable ?? 0)))
                    Text(genuiInline(cell.text)).monospacedDigit()
                }
            case .spark:
                let values = GenuiTableView.sparkValues(cell.text)
                if values.count >= 2 {
                    GenuiSparkline(values: values, line: theme.accent).frame(width: 76, height: 20)
                } else {
                    Text(genuiInline(cell.text))
                }
            case .delta:
                deltaText(cell.text, falling: cell.text.trimmingCharacters(in: .whitespaces).hasPrefix("-"))
            case .num:
                Text(genuiInline(cell.text))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            case .group, .text:
                if let falling = GenuiTableView.deltaTone(cell.text) {
                    deltaText(cell.text, falling: falling)
                } else {
                    Text(genuiInline(cell.text))
                        .lineLimit(table.wrap ? nil : 1)
                        .frame(maxWidth: table.wrap ? 260 : .infinity, alignment: alignment(column))
                }
            }
        }
        .fontWeight(first ? .semibold : nil)
        .frame(maxWidth: .infinity, alignment: alignment(column))
    }

    @ViewBuilder private var totalRow: some View {
        ForEach(table.columns.indices, id: \.self) { column in
            if column == 0 {
                // The web always labels the first footer cell Total, even when that column is numeric.
                Text("Total")
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if table.totals.indices.contains(column), let total = table.totals[column] {
                Text(GenuiTable.formatTotal(total))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Text("")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func deltaText(_ text: String, falling: Bool) -> some View {
        Text(genuiInline(text))
            .monospacedDigit()
            .foregroundStyle(falling ? theme.danger : theme.success)
    }

    private func ring(value: Double) -> some View {
        ZStack {
            Circle().stroke(.fill.tertiary, lineWidth: 3.5)
            Circle()
                .trim(from: 0, to: CGFloat(value / 100))
                .stroke(theme.accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }

    private func alignment(_ column: Int) -> Alignment {
        table.numericColumns.indices.contains(column) && table.numericColumns[column] ? .trailing : .leading
    }

    /// A signed number in any column reads as a rise or a fall, as on the web; a column typed `num` keeps plain.
    static func deltaTone(_ text: String) -> Bool? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count > 1 else { return nil }
        let first = trimmed.first
        guard first == "+" || first == "-" || first == "−" else { return nil }
        let rest = trimmed.dropFirst().drop { $0 == " " }
        guard let digit = rest.first, digit.isNumber || digit == "." else { return nil }
        return first != "+"
    }

    static func badgeTone(_ text: String) -> GenuiBadge.Tone? {
        let lowered = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !lowered.isEmpty else { return nil }
        let danger = ["偏高", "异常", "失败", "错误", "故障", "离线", "拒绝", "超限", "危险", "失效", "超时", "fail", "error", "down", "critical", "offline", "blocked"]
        let warn = ["关注", "警告", "波动", "部分", "降级", "观察", "待定", "degraded", "partial", "pending", "warn", "slow"]
        let success = ["正常", "健康", "通过", "成功", "完成", "在线", "稳定", "有效", "命中", "启用", "healthy", "active", "done", "ready", "pass", "ok"]
        if danger.contains(where: { lowered.contains($0) }) { return .danger }
        if warn.contains(where: { lowered.contains($0) }) { return .warn }
        if success.contains(where: { lowered.contains($0) }) { return .success }
        return nil
    }

    static func sparkValues(_ text: String) -> [Double] {
        text.split(whereSeparator: { " ,;\t".contains($0) }).compactMap { Double($0) }
    }
}

// MARK: - Notes

/// A quiet line about a block: why it stays code, or what a component still lacks.
struct GenuiNote: View {
    @Environment(\.genuiTheme) private var theme
    let text: String
    var icon = "info.circle"

    var body: some View {
        Label(text, systemImage: icon)
            .font(theme.fonts.font(.footnote))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A component the app has no view for yet: named where it would have been drawn, so nothing vanishes unremarked.
struct GenuiUnsupportedView: View {
    @Environment(\.genuiTheme) private var theme
    let type: String

    var body: some View {
        Label("“\(type)” isn't drawn in the app yet", systemImage: "square.dashed")
            .font(theme.fonts.font(.footnote))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.wash, in: .rect(cornerRadius: max(6, theme.cornerRadius - 4)))
            .accessibilityLabel("\(type) component, not drawn in this app yet")
    }
}
