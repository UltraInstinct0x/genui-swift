import SwiftUI

/// A widget's resolved Genui block, drawn with the WidgetKit-safe subset: no scroll views, gestures, animation or
/// local state. Everything is static `Text`, shapes and `Canvas` over the values the server resolved, plus `Button`
/// nodes that hand a `GenuiWidgetAction` to the host's handler.
///
/// ```swift
/// GenuiWidgetView(
///     spec: spec,
///     family: .small,
///     images: { id in store.image(named: id) },
///     onAction: { action in queue.enqueue(action) }
/// )
/// .genuiWidgetTheme(pimWidgetTheme)
/// .containerBackground(for: .widget) {
///     GenuiWidgetBackgroundView(background: spec.background(for: .small), images: { id in store.image(named: id) })
/// }
/// ```
///
/// The host passes the widget family; a spec may give each family its own `views.small/medium/large` and falls back
/// to its default `view` (or v1 `items`). When `spec.containerBackground` is true the background belongs to the
/// container (see `GenuiWidgetBackgroundView`); otherwise the view paints it itself.
///
/// WidgetKit's default content margins (`16pt`) are the widget's outer padding; pass `contentPadding: 16` only when
/// the host draws with `.contentMarginsDisabled()` or outside WidgetKit.
public struct GenuiWidgetView: View {
    private let spec: GenuiWidgetSpec
    private let family: GenuiWidgetFamily
    private let compact: Bool
    private let contentPadding: CGFloat
    private let themeOverride: GenuiWidgetTheme?
    private let images: GenuiWidgetImageProvider
    private let onAction: GenuiWidgetActionHandler?
    @Environment(\.genuiWidgetTheme) private var environmentTheme

    /// - Parameters:
    ///   - spec: The widget's resolved spec.
    ///   - family: The widget family being drawn; picks `views[family]` and defaults `compact` for `.small`.
    ///   - compact: Overrides the small-family compaction (tighter type, gaps and line limits).
    ///   - contentPadding: Padding inside the view; `0` by default because WidgetKit supplies its own content margins.
    ///   - theme: An explicit theme; nil reads the environment's `genuiWidgetTheme` (default `.default`).
    ///   - images: Resolves image ids/paths for `image`/`avatar` nodes and image backgrounds.
    ///   - onAction: Receives presses on `button` and `toggle` nodes; without one those controls draw disabled.
    public init(
        spec: GenuiWidgetSpec,
        family: GenuiWidgetFamily = .medium,
        compact: Bool? = nil,
        contentPadding: CGFloat = 0,
        theme: GenuiWidgetTheme? = nil,
        images: @escaping GenuiWidgetImageProvider = { _ in nil },
        onAction: GenuiWidgetActionHandler? = nil
    ) {
        self.spec = spec
        self.family = family
        self.compact = compact ?? (family == .small)
        self.contentPadding = max(0, contentPadding)
        self.themeOverride = theme
        self.images = images
        self.onAction = onAction
    }

    public var body: some View {
        let theme = themeOverride ?? environmentTheme
        let context = GenuiWidgetRenderContext(
            compact: compact,
            theme: theme,
            images: images,
            onAction: onAction,
            inTile: false
        )
        let items = spec.items(for: family)
        let shown = compact ? Array(items.prefix(3)) : items
        let background = spec.background(for: family)
        let paintsBackground = background != nil && !spec.containerBackground
        VStack(alignment: .leading, spacing: CGFloat(spec.gap(for: family) ?? (compact ? 6 : 8))) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, node in
                GenuiWidgetNodeView(node: node, context: context)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(contentPadding)
        .background {
            if paintsBackground, let background {
                GenuiWidgetBackgroundView(background: background, theme: theme, images: images)
            }
        }
    }
}

