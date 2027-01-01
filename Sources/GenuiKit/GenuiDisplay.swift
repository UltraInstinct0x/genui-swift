import SwiftUI

// MARK: - Layout: divider, spacer, arrow

/// A line between sections; with a label it is a chapter break with a hairline on either side.
struct GenuiDividerView: View {
    let divider: GenuiDivider
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        if let label = divider.label, !label.isEmpty {
            HStack(spacing: 10) {
                hairline
                Text(genuiInline(label))
                    .font(theme.fonts.font(.footnote).weight(.semibold))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                hairline
            }
            .padding(.vertical, 6)
        } else {
            hairline.padding(.vertical, 2)
        }
    }

    private var hairline: some View {
        Rectangle().fill(theme.border).frame(height: 1).frame(maxWidth: .infinity)
    }
}

/// Empty space: grows across a row to push what is beside it apart, and takes no room stacked.
struct GenuiSpacerView: View {
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
    }
}

/// A hairline connector between two parts of a figure, with a chevron head and an optional label.
struct GenuiArrowView: View {
    let arrow: GenuiArrow
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        let down = arrow.dir == .down
        let length = CGFloat(arrow.length ?? (down ? 26 : 32))
        Group {
            if down {
                VStack(spacing: 2) {
                    shaft(length: length, down: true)
                    label
                }
            } else {
                HStack(spacing: 4) {
                    shaft(length: length, down: false)
                    label
                }
            }
        }
    }

    private func shaft(length: CGFloat, down: Bool) -> some View {
        Canvas { context, _ in
            var path = Path()
            if down {
                path.move(to: CGPoint(x: 7, y: 1))
                path.addLine(to: CGPoint(x: 7, y: length - 7))
                path.move(to: CGPoint(x: 2.5, y: length - 8))
                path.addLine(to: CGPoint(x: 7, y: length - 2))
                path.addLine(to: CGPoint(x: 11.5, y: length - 8))
            } else {
                path.move(to: CGPoint(x: 1, y: 7))
                path.addLine(to: CGPoint(x: length - 7, y: 7))
                path.move(to: CGPoint(x: length - 8, y: 2.5))
                path.addLine(to: CGPoint(x: length - 2, y: 7))
                path.addLine(to: CGPoint(x: length - 8, y: 11.5))
            }
            context.stroke(path, with: .color(.secondary.opacity(0.7)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        .frame(width: down ? 14 : length, height: down ? length : 14)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var label: some View {
        if let text = arrow.label, !text.isEmpty {
            Text(genuiInline(text))
                .font(theme.fonts.font(.caption))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Hero

/// The opening of a report: one big number, its title and a tone that washes the cover.
struct GenuiHeroView: View {
    let hero: GenuiHero
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let label = hero.label, !label.isEmpty {
                        Text(genuiInline(label))
                            .font(theme.fonts.font(.caption).weight(.bold))
                            .textCase(.uppercase)
                            .kerning(0.8)
                            .foregroundStyle(.secondary)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if let value = hero.value, !value.isEmpty {
                            Text(value)
                                .font(theme.fonts.font(.largeTitle).weight(.bold).monospacedDigit())
                                .foregroundStyle(.primary)
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                        }
                        if let delta = hero.delta { deltaText(delta) }
                    }
                }
                Spacer(minLength: 0)
                if let spark = hero.spark {
                    GenuiSparkline(values: spark, line: tone)
                        .frame(width: 132, height: 32)
                }
            }
            Text(genuiInline(hero.title))
                .font(theme.fonts.font(.title2).weight(.bold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle = hero.subtitle, !subtitle.isEmpty {
                Text(genuiInline(subtitle))
                    .font(theme.fonts.font(.callout))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [tone.opacity(0.18), theme.surface, theme.surface], startPoint: .topTrailing, endPoint: .bottomLeading),
            in: .rect(cornerRadius: theme.cornerRadius)
        )
        .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(theme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var tone: Color {
        switch hero.tone {
        case .accent: theme.accent
        case .success: theme.success
        case .warning: theme.warning
        case .danger: theme.danger
        }
    }

    private func deltaText(_ delta: String) -> some View {
        let color = hero.falling ? theme.danger : theme.success
        return Text(genuiInline(delta))
            .font(theme.fonts.font(.footnote).weight(.medium).monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(color.opacity(0.14), in: .rect(cornerRadius: 5))
    }
}

// MARK: - Progress

/// How far something is: a track (with a goal mark) or a ring, 0 to 100.
struct GenuiProgressView: View {
    let progress: GenuiProgress
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        if progress.variant == .ring {
            ring
        } else {
            bar
        }
    }

    private var value: Double { min(100, max(0, progress.value)) }

    private var bar: some View {
        VStack(alignment: .leading, spacing: 6) {
            if progress.label != nil || progress.valueLabel != nil {
                HStack(spacing: 8) {
                    if let label = progress.label {
                        Text(genuiInline(label))
                            .font(theme.fonts.font(.caption))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if let valueLabel = progress.valueLabel {
                        Text(genuiInline(valueLabel))
                            .font(theme.fonts.font(.caption).weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.07))
                        .overlay(Capsule().strokeBorder(theme.border, lineWidth: 1))
                    Capsule()
                        .fill(theme.accent)
                        .frame(width: geometry.size.width * value / 100)
                    if let target = progress.target {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.65))
                            .frame(width: 2)
                            .offset(x: min(geometry.size.width - 2, max(0, geometry.size.width * min(100, max(0, target)) / 100 - 1)))
                    }
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(progress.label ?? progress.valueLabel ?? "Progress")
        .accessibilityValue("\(GenuiTable.format(value))%")
    }

    private var ring: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: CGFloat(value / 100))
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(GenuiTable.format(value))%")
                    .font(theme.fonts.font(.title3).weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
            .frame(width: 92, height: 92)
            if progress.label != nil || progress.valueLabel != nil {
                VStack(alignment: .leading, spacing: 2) {
                    if let label = progress.label {
                        Text(genuiInline(label))
                            .font(theme.fonts.font(.body).weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                    if let valueLabel = progress.valueLabel {
                        Text(genuiInline(valueLabel))
                            .font(theme.fonts.font(.footnote))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(progress.label ?? progress.valueLabel ?? "Progress")
        .accessibilityValue("\(GenuiTable.format(value))%")
    }
}

// MARK: - Avatar

/// A person's initials on a coloured circle: the block's colour when it names one, a palette by name otherwise.
struct GenuiAvatarView: View {
    let avatar: GenuiAvatar

    var body: some View {
        ZStack {
            Circle().fill(fill)
            Text(String(avatar.name.prefix(1)).uppercased())
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: 32, height: 32)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .accessibilityLabel(avatar.name)
    }

    private var fill: Color {
        if let named = genuiColor(avatar.color) { return named }
        // The plugin's hash: h = (h * 31 + charCode) mod 2^32, one of eight colours.
        var hash: UInt32 = 0
        for unit in avatar.name.utf16 {
            hash = hash &* 31 &+ UInt32(unit)
        }
        return Self.palette[Int(hash % UInt32(Self.palette.count))]
    }

    private static let palette: [Color] = [
        Color(red: 0.47, green: 0.42, blue: 0.90),
        Color(red: 0.40, green: 0.36, blue: 0.82),
        Color(red: 0.29, green: 0.56, blue: 0.93),
        Color(red: 0.25, green: 0.78, blue: 0.55),
        Color(red: 0.93, green: 0.67, blue: 0.23),
        Color(red: 0.92, green: 0.38, blue: 0.38),
        Color(red: 0.57, green: 0.53, blue: 0.95),
        Color(red: 0.48, green: 0.55, blue: 0.68),
    ]
}

// MARK: - Timeline

/// Events on a rail, each with its title, its time and a line of what happened.
struct GenuiTimelineView: View {
    let timeline: GenuiTimeline
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(timeline.items.enumerated()), id: \.offset) { index, item in
                let last = index == timeline.items.count - 1
                HStack(alignment: .top, spacing: 12) {
                    ZStack(alignment: .center) {
                        Circle().fill(theme.accent.opacity(0.16)).frame(width: 15, height: 15)
                        Circle().fill(theme.accent).frame(width: 9, height: 9)
                    }
                    .frame(width: 10, height: 15)
                    .padding(.top, 4)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(genuiInline(item.title))
                                .font(theme.fonts.font(.body).weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 4)
                            if let time = item.time {
                                Text(genuiInline(time))
                                    .font(theme.fonts.font(.caption).monospaced())
                                    .foregroundStyle(.tertiary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                        }
                        if let desc = item.desc, !desc.isEmpty {
                            Text(genuiInline(desc))
                                .font(theme.fonts.font(.callout))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.bottom, last ? 0 : 18)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .topLeading) {
                    if !last {
                        GeometryReader { proxy in
                            Rectangle()
                                .fill(theme.border)
                                .frame(width: 1, height: max(0, proxy.size.height - 16))
                                .offset(x: 4.5, y: 16)
                        }
                        .frame(width: 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Steps

/// A procedure or phases, with the finished ones checked and the current one accented.
struct GenuiStepsView: View {
    let steps: GenuiSteps
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        let current = min(steps.steps.count, max(0, steps.current ?? steps.steps.count))
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(steps.steps.enumerated()), id: \.offset) { index, step in
                let done = index < current
                let active = index == current
                let last = index == steps.steps.count - 1
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle().fill(markerFill(done: done, active: active))
                        Circle().strokeBorder(markerBorder(done: done, active: active), lineWidth: 1)
                        if done {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(theme.success)
                        } else {
                            Text("\(index + 1)")
                                .font(theme.fonts.font(.caption).weight(.bold))
                                .foregroundStyle(active ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.secondary))
                        }
                    }
                    .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(genuiInline(step.title))
                            .font(theme.fonts.font(.body).weight(.semibold))
                            .foregroundStyle(active ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.primary))
                        if let desc = step.desc, !desc.isEmpty {
                            Text(genuiInline(desc))
                                .font(theme.fonts.font(.footnote))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 2)
                    Spacer(minLength: 0)
                }
                .overlay(alignment: .topLeading) {
                    if !last {
                        GeometryReader { proxy in
                            Rectangle()
                                .fill(done ? theme.success.opacity(0.45) : theme.border)
                                .frame(width: 1, height: max(0, proxy.size.height - 27 + 12))
                                .offset(x: 11.5, y: 27)
                        }
                        .frame(width: 24)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func markerFill(done: Bool, active: Bool) -> Color {
        if done { return theme.success.opacity(0.18) }
        if active { return theme.accent.opacity(0.16) }
        return theme.surface
    }

    private func markerBorder(done: Bool, active: Bool) -> Color {
        if done { return theme.success.opacity(0.55) }
        if active { return theme.accent }
        return theme.border
    }
}

// MARK: - Breadcrumb

/// Where something is: a path of names, the last one the place itself.
struct GenuiBreadcrumbView: View {
    let breadcrumb: GenuiBreadcrumb
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        GenuiRowLayout(spacing: 6, justify: .start, wrap: true) {
            ForEach(Array(breadcrumb.items.enumerated()), id: \.offset) { index, item in
                let last = index == breadcrumb.items.count - 1
                HStack(spacing: 6) {
                    Text(genuiInline(item))
                        .font(theme.fonts.font(.callout))
                        .fontWeight(last ? .semibold : .regular)
                        .foregroundStyle(last ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    if !last {
                        Text("/")
                            .font(theme.fonts.font(.callout))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Icon

/// A glyph from the plugin's named set, optionally on a tinted plate. An unknown name is a quiet dot.
struct GenuiIconView: View {
    let icon: GenuiIcon
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        let size = GenuiIcons.size(icon.size)
        let color = toneColor
        Group {
            if let symbol = GenuiIcons.symbolName(for: icon.name) {
                Image(systemName: symbol)
                    .font(.system(size: size, weight: .regular))
                    .foregroundStyle(color)
                    .frame(width: size, height: size)
            } else {
                Circle()
                    .fill(color.opacity(0.55))
                    .frame(width: size * 0.4, height: size * 0.4)
                    .frame(width: size, height: size)
            }
        }
        .padding(icon.tile ? 7 : 0)
        .background {
            if icon.tile {
                RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.16))
            }
        }
        .accessibilityHidden((icon.label ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
        .accessibilityLabel(icon.label ?? "")
    }

    private var toneColor: Color {
        switch icon.tone {
        case .default: .primary
        case .muted: .secondary
        case .info: theme.accent
        case .success: theme.success
        case .warning: theme.warning
        case .danger: theme.danger
        }
    }
}

// MARK: - File tree

/// Folders and files, indented; folders fold when tapped and start open.
struct GenuiFileTreeView: View {
    let tree: GenuiFileTree
    @State private var collapsed: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(tree.items.enumerated()), id: \.offset) { index, item in
                GenuiFileTreeRow(item: item, depth: 0, path: String(index), collapsed: $collapsed)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GenuiFileTreeRow: View {
    let item: GenuiFileTree.Item
    let depth: Int
    let path: String
    @Binding var collapsed: Set<String>
    @Environment(\.genuiTheme) private var theme

    var body: some View {
        let isDir = item.isDirectory
        let isOpen = !collapsed.contains(path)
        VStack(alignment: .leading, spacing: 0) {
            if isDir {
                Button {
                    if isOpen { collapsed.insert(path) } else { collapsed.remove(path) }
                } label: {
                    rowLabel(isDir: true, isOpen: isOpen)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.name), folder\(isOpen ? "" : ", collapsed")")
            } else {
                rowLabel(isDir: false, isOpen: true)
            }
            if isDir, isOpen {
                ForEach(Array(item.children.enumerated()), id: \.offset) { index, child in
                    GenuiFileTreeRow(item: child, depth: depth + 1, path: "\(path)/\(index)", collapsed: $collapsed)
                }
            }
        }
    }

    private func rowLabel(isDir: Bool, isOpen: Bool) -> some View {
        HStack(spacing: 6) {
            Text(isDir ? "▸" : "")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(isDir && isOpen ? 90 : 0))
                .frame(width: 10)
            Image(systemName: isDir ? "folder.fill" : "doc")
                .font(.system(size: 13))
                .foregroundStyle(isDir ? theme.accent : Color.secondary)
                .frame(width: 14)
            Text(item.name)
                .font(theme.fonts.font(.footnote).monospaced())
                .fontWeight(isDir ? .semibold : .regular)
                .foregroundStyle(isDir ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.leading, CGFloat(depth * 14 + 4))
        .padding(.trailing, 4)
        .frame(minHeight: 26)
        .contentShape(.rect)
    }
}
