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
public struct GenuiWidgetView: View {
    private let spec: GenuiWidgetSpec
    private let family: GenuiWidgetFamily
    private let compact: Bool
    private let themeOverride: GenuiWidgetTheme?
    private let images: GenuiWidgetImageProvider
    private let onAction: GenuiWidgetActionHandler?
    @Environment(\.genuiWidgetTheme) private var environmentTheme

    /// - Parameters:
    ///   - spec: The widget's resolved spec.
    ///   - family: The widget family being drawn; picks `views[family]` and defaults `compact` for `.small`.
    ///   - compact: Overrides the small-family compaction (fewer top-level nodes, tighter gaps).
    ///   - theme: An explicit theme; nil reads the environment's `genuiWidgetTheme` (default `.default`).
    ///   - images: Resolves image ids/paths for `image`/`avatar` nodes and image backgrounds.
    ///   - onAction: Receives presses on `button` and `toggle` nodes; without one those controls draw disabled.
    public init(
        spec: GenuiWidgetSpec,
        family: GenuiWidgetFamily = .medium,
        compact: Bool? = nil,
        theme: GenuiWidgetTheme? = nil,
        images: @escaping GenuiWidgetImageProvider = { _ in nil },
        onAction: GenuiWidgetActionHandler? = nil
    ) {
        self.spec = spec
        self.family = family
        self.compact = compact ?? (family == .small)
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
            onAction: onAction
        )
        let items = spec.items(for: family)
        let shown = compact ? Array(items.prefix(3)) : items
        let background = spec.background(for: family)
        let paintsBackground = background != nil && !spec.containerBackground
        VStack(alignment: .leading, spacing: CGFloat(spec.gap(for: family) ?? (compact ? 4 : 6))) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, node in
                GenuiWidgetNodeView(node: node, context: context)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
            Text(content)
                .font(textFont(size, mono: mono))
                .foregroundStyle((tone ?? .neutral).color(in: theme))
                .multilineTextAlignment(alignment(align))
                .lineLimit(compact ? 2 : 3)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: frameAlignment(align))
        case let .row(items, justify):
            row(items, justify: justify)
        case let .col(items, gap):
            VStack(alignment: .leading, spacing: CGFloat(gap ?? 4)) {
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

    @ViewBuilder private func row(_ items: [GenuiWidgetNode], justify: GenuiWidgetBody.Justify?) -> some View {
        HStack(alignment: .center, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, child in
                GenuiWidgetNodeView(node: child, context: context)
                if justify == .between, index < items.count - 1 { Spacer(minLength: 2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: hAlignment(justify))
    }

    @ViewBuilder private func grid(_ items: [GenuiWidgetNode], cols: Int) -> some View {
        let width = max(1, cols)
        let rows = stride(from: 0, to: items.count, by: width).map { start in
            Array(items[start..<min(start + width, items.count)])
        }
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 6) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, child in
                        GenuiWidgetNodeView(node: child, context: context)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
        }
    }

    @ViewBuilder private func card(
        title: String?, eyebrow: String?, tone: GenuiWidgetTone?, items: [GenuiWidgetNode]
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let eyebrow, !eyebrow.isEmpty {
                Text(eyebrow.uppercased())
                    .font(theme.fonts.font(.caption2).weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let title, !title.isEmpty {
                Text(title)
                    .font(theme.fonts.font(.caption).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, child in
                GenuiWidgetNodeView(node: child, context: context)
            }
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                .strokeBorder(tone.map { $0.color(in: theme).opacity(0.35) } ?? theme.border, lineWidth: 0.5)
        }
    }

    // MARK: Display

    @ViewBuilder private func stat(
        label: String, value: String, delta: String?, spark: [Double]?, hero: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(theme.fonts.font(.caption2))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(theme.fonts.font(hero ? .title3 : .headline).weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                if let delta, !delta.isEmpty {
                    Text(delta)
                        .font(theme.fonts.font(.caption2).weight(.medium))
                        .foregroundStyle(delta.hasPrefix("-") ? theme.danger : theme.success)
                        .lineLimit(1)
                }
            }
            if let spark, spark.count >= 2 {
                GenuiWidgetSparkline(values: spark, line: theme.accent)
                    .frame(height: compact ? 10 : 14)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func badge(label: String, tone: GenuiWidgetTone?, icon: String?) -> some View {
        let color = (tone ?? .accent).color(in: theme)
        HStack(spacing: 3) {
            if let icon, !icon.isEmpty {
                Image(systemName: icon)
                    .font(theme.fonts.font(.caption2))
            }
            Text(label)
                .font(theme.fonts.font(.caption2).weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(color.opacity(0.15), in: Capsule())
    }

    @ViewBuilder private func callout(title: String?, content: String, tone: GenuiWidgetTone) -> some View {
        let color = tone.color(in: theme)
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: Self.symbol(tone))
                .font(theme.fonts.font(.caption))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                if let title, !title.isEmpty {
                    Text(title)
                        .font(theme.fonts.font(.caption).weight(.semibold))
                        .lineLimit(1)
                }
                Text(content)
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(.primary)
                    .lineLimit(compact ? 2 : 3)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                .strokeBorder(color.opacity(0.25), lineWidth: 0.5)
        }
    }

    @ViewBuilder private func keyValue(_ pairs: [GenuiWidgetBody.Pair]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(pair.key)
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(pair.value)
                        .font(theme.fonts.font(.caption2).weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func list(_ items: [GenuiWidgetBody.ListItem]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                switch item {
                case .text(let text):
                    HStack(alignment: .top, spacing: 4) {
                        Text("•").font(theme.fonts.font(.caption2)).foregroundStyle(.secondary)
                        Text(text)
                            .font(theme.fonts.font(.caption))
                            .lineLimit(compact ? 2 : 3)
                    }
                case .entry(let title, let desc):
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title)
                            .font(theme.fonts.font(.caption).weight(.medium))
                            .lineLimit(1)
                        if let desc, !desc.isEmpty {
                            Text(desc)
                                .font(theme.fonts.font(.caption2))
                                .foregroundStyle(.secondary)
                                .lineLimit(compact ? 2 : 3)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func divider(_ label: String?) -> some View {
        if let label, !label.isEmpty {
            HStack(spacing: 6) {
                line
                Text(label)
                    .font(theme.fonts.font(.caption2))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                line
            }
        } else {
            line
        }
    }

    private var line: some View {
        Rectangle().fill(theme.border).frame(height: 0.5).frame(maxWidth: .infinity)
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
                        .font(theme.fonts.font(.caption).weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: circle ? "person.fill" : "photo")
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Figures

    @ViewBuilder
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
        let side = CGFloat(size ?? 64)
        let line = CGFloat(thickness ?? 7)
        let color = (tone ?? .accent).color(in: theme)
        let center = Self.nonEmpty(text) ?? Self.percentText(value: value, total: total)
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: line)
                if fraction > 0 {
                    Circle()
                        .trim(from: 0, to: CGFloat(fraction))
                        .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(center)
                    .font(theme.fonts.font(.title3).weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: max(12, side - line * 2 - 4))
            }
            .frame(width: side, height: side)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.nonEmpty(label) ?? "Progress")
            .accessibilityValue(Self.percentText(value: value, total: total))
            if let label, !label.isEmpty {
                Text(label)
                    .font(theme.fonts.font(.caption2))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    @ViewBuilder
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
        let trackHeight = CGFloat(height ?? 6)
        VStack(alignment: .leading, spacing: 4) {
            if (label?.isEmpty == false) || showValue {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let label, !label.isEmpty {
                        Text(label)
                            .font(theme.fonts.font(.caption2))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    if showValue {
                        Text(Self.percentText(value: value, total: total))
                            .font(theme.fonts.font(.caption2).weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                        .overlay(Capsule().strokeBorder(theme.border.opacity(0.6), lineWidth: 0.5))
                    if fraction > 0 {
                        Capsule()
                            .fill(color)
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

    @ViewBuilder
    private func sparkView(values: [Double], label: String?, tone: GenuiWidgetTone?, height: Double?) -> some View {
        let color = (tone ?? .accent).color(in: theme)
        VStack(alignment: .leading, spacing: 2) {
            if let label, !label.isEmpty {
                Text(label)
                    .font(theme.fonts.font(.caption2))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            GenuiWidgetSparkline(values: values, line: color)
                .frame(height: CGFloat(height ?? 28))
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.nonEmpty(label) ?? "Trend")
    }

    // MARK: Actions

    @ViewBuilder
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
        let shape = RoundedRectangle(cornerRadius: min(10, theme.cornerRadius), style: .continuous)
        let maxWidth: CGFloat? = style == .plain ? nil : .infinity
        Button {
            guard actionable, let action = makeAction(id: id, name: name, payload: payload, kind: .button) else { return }
            context.onAction?(action)
        } label: {
            HStack(spacing: 4) {
                if let icon, !icon.isEmpty {
                    Image(systemName: icon)
                        .font(theme.fonts.font(.caption2).weight(.semibold))
                }
                Text(label)
                    .font(theme.fonts.font(.caption).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: maxWidth, alignment: .center)
            .background(fill, in: shape)
            .overlay {
                if style == .outline {
                    shape.strokeBorder(color.opacity(0.45), lineWidth: 0.75)
                }
            }
        }
        .buttonStyle(GenuiWidgetPressStyle())
        .disabled(!actionable)
        .opacity(actionable ? 1 : 0.45)
        .accessibilityLabel(label)
    }

    @ViewBuilder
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
        Button {
            guard actionable, let action = makeAction(id: id, name: name, payload: payload, kind: .toggle, value: !on) else { return }
            context.onAction?(action)
        } label: {
            HStack(spacing: 6) {
                Text(label)
                    .font(theme.fonts.font(.caption).weight(.medium))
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
        .opacity(actionable ? 1 : 0.45)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "On" : "Off")
    }

    private func buttonColors(tone: GenuiWidgetTone?, style: GenuiWidgetButtonStyle) -> (fill: Color, foreground: Color) {
        let color = (tone ?? .accent).color(in: theme)
        switch style {
        case .filled:
            if tone == .neutral {
                return (Color.primary.opacity(0.12), Color.primary)
            }
            return (color, tone == .warning ? Color.black.opacity(0.8) : Color.white)
        case .outline:
            return (color.opacity(0.10), color)
        case .plain:
            return (Color.clear, color)
        }
    }

    private func switchTrack(on: Bool, color: Color) -> some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule()
                .fill(on ? color : Color.primary.opacity(0.18))
                .frame(width: 30, height: 18)
            Circle()
                .fill(Color.white)
                .frame(width: 14, height: 14)
                .padding(2)
                .shadow(color: Color.black.opacity(0.18), radius: 1, x: 0, y: 0.5)
        }
        .frame(width: 30, height: 18)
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

    private func textFont(_ size: GenuiWidgetBody.TextSize, mono: Bool) -> Font {
        let font: Font = switch size {
        case .display: theme.fonts.font(.title2).weight(.bold)
        case .h1: theme.fonts.font(.title3).weight(.semibold)
        case .h2: theme.fonts.font(.headline).weight(.semibold)
        case .h3: theme.fonts.font(.subheadline).weight(.semibold)
        case .body: theme.fonts.font(.subheadline)
        case .muted: theme.fonts.font(.footnote)
        case .caption: theme.fonts.font(.caption)
        }
        return mono ? font.monospaced() : font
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