/// What every node view needs: the size compaction, the host's theme and the two host hooks.
struct GenuiWidgetRenderContext {
    let compact: Bool
    let theme: GenuiWidgetTheme
    let images: GenuiWidgetImageProvider
    let onAction: GenuiWidgetActionHandler?
    /// True inside a nested card/tile: regular stats read as compact horizontal value + label rows.
    var inTile = false

    func enteringTile() -> GenuiWidgetRenderContext {
        var copy = self
        copy.inTile = true
        return copy
    }
}

struct GenuiWidgetNodeView: View {
    let node: GenuiWidgetNode
    let context: GenuiWidgetRenderContext

    private var theme: GenuiWidgetTheme { context.theme }
    private var compact: Bool { context.compact }

    @ViewBuilder
    var body: some View {
        switch node.body {
        case let .text(content, size, align, tone, mono):
            textView(content: content, size: size, align: align, tone: tone, mono: mono)
        case let .row(items, justify):
            row(items, justify: justify)
        case let .col(items, gap):
            VStack(alignment: .leading, spacing: CGFloat(gap ?? (compact ? 4 : 6))) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, child in
                    GenuiWidgetNodeView(node: child, context: context)
                }
            }
        case let .grid(cols, items):
            grid(items, cols: cols)
        case let .card(title, eyebrow, tone, items):
            card(title: title, eyebrow: eyebrow, tone: tone, items: items)
        case let .stat(label, value, delta, spark, hero):
            stat(label: label, value: value, delta: delta, spark: spark, hero: hero)
        case let .badge(label, tone, icon):
            badge(label: label, tone: tone, icon: icon)
        case let .callout(title, content, tone):
            callout(title: title, content: content, tone: tone)
        case let .keyValue(pairs):
            keyValue(pairs)
        case let .list(items):
            list(items)
        case let .divider(label):
            divider(label)
        case .spacer:
            Spacer(minLength: 0)
        case let .image(source, alt, circle, width, height, fit, cornerRadius):
            imageNode(source: source, alt: alt, circle: circle, width: width, height: height, fit: fit, cornerRadius: cornerRadius)
        case let .glyph(name, tone, size, cornerRadius, tile, label):
            glyphNode(name: name, tone: tone, size: size, cornerRadius: cornerRadius, tile: tile, label: label)
        case let .ring(value, total, label, tone, size, thickness, text):
            ring(value: value, total: total, label: label, tone: tone, size: size, thickness: thickness, text: text)
        case let .bar(value, total, label, tone, height, showValue):
            bar(value: value, total: total, label: label, tone: tone, height: height, showValue: showValue)
        case let .spark(values, label, tone, height):
            sparkView(values: values, label: label, tone: tone, height: height)
        case let .button(label, icon, id, name, payload, tone, style, disabled):
            button(label: label, icon: icon, id: id, name: name, payload: payload, tone: tone, style: style, disabled: disabled)
        case let .toggle(label, on, id, name, payload, tone, disabled):
            toggle(label: label, on: on, id: id, name: name, payload: payload, tone: tone, disabled: disabled)
        }
    }

    // MARK: Layout

    private func row(_ items: [GenuiWidgetNode], justify: GenuiWidgetBody.Justify?) -> some View {
        HStack(alignment: .center, spacing: compact ? 6 : 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, child in
                GenuiWidgetNodeView(node: child, context: context)
                if justify == .between, index < items.count - 1 { Spacer(minLength: 2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: hAlignment(justify))
    }

    private func grid(_ items: [GenuiWidgetNode], cols: Int) -> some View {
        let width = max(1, cols)
        let rows = stride(from: 0, to: items.count, by: width).map { start in
            Array(items[start..<min(start + width, items.count)])
        }
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, child in
                        GenuiWidgetNodeView(node: child, context: context)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
        }
    }

    private func card(
        title: String?, eyebrow: String?, tone: GenuiWidgetTone?, items: [GenuiWidgetNode]
    ) -> some View {
        let radius = min(18, max(12, theme.cornerRadius + 2))
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let tileContext = context.enteringTile()
        return VStack(alignment: .leading, spacing: 5) {
            if let eyebrow, !eyebrow.isEmpty {
                Text(eyebrow.uppercased())
                    .font(theme.fonts.font(.caption2).weight(.semibold))
                    .kerning(0.5)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let title, !title.isEmpty {
                Text(title)
                    .font(theme.fonts.font(size: 16, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, child in
                GenuiWidgetNodeView(node: child, context: tileContext)
            }
        }
        .padding(compact ? 10 : 12)
        .background(theme.tileFill, in: shape)
        .overlay {
            shape.strokeBorder(tone.map { $0.color(in: theme).opacity(0.35) } ?? theme.tileBorder, lineWidth: 0.75)
        }
    }

    // MARK: Text

    private func textView(
        content: String,
        size: GenuiWidgetBody.TextSize,
        align: GenuiWidgetBody.Align?,
        tone: GenuiWidgetTone?,
        mono: Bool
    ) -> some View {
        let spec = textSpec(size)
        let base = theme.fonts.font(size: spec.size, weight: spec.weight)
        let font = (mono || size == .display || size == .h1) ? base.monospacedDigit() : base
        return Text(content)
            .font(font)
            .tracking(spec.tracking)
            .foregroundStyle((tone ?? .neutral).color(in: theme))
            .multilineTextAlignment(alignment(align))
            .lineLimit(compact ? 2 : 3)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: frameAlignment(align))
    }

    private struct TypeSpec {
        let size: CGFloat
        let weight: Font.Weight
        let tracking: CGFloat
    }

    private func textSpec(_ size: GenuiWidgetBody.TextSize) -> TypeSpec {
        switch size {
        case .display: TypeSpec(size: compact ? 32 : 36, weight: .heavy, tracking: compact ? -0.6 : -0.9)
        case .h1: TypeSpec(size: compact ? 25 : 28, weight: .heavy, tracking: compact ? -0.4 : -0.6)
        case .h2: TypeSpec(size: compact ? 21 : 23, weight: .semibold, tracking: -0.35)
        case .h3: TypeSpec(size: compact ? 18 : 19, weight: .semibold, tracking: -0.2)
        case .body: TypeSpec(size: 16, weight: .regular, tracking: 0)
        case .muted: TypeSpec(size: 14, weight: .regular, tracking: 0)
        case .caption: TypeSpec(size: 12, weight: .medium, tracking: 0.25)
        }
    }

    // MARK: Display

    private func statLabel(_ label: String) -> some View {
        Text(label)
            .font(theme.fonts.font(.caption2).weight(.semibold))
            .textCase(.uppercase)
            .kerning(0.5)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private func statValue(_ value: String, size: CGFloat, weight: Font.Weight, tracking: CGFloat) -> some View {
        Text(value)
            .font(theme.fonts.font(size: size, weight: weight).monospacedDigit())
            .tracking(tracking)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.45)
    }

    private func statDelta(_ delta: String) -> some View {
        Text(delta)
            .font(theme.fonts.font(size: 13, weight: .semibold).monospacedDigit())
            .foregroundStyle(delta.hasPrefix("-") ? theme.danger : theme.success)
            .lineLimit(1)
    }

    private func statValueSize(hero: Bool) -> CGFloat {
        if hero { return compact ? 36 : 40 }
        if context.inTile { return compact ? 24 : 26 }
        return compact ? 26 : 29
    }

    @ViewBuilder
    private func stat(label: String, value: String, delta: String?, spark: [Double]?, hero: Bool) -> some View {
        let valueSize = statValueSize(hero: hero)
        let valueWeight: Font.Weight = hero ? .heavy : .semibold
        let valueTracking: CGFloat = hero ? (compact ? -0.8 : -1.1) : -0.4
        if !hero, context.inTile, spark == nil {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                statValue(value, size: valueSize, weight: valueWeight, tracking: valueTracking)
                statLabel(label)
                if let delta, !delta.isEmpty {
                    statDelta(delta)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: hero ? 2 : 1) {
                statLabel(label)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    statValue(value, size: valueSize, weight: valueWeight, tracking: valueTracking)
                    if let delta, !delta.isEmpty {
                        statDelta(delta)
                    }
                }
                if let spark, spark.count >= 2 {
                    GenuiWidgetSparkline(values: spark, line: theme.accent, lineWidth: compact ? 2 : 2.4)
                        .frame(height: compact ? 18 : 24)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 3)
                }
            }
        }
    }

    private func badge(label: String, tone: GenuiWidgetTone?, icon: String?) -> some View {
        let color = (tone ?? .accent).color(in: theme)
        let textColor: Color = switch tone ?? .accent {
        case .warning, .danger: color
        default: .primary
        }
        return HStack(spacing: 4) {
            if let icon, !icon.isEmpty {
                Image(systemName: icon)
                    .font(theme.fonts.font(size: 11, weight: .semibold))
            }
            Text(label)
                .font(theme.fonts.font(size: 12, weight: .semibold))
                .tracking(0.2)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(textColor)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(color.opacity(0.32), in: Capsule())
        .overlay {
            Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.5)
        }
    }

    private func callout(title: String?, content: String, tone: GenuiWidgetTone) -> some View {
        let color = tone.color(in: theme)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: Self.symbol(tone))
                .font(theme.fonts.font(size: 14, weight: .semibold))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                if let title, !title.isEmpty {
                    Text(title)
                        .font(theme.fonts.font(size: 14, weight: .semibold))
                        .lineLimit(1)
                }
                Text(content)
                    .font(theme.fonts.font(size: 14, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(compact ? 2 : 4)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(compact ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                .strokeBorder(color.opacity(0.28), lineWidth: 0.5)
        }
    }

    private func keyValue(_ pairs: [GenuiWidgetBody.Pair]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(pair.key)
                        .font(theme.fonts.font(.footnote).weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(pair.value)
                        .font(theme.fonts.font(.footnote).weight(.semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func list(_ items: [GenuiWidgetBody.ListItem]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                switch item {
                case .text(let text):
                    HStack(alignment: .top, spacing: 5) {
                        Text("•")
                            .font(theme.fonts.font(.footnote).weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(text)
                            .font(theme.fonts.font(.footnote))
                            .lineLimit(compact ? 2 : 3)
                    }
                case .entry(let title, let desc):
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(theme.fonts.font(.footnote).weight(.semibold))
                            .lineLimit(1)
                        if let desc, !desc.isEmpty {
                            Text(desc)
                                .font(theme.fonts.font(.caption))
                                .foregroundStyle(.secondary)
                                .lineLimit(compact ? 2 : 3)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func divider(_ label: String?) -> some View {
        Group {
            if let label, !label.isEmpty {
                HStack(spacing: 8) {
                    line
                    Text(label)
                        .font(theme.fonts.font(.caption2).weight(.semibold))
                        .kerning(0.4)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    line
                }
            } else {
                line
            }
        }
    }

    private var line: some View {
        Rectangle().fill(theme.border).frame(height: 0.75).frame(maxWidth: .infinity)
    }

    // MARK: Images

    @ViewBuilder
    private func imageNode(
        source: String,
        alt: String?,
        circle: Bool,
        width: Double?,
        height: Double?,
        fit: GenuiWidgetFit,
        cornerRadius: Double?
    ) -> some View {
        let w = width.map { CGFloat($0) }
        let h = height.map { CGFloat($0) }
        if circle {
            let side = w ?? h ?? 36
            imageContent(source: source, alt: alt, circle: true, fit: fit)
                .frame(width: side, height: side)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(theme.border.opacity(0.8), lineWidth: 0.5))
                .accessibilityLabel(alt ?? "Image")
        } else if let w {
            let radius = CGFloat(cornerRadius ?? min(theme.cornerRadius, 12))
            let hh = h ?? w
            imageContent(source: source, alt: alt, circle: false, fit: fit)
                .frame(width: w, height: hh)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(theme.border.opacity(0.6), lineWidth: 0.5)
                }
                .accessibilityLabel(alt ?? "Image")
        } else {
            let radius = CGFloat(cornerRadius ?? min(theme.cornerRadius, 12))
            let hh = h ?? 72
            imageContent(source: source, alt: alt, circle: false, fit: fit)
                .frame(maxWidth: .infinity)
                .frame(height: hh)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(theme.border.opacity(0.6), lineWidth: 0.5)
                }
                .accessibilityLabel(alt ?? "Image")
        }
    }

    @ViewBuilder
    private func glyphNode(
        name: String,
        tone: GenuiWidgetTone?,
        size: Double?,
        cornerRadius: Double?,
        tile: Bool,
        label: String?
    ) -> some View {
        let isEmoji = Self.isEmoji(name)
        if !tile {
            let point = CGFloat(size ?? (compact ? 20 : 24))
            let color = (tone ?? .neutral).color(in: theme)
            Group {
                if isEmoji {
                    Text(name).font(.system(size: point))
                } else {
                    Image(systemName: name).font(.system(size: point, weight: .semibold))
                }
            }
            .foregroundStyle(color)
            .accessibilityLabel(label ?? name)
        } else {
            let side = min(96, max(20, CGFloat(size ?? (compact ? 44 : 56))))
            let radius = CGFloat(cornerRadius ?? min(26, max(8, side * 0.29)))
            let glyphSize = side * 0.5
            let foreground = glyphForeground(tone: tone, color: (tone ?? .neutral).color(in: theme))
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            Group {
                if isEmoji {
                    Text(name).font(.system(size: glyphSize))
                } else {
                    Image(systemName: name).font(.system(size: glyphSize, weight: .bold))
                }
            }
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: side, height: side)
            .background(Color.white.opacity(0.92), in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75) }
            .accessibilityLabel(label ?? name)
        }
    }

    private func glyphForeground(tone: GenuiWidgetTone?, color: Color) -> Color {
        guard let tone, tone != .neutral, tone != .warning else { return Color.black.opacity(0.82) }
        return color
    }

    private static func isEmoji(_ name: String) -> Bool {
        // SF Symbol names are ASCII (letters, digits, dots, underscores); emoji use non-ASCII scalars.
        !name.unicodeScalars.allSatisfy { $0.isASCII }
    }

    @ViewBuilder
    private func imageContent(source: String, alt: String?, circle: Bool, fit: GenuiWidgetFit) -> some View {
        if let image = context.images(source) {
            image
                .resizable()
                .aspectRatio(contentMode: fit == .fill ? .fill : .fit)
        } else {
            ZStack {
                Rectangle().fill(theme.wash)
                if circle, let alt, let first = alt.trimmingCharacters(in: .whitespacesAndNewlines).first {
                    Text(String(first).uppercased())
                        .font(theme.fonts.font(.headline).weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: circle ? "person.fill" : "photo")
                        .font(theme.fonts.font(.footnote))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Figures

    private func ring(
        value: Double,
        total: Double,
        label: String?,
        tone: GenuiWidgetTone?,
        size: Double?,
        thickness: Double?,
        text: String?
    ) -> some View {
        let fraction = total > 0 ? min(1, max(0, value / total)) : 0
        let side = CGFloat(size ?? 72)
        let line = CGFloat(thickness ?? 8)
        let color = (tone ?? .accent).color(in: theme)
        let center = Self.nonEmpty(text) ?? Self.percentText(value: value, total: total)
        let centerSize = min(52, max(18, side * 0.34))
        return VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.16), lineWidth: line)
                if fraction > 0 {
                    Circle()
                        .trim(from: 0, to: CGFloat(fraction))
                        .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(center)
                    .font(theme.fonts.font(size: centerSize, weight: .heavy).monospacedDigit())
                    .tracking(-0.5)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .frame(maxWidth: max(16, side - line * 2 - 8))
            }
            .frame(width: side, height: side)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.nonEmpty(label) ?? "Progress")
            .accessibilityValue(Self.percentText(value: value, total: total))
            if let label, !label.isEmpty {
                Text(label)
                    .font(theme.fonts.font(.caption).weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    private func bar(
        value: Double,
        total: Double,
        label: String?,
        tone: GenuiWidgetTone?,
        height: Double?,
        showValue: Bool
    ) -> some View {
        let fraction = total > 0 ? min(1, max(0, value / total)) : 0
        let color = (tone ?? .accent).color(in: theme)
        let trackHeight = CGFloat(height ?? 11)
        return VStack(alignment: .leading, spacing: 5) {
            if (label?.isEmpty == false) || showValue {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let label, !label.isEmpty {
                        Text(label)
                            .font(theme.fonts.font(size: 12, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.88))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 2)
                    if showValue {
                        Text(Self.percentText(value: value, total: total))
                            .font(theme.fonts.font(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.16))
                        .overlay(Capsule().strokeBorder(theme.border.opacity(0.45), lineWidth: 0.5))
                    if fraction > 0 {
                        Capsule()
                            .fill(color)
                            .overlay {
                                Capsule().fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.24), Color.white.opacity(0.02)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            }
                            .frame(width: max(0, geometry.size.width * CGFloat(fraction)))
                    }
                }
            }
            .frame(height: trackHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.nonEmpty(label) ?? "Progress")
        .accessibilityValue(Self.percentText(value: value, total: total))
    }

    private func sparkView(values: [Double], label: String?, tone: GenuiWidgetTone?, height: Double?) -> some View {
        let color = (tone ?? .accent).color(in: theme)
        let requested = CGFloat(height ?? (compact ? 32 : 44))
        let resolved = min(72, max(18, requested))
        let stroke: CGFloat = compact ? 2.2 : (resolved >= 40 ? 2.8 : 2.4)
        return VStack(alignment: .leading, spacing: 3) {
            if let label, !label.isEmpty {
                Text(label)
                    .font(theme.fonts.font(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            GenuiWidgetSparkline(values: values, line: color, lineWidth: stroke)
                .frame(height: resolved)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.nonEmpty(label) ?? "Trend")
    }

    // MARK: Actions

    private func button(
        label: String,
        icon: String?,
        id: String?,
        name: String?,
        payload: [String: GenuiWidgetValue],
        tone: GenuiWidgetTone?,
        style: GenuiWidgetButtonStyle,
        disabled: Bool
    ) -> some View {
        let color = (tone ?? .accent).color(in: theme)
        let actionable = !disabled && name != nil && context.onAction != nil
        let colors = buttonColors(tone: tone, style: style)
        let fill = colors.fill
        let foreground = colors.foreground
        let shape = RoundedRectangle(cornerRadius: min(14, max(10, theme.cornerRadius)), style: .continuous)
        let maxWidth: CGFloat? = style == .plain ? nil : .infinity
        let horizontalPadding: CGFloat = compact ? 10 : 12
        let verticalPadding: CGFloat = compact ? 5 : 8
        let labelSize: CGFloat = compact ? 12 : 13
        let iconSize: CGFloat = compact ? 11 : 12
        return Button {
            guard actionable, let action = makeAction(id: id, name: name, payload: payload, kind: .button) else { return }
            context.onAction?(action)
        } label: {
            HStack(spacing: 5) {
                if let icon, !icon.isEmpty {
                    Image(systemName: icon)
                        .font(theme.fonts.font(size: iconSize, weight: .semibold))
                }
                Text(label)
                    .font(theme.fonts.font(size: labelSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: maxWidth, alignment: .center)
            .background(fill, in: shape)
            .overlay {
                if style == .outline {
                    shape.strokeBorder(color.opacity(0.5), lineWidth: 0.75)
                }
            }
        }
        .buttonStyle(GenuiWidgetPressStyle())
        .disabled(!actionable)
        .opacity(actionable ? 1 : 0.72)
        .accessibilityLabel(label)
    }

    private func buttonColors(tone: GenuiWidgetTone?, style: GenuiWidgetButtonStyle) -> (fill: Color, foreground: Color) {
        let color = (tone ?? .accent).color(in: theme)
        switch style {
        case .filled:
            if tone == .neutral {
                return (Color.white.opacity(0.92), Color.black.opacity(0.82))
            }
            return (color, tone == .warning ? Color.black.opacity(0.8) : Color.white)
        case .outline:
            return (color.opacity(0.16), color)
        case .plain:
            return (Color.clear, color)
        }
    }

    private func toggle(
        label: String,
        on: Bool,
        id: String?,
        name: String?,
        payload: [String: GenuiWidgetValue],
        tone: GenuiWidgetTone?,
        disabled: Bool
    ) -> some View {
        let color = (tone ?? .accent).color(in: theme)
        let actionable = !disabled && name != nil && context.onAction != nil
        return Button {
            guard actionable, let action = makeAction(id: id, name: name, payload: payload, kind: .toggle, value: !on) else { return }
            context.onAction?(action)
        } label: {
            HStack(spacing: 6) {
                Text(label)
                    .font(theme.fonts.font(size: 14, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(compact ? 1 : 2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                switchTrack(on: on, color: color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(GenuiWidgetPressStyle())
        .disabled(!actionable)
        .opacity(actionable ? 1 : 0.72)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "On" : "Off")
    }

    private func switchTrack(on: Bool, color: Color) -> some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule()
                .fill(on ? color : Color.primary.opacity(0.2))
                .frame(width: 34, height: 20)
            Circle()
                .fill(Color.white)
                .frame(width: 16, height: 16)
                .padding(2)
                .shadow(color: Color.black.opacity(0.2), radius: 1, x: 0, y: 0.5)
        }
        .frame(width: 34, height: 20)
        .accessibilityHidden(true)
    }

    private func makeAction(
        id: String?,
        name: String?,
        payload: [String: GenuiWidgetValue],
        kind: GenuiWidgetAction.Kind,
        value: Bool? = nil
    ) -> GenuiWidgetAction? {
        guard let name, let valid = GenuiWidgetActionName.valid(name) else { return nil }
        var merged = payload
        if let value { merged["value"] = .bool(value) }
        return GenuiWidgetAction(id: id, name: valid, payload: merged, kind: kind, value: value)
    }

    // MARK: Helpers

    private static func percentText(value: Double, total: Double) -> String {
        let fraction = total > 0 ? min(1, max(0, value / total)) : 0
        return "\(Int((fraction * 100).rounded()))%"
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        return text
    }

    private func alignment(_ align: GenuiWidgetBody.Align?) -> TextAlignment {
        switch align {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }

    private func frameAlignment(_ align: GenuiWidgetBody.Align?) -> Alignment {
        switch align {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }

    private func hAlignment(_ justify: GenuiWidgetBody.Justify?) -> Alignment {
        switch justify {
        case .center: .center
        case .end: .trailing
        default: .leading
        }
    }

    private static func symbol(_ tone: GenuiWidgetTone) -> String {
        switch tone {
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .danger: "xmark.octagon.fill"
        default: "info.circle.fill"
        }
    }
}

/// A minimal pressed state for widget buttons and toggles: a touch of transparency and scale, no animation (widgets
/// are static snapshots).
private struct GenuiWidgetPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}
