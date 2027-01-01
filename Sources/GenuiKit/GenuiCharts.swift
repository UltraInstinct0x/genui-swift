import SwiftUI

// MARK: - Chart math and palette

/// The arithmetic the charts share: nice axis ticks, compact tick labels and rounded values.
enum GenuiChartMath {
    /// Axis ticks on 1/2/5×10ⁿ steps covering [min, max] and zero, as the plugin draws them.
    static func niceTicks(_ minimum: Double, _ maximum: Double, target: Int = 4) -> [Double] {
        let lo = Swift.min(minimum, 0)
        let hi = Swift.max(maximum, 0)
        if lo == hi { return [0, 1] }
        let raw = (hi - lo) / Double(Swift.max(target, 1))
        let magnitude = pow(10, floor(log10(Swift.max(raw, Double.leastNonzeroMagnitude))))
        let normalized = raw / magnitude
        let step = (normalized <= 1 ? 1 : normalized <= 2 ? 2 : normalized <= 5 ? 5 : 10) * magnitude
        let start = floor(lo / step) * step
        let end = ceil(hi / step) * step
        var ticks: [Double] = []
        var value = start
        var guardCount = 0
        while value <= end + step / 2, guardCount < 100 {
            ticks.append(Swift.abs(value) < step / 1e6 ? 0 : value)
            value += step
            guardCount += 1
        }
        return ticks.isEmpty ? [0, 1] : ticks
    }

    /// Tick text: 1200 → 1.2k, 0.5 → 0.5, integers bare.
    static func formatTick(_ value: Double) -> String {
        let magnitude = Swift.abs(value)
        if magnitude >= 1e9 {
            let scaled = value / 1e9
            return "\(magnitude.truncatingRemainder(dividingBy: 1e9) == 0 ? String(Int(scaled)) : String(format: "%.1f", locale: posix, scaled))b"
        }
        if magnitude >= 1e6 {
            let scaled = value / 1e6
            return "\(magnitude.truncatingRemainder(dividingBy: 1e6) == 0 ? String(Int(scaled)) : String(format: "%.1f", locale: posix, scaled))m"
        }
        if magnitude >= 1000 {
            let scaled = value / 1000
            return "\(magnitude.truncatingRemainder(dividingBy: 1000) == 0 ? String(Int(scaled)) : String(format: "%.1f", locale: posix, scaled))k"
        }
        if value == value.rounded() && Swift.abs(value) < 1e15 { return String(Int(value)) }
        return formatNumber(value)
    }

    /// A number printed plainly: whole numbers unbroken, others rounded to two places.
    static func formatNumber(_ value: Double) -> String {
        guard value.isFinite else { return "" }
        if value == value.rounded() && Swift.abs(value) < 1e15 { return String(Int(value)) }
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() && Swift.abs(rounded) < 1e15 { return String(Int(rounded)) }
        return String(format: "%.2f", locale: posix, rounded)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
    }

    /// A plotted axis value: exponents for very large or very small values, two places otherwise.
    static func formatPlotTick(_ value: Double) -> String {
        let magnitude = Swift.abs(value)
        if magnitude >= 1e5 || (magnitude < 1e-3 && value != 0) {
            var text = String(format: "%.1e", locale: posix, value)
            // JS prints `1.2e+5`, not `1.2e+05`: drop the exponent's leading zero.
            if let e = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
                let mantissa = text[..<e]
                let exponent = text[text.index(after: e)...]
                let sign = exponent.first.map(String.init) ?? ""
                let digits = exponent.dropFirst().drop(while: { $0 == "0" })
                text = mantissa + "e" + sign + (digits.isEmpty ? "0" : String(digits))
            }
            return text
        }
        return formatNumber(value)
    }

    private static let posix = Locale(identifier: "en_US_POSIX")
}

/// A categorical palette for multi-series charts and plots, in the plugin's own family order.
enum GenuiChartPalette {
    static let colors: [Color] = [
        Color(red: 0.31, green: 0.56, blue: 0.97),
        Color(red: 0.24, green: 0.81, blue: 0.56),
        Color(red: 0.96, green: 0.72, blue: 0.25),
        Color(red: 1.00, green: 0.42, blue: 0.42),
        Color(red: 0.29, green: 0.64, blue: 0.90),
        Color(red: 0.45, green: 0.55, blue: 0.96),
        Color(red: 0.55, green: 0.62, blue: 0.74),
        Color(red: 0.53, green: 0.62, blue: 0.95),
    ]

    static func color(_ index: Int, count: Int, explicit: String?, palette: [String]?, fallback: Color) -> Color {
        if let explicit, let color = genuiColor(explicit) { return color }
        if let palette, !palette.isEmpty {
            if let color = genuiColor(palette[index % palette.count]) { return color }
            return colors[index % colors.count]
        }
        if count > 1 { return colors[index % colors.count] }
        return fallback
    }
}

/// A chart's categories aligned across its series: the plugin's label-and-occurrence keys keep repeated category
/// names apart while matching the same label across series.
enum GenuiChartSeries {
    struct Aligned {
        var labels: [String]
        var values: [[Double?]]
    }

    static func align(_ series: [GenuiChart.Series]) -> Aligned {
        let capped = Array(series.prefix(GenuiLimits.plotSeries))
        let maxCategories = capped.count * GenuiLimits.chartPoints
        var categoryKeys: [String] = []
        var labelsByKey: [String: String] = [:]
        var keysBySeries: [[String]] = []
        var valuesBySeries: [[String: Double]] = []
        for entry in capped {
            var occurrences: [String: Int] = [:]
            var values: [String: Double] = [:]
            var keys: [String] = []
            for datum in entry.data.prefix(GenuiLimits.chartPoints) {
                let occurrence = occurrences[datum.label] ?? 0
                occurrences[datum.label] = occurrence + 1
                let key = "\(datum.label)\u{0}\(occurrence)"
                labelsByKey[key] = datum.label
                keys.append(key)
                values[key] = datum.value
            }
            keysBySeries.append(keys)
            valuesBySeries.append(values)
        }
        for keys in keysBySeries {
            for (index, key) in keys.enumerated() {
                if categoryKeys.contains(key) || categoryKeys.count >= maxCategories { continue }
                let nextKeys = keys[(index + 1)...]
                if let nextIndex = nextKeys.compactMap({ categoryKeys.firstIndex(of: $0) }).first {
                    categoryKeys.insert(key, at: nextIndex)
                    continue
                }
                let previousKeys = keys[..<index].reversed()
                if let previousIndex = previousKeys.compactMap({ categoryKeys.firstIndex(of: $0) }).first {
                    categoryKeys.insert(key, at: previousIndex + 1)
                } else {
                    categoryKeys.append(key)
                }
            }
        }
        let labels = categoryKeys.map { labelsByKey[$0] ?? "" }
        let values = valuesBySeries.map { values in
            categoryKeys.map { key -> Double? in values[key] }
        }
        return Aligned(labels: labels, values: values)
    }
}

// MARK: - Chart

/// A quick comparison: bars (vertical or horizontal, grouped or stacked), a line or a donut. Drawn with SwiftUI's
/// own shapes and text — no web view, no chart engine, no network.
struct GenuiChartView: View {
    @Environment(\.genuiTheme) private var theme
    let chart: GenuiChart

    var body: some View {
        switch chart.kind {
        case .bars:
            if chart.horizontal { horizontalBars } else { verticalBars }
        case .line:
            lineChart
        case .donut:
            donut
        }
    }

    // MARK: Data

    private struct Prepared {
        var labels: [String]
        var values: [[Double?]]
        var grouped: [GenuiChart.Series]?
        var data: [GenuiChart.Datum]
    }

    private var prepared: Prepared {
        if let series = chart.series, !series.isEmpty {
            let aligned = GenuiChartSeries.align(series)
            return Prepared(labels: aligned.labels, values: aligned.values, grouped: Array(series.prefix(GenuiLimits.plotSeries)), data: [])
        }
        let data = Array(chart.data.prefix(GenuiLimits.chartPoints))
        return Prepared(labels: data.map(\.label), values: [data.map { Optional($0.value) }], grouped: nil, data: data)
    }

    private func seriesColor(_ index: Int, count: Int, explicit: String?) -> Color {
        GenuiChartPalette.color(index, count: count, explicit: explicit, palette: chart.palette, fallback: theme.accent)
    }

    private func legend(_ series: [GenuiChart.Series]) -> some View {
        GenuiRowLayout(spacing: 12, justify: .start, wrap: true) {
            ForEach(Array(series.enumerated()), id: \.offset) { index, entry in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(seriesColor(index, count: series.count, explicit: entry.color))
                        .frame(width: 10, height: 10)
                    Text(genuiInline(entry.label))
                        .font(theme.fonts.font(.caption))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Vertical bars

    private var verticalBars: some View {
        let prepared = prepared
        let labels = prepared.labels
        let values = prepared.values
        let grouped = prepared.grouped
        let isGrouped = grouped != nil && !(grouped?.isEmpty ?? true)
        let stacked = chart.stacked && isGrouped
        let seriesCount = values.count
        let showValues = labels.count <= 12
        let flat = values.flatMap { $0.compactMap { $0 } }
        let totals: [Double] = labels.indices.map { index in
            values.reduce(0.0) { sum, row in sum + max(0, index < row.count ? (row[index] ?? 0) : 0) }
        }
        let positiveMax = stacked ? (totals.max() ?? 0) : (flat.max() ?? 0)
        let ticks = GenuiChartMath.niceTicks(isGrouped ? 0 : (flat.min() ?? 0), positiveMax, target: 4)
        let lo = ticks.first ?? 0
        let hi = ticks.last ?? 1
        let colors: [Color] = (0..<seriesCount).map { index in
            isGrouped
                ? seriesColor(index, count: seriesCount, explicit: grouped?[index].color)
                : seriesColor(index, count: seriesCount, explicit: nil)
        }
        return VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in
                let padL: CGFloat = 40
                let padR: CGFloat = 8
                let padT: CGFloat = 14
                let padB: CGFloat = 24
                let plotW = max(1, size.width - padL - padR)
                let plotH = max(1, size.height - padT - padB)
                let span = hi - lo == 0 ? 1 : hi - lo
                let pct: (Double) -> CGFloat = { CGFloat(($0 - lo) / span) }
                let y: (CGFloat) -> CGFloat = { padT + (1 - $0) * plotH }
                let zero = pct(0)

                // Grid lines and y ticks.
                for tick in ticks {
                    let lineY = y(pct(tick))
                    var line = Path()
                    line.move(to: CGPoint(x: padL, y: lineY))
                    line.addLine(to: CGPoint(x: padL + plotW, y: lineY))
                    context.stroke(line, with: .color(tick == 0 ? Color.secondary.opacity(0.45) : Color.primary.opacity(0.08)), lineWidth: 1)
                    let text = context.resolve(Text(GenuiChartMath.formatTick(tick))
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary))
                    context.draw(text, at: CGPoint(x: padL - 6, y: lineY), anchor: .trailing)
                }

                guard !labels.isEmpty else { return }
                let slot = plotW / CGFloat(labels.count)
                let barWidth = min(slot * 0.6, 36)

                for (index, _) in labels.enumerated() {
                    let centerX = padL + slot * (CGFloat(index) + 0.5)
                    if stacked {
                        var cursor: CGFloat = 0
                        let total = totals[index]
                        for seriesIndex in 0..<seriesCount {
                            guard seriesIndex < values.count, index < values[seriesIndex].count, let value = values[seriesIndex][index] else { continue }
                            let v = max(0, value)
                            let segment = pct(v)
                            guard segment > 0 else { continue }
                            let rect = CGRect(x: centerX - barWidth / 2, y: y(cursor + segment), width: barWidth, height: max(0.5, segment * plotH))
                            context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(colors[seriesIndex]))
                            if segment * plotH >= 11 {
                                let label = context.resolve(Text(GenuiChartMath.formatNumber(value))
                                    .font(theme.fonts.font(.caption2))
                                    .foregroundStyle(.white))
                                context.draw(label, at: CGPoint(x: centerX, y: rect.midY), anchor: .center)
                            }
                            cursor += segment
                        }
                        if showValues {
                            let label = context.resolve(Text(GenuiChartMath.formatNumber(total))
                                .font(theme.fonts.font(.caption2))
                                .foregroundStyle(.secondary))
                            context.draw(label, at: CGPoint(x: centerX, y: y(pct(total)) - 4), anchor: .bottom)
                        }
                    } else if isGrouped {
                        let groupWidth = slot * 0.72
                        let perBar = groupWidth / CGFloat(max(seriesCount, 1))
                        for seriesIndex in 0..<seriesCount {
                            guard seriesIndex < values.count, index < values[seriesIndex].count, let value = values[seriesIndex][index] else { continue }
                            let v = max(0, value)
                            let top = pct(v)
                            let height = max(top - zero, 0) * plotH
                            guard height > 0 else { continue }
                            let x = centerX - groupWidth / 2 + perBar * CGFloat(seriesIndex) + perBar * 0.12
                            let rect = CGRect(x: x, y: y(top), width: max(1, perBar * 0.76), height: max(0.5, height))
                            context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(colors[seriesIndex]))
                            if showValues {
                                let label = context.resolve(Text(GenuiChartMath.formatNumber(v))
                                    .font(theme.fonts.font(.caption2))
                                    .foregroundStyle(.secondary))
                                context.draw(label, at: CGPoint(x: rect.midX, y: rect.minY - 2), anchor: .bottom)
                            }
                        }
                    } else {
                        let value = index < values[0].count ? (values[0][index] ?? 0) : 0
                        let top = max(pct(value), zero)
                        let bottom = min(pct(value), zero)
                        let height = max((top - bottom) * plotH, 1)
                        let rect = CGRect(x: centerX - barWidth / 2, y: y(top), width: barWidth, height: height)
                        let color = index < prepared.data.count ? (genuiColor(prepared.data[index].color) ?? colors[0]) : colors[0]
                        context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(color))
                        if showValues {
                            let label = context.resolve(Text(GenuiChartMath.formatNumber(value))
                                .font(theme.fonts.font(.caption2))
                                .foregroundStyle(.secondary))
                            context.draw(label, at: CGPoint(x: centerX, y: y(max(top, zero)) - 3), anchor: .bottom)
                        }
                    }
                }

                // Category labels under the plot.
                let maxChars = max(1, Int(slot / 6.5))
                for (index, label) in labels.enumerated() {
                    let centerX = padL + slot * (CGFloat(index) + 0.5)
                    let shown = label.count > maxChars ? String(label.prefix(max(1, maxChars - 1))) + "…" : label
                    let text = context.resolve(Text(shown)
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary))
                    context.draw(text, at: CGPoint(x: centerX, y: size.height - 4), anchor: .bottom)
                }
            }
            .frame(height: 176)
            .accessibilityHidden(true)

            if let grouped, isGrouped {
                legend(grouped)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chartSummary(prepared: prepared))
    }

    // MARK: Horizontal bars

    private var horizontalBars: some View {
        let prepared = prepared
        let labels = prepared.labels
        let values = prepared.values
        let grouped = prepared.grouped
        let isGrouped = grouped != nil && !(grouped?.isEmpty ?? true)
        let stacked = chart.stacked && isGrouped
        let seriesCount = values.count
        let showValues = labels.count <= 12
        let flat = values.flatMap { $0.compactMap { $0 } }
        let totals: [Double] = labels.indices.map { index in
            values.reduce(0.0) { sum, row in sum + max(0, index < row.count ? (row[index] ?? 0) : 0) }
        }
        let positiveMax = stacked ? (totals.max() ?? 0) : (flat.max() ?? 0)
        let scale = max(positiveMax, 1)
        let colors: [Color] = (0..<seriesCount).map { index in
            isGrouped
                ? seriesColor(index, count: seriesCount, explicit: grouped?[index].color)
                : seriesColor(index, count: seriesCount, explicit: nil)
        }
        return VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                    HStack(spacing: 8) {
                        Text(genuiInline(label))
                            .font(theme.fonts.font(.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(width: 88, alignment: .trailing)
                        if stacked {
                            let total = totals[index]
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.05))
                                    HStack(spacing: 0) {
                                        ForEach(0..<seriesCount, id: \.self) { seriesIndex in
                                            if seriesIndex < values.count, index < values[seriesIndex].count, let value = values[seriesIndex][index] {
                                                let v = max(0, value)
                                                let width = total <= 0 ? 0 : CGFloat(v / scale) * geometry.size.width
                                                Rectangle().fill(colors[seriesIndex]).frame(width: width)
                                            }
                                        }
                                    }
                                }
                            }
                            .frame(height: 10)
                        } else {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(0..<seriesCount, id: \.self) { seriesIndex in
                                    GeometryReader { geometry in
                                        ZStack(alignment: .leading) {
                                            RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.05))
                                            if seriesIndex < values.count, index < values[seriesIndex].count, let value = values[seriesIndex][index] {
                                                let v = max(0, value)
                                                RoundedRectangle(cornerRadius: 3)
                                                    .fill(colors[seriesIndex])
                                                    .frame(width: max(0, CGFloat(v / scale) * geometry.size.width))
                                            }
                                        }
                                    }
                                    .frame(height: isGrouped ? 7 : 10)
                                }
                            }
                        }
                        if showValues {
                            Text(horizontalValue(index: index, prepared: prepared, isGrouped: isGrouped, stacked: stacked, totals: totals))
                                .font(theme.fonts.font(.caption).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                }
            }
            if let grouped, isGrouped {
                legend(grouped)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chartSummary(prepared: prepared))
    }

    private func horizontalValue(index: Int, prepared: Prepared, isGrouped: Bool, stacked: Bool, totals: [Double]) -> String {
        if stacked || isGrouped { return GenuiChartMath.formatNumber(totals[index]) }
        guard index < prepared.data.count else { return "" }
        return GenuiChartMath.formatNumber(prepared.data[index].value)
    }

    // MARK: Line

    private var lineChart: some View {
        let prepared = prepared
        let labels = prepared.labels
        let values = prepared.values
        let grouped = prepared.grouped
        let isGrouped = grouped != nil && !(grouped?.isEmpty ?? true)
        let multi = values.count > 1
        let flat = values.flatMap { $0.compactMap { $0 } }
        let pointCount = values.map(\.count).max() ?? 0
        let ticks = GenuiChartMath.niceTicks(flat.min() ?? 0, flat.max() ?? 0, target: 4)
        let lo = ticks.first ?? 0
        let hi = ticks.last ?? 1
        let colors: [Color] = (0..<values.count).map { index in
            isGrouped
                ? seriesColor(index, count: values.count, explicit: grouped?[index].color)
                : seriesColor(index, count: values.count, explicit: nil)
        }
        return VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in
                let padL: CGFloat = 44
                let padR: CGFloat = 12
                let padT: CGFloat = 14
                let padB: CGFloat = 26
                let innerW = max(1, size.width - padL - padR)
                let innerH = max(1, size.height - padT - padB)
                let span = hi - lo == 0 ? 1 : hi - lo
                let x: (Int) -> CGFloat = { index in
                    padL + (pointCount <= 1 ? innerW / 2 : CGFloat(index) / CGFloat(max(1, pointCount - 1)) * innerW)
                }
                let y: (Double) -> CGFloat = { value in
                    padT + (1 - CGFloat((value - lo) / span)) * innerH
                }

                for tick in ticks {
                    let lineY = y(tick)
                    var line = Path()
                    line.move(to: CGPoint(x: padL, y: lineY))
                    line.addLine(to: CGPoint(x: padL + innerW, y: lineY))
                    context.stroke(line, with: .color(Color.primary.opacity(0.09)), lineWidth: 1)
                    let text = context.resolve(Text(GenuiChartMath.formatTick(tick))
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary))
                    context.draw(text, at: CGPoint(x: padL - 8, y: lineY), anchor: .trailing)
                }

                guard pointCount > 0, !flat.isEmpty else { return }

                // Single-series area wash under the line.
                if !multi, pointCount > 1, values[0].allSatisfy({ $0 != nil }) {
                    var area = Path()
                    area.move(to: CGPoint(x: x(0), y: y(lo)))
                    for (index, value) in values[0].enumerated() {
                        area.addLine(to: CGPoint(x: x(index), y: y(value ?? lo)))
                    }
                    area.addLine(to: CGPoint(x: x(pointCount - 1), y: y(lo)))
                    area.closeSubpath()
                    let color = colors.first ?? theme.accent
                    context.fill(area, with: .linearGradient(
                        Gradient(colors: [color.opacity(0.22), color.opacity(0.02)]),
                        startPoint: CGPoint(x: padL, y: padT),
                        endPoint: CGPoint(x: padL, y: padT + innerH)
                    ))
                }

                // One line per series; a missing point lifts the pen.
                for (seriesIndex, series) in values.enumerated() {
                    var path = Path()
                    var connected = false
                    for (index, value) in series.enumerated() {
                        guard let value else { connected = false; continue }
                        let point = CGPoint(x: x(index), y: y(value))
                        if connected { path.addLine(to: point) } else { path.move(to: point); connected = true }
                    }
                    context.stroke(path, with: .color(colors[seriesIndex]), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }

                // Dots on every point.
                for (seriesIndex, series) in values.enumerated() {
                    for (index, value) in series.enumerated() {
                        guard let value else { continue }
                        let point = CGPoint(x: x(index), y: y(value))
                        let radius: CGFloat = multi ? 3 : 3.5
                        context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(colors[seriesIndex]))
                    }
                }

                // Sampled x labels, one per ~64px of plot.
                let labelStep = max(1, Int(ceil(Double(pointCount) / Double(max(1, Int(innerW / 64))))))
                let spacing = innerW / CGFloat(max(1, pointCount - 1)) * CGFloat(labelStep)
                let maxChars = max(1, Int(spacing / 6.5))
                for (index, label) in labels.enumerated() where index % labelStep == 0 {
                    let shown = label.count > maxChars ? String(label.prefix(max(1, maxChars - 1))) + "…" : label
                    let text = context.resolve(Text(shown)
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary))
                    context.draw(text, at: CGPoint(x: x(index), y: size.height - 4), anchor: .bottom)
                }
            }
            .frame(height: 176)
            .accessibilityHidden(true)

            if let grouped, isGrouped, grouped.count > 1 {
                legend(grouped)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chartSummary(prepared: prepared))
    }

    // MARK: Donut

    private var donut: some View {
        let data = Array(chart.data.prefix(GenuiLimits.chartPoints))
        let clamped = data.map { max(0, $0.value) }
        let sum = clamped.reduce(0, +)
        let total = sum > 0 ? sum : 1
        let totalText: String = {
            if sum >= 1000 {
                let scaled = (sum / 100).rounded() / 10
                return "\(GenuiChartMath.formatNumber(scaled))k"
            }
            if sum == sum.rounded() && Swift.abs(sum) < 1e15 { return String(Int(sum)) }
            return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), sum)
        }()
        var start: Double = 0
        var slices: [(start: Double, end: Double, color: Color)] = []
        for (index, value) in clamped.enumerated() {
            let fraction = value / total
            let color: Color
            if let explicit = data[index].color, let parsed = genuiColor(explicit) {
                color = parsed
            } else if let palette = chart.palette, !palette.isEmpty {
                color = genuiColor(palette[index % palette.count]) ?? GenuiChartPalette.colors[index % GenuiChartPalette.colors.count]
            } else if data.count > 1 {
                color = GenuiChartPalette.colors[index % GenuiChartPalette.colors.count]
            } else {
                color = theme.accent
            }
            slices.append((start, start + fraction, color))
            start += fraction
        }
        return HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 18)
                ForEach(Array(slices.enumerated()), id: \.offset) { _, slice in
                    if slice.end > slice.start {
                        Circle()
                            .trim(from: CGFloat(slice.start), to: CGFloat(min(1, slice.end)))
                            .stroke(slice.color, style: StrokeStyle(lineWidth: 18, lineCap: .butt))
                            .rotationEffect(.degrees(-90))
                    }
                }
                VStack(spacing: 0) {
                    Text(totalText)
                        .font(theme.fonts.font(.title3).weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                    Text("Total")
                        .font(theme.fonts.font(.caption2))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 160, height: 160)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(data.enumerated()), id: \.offset) { index, datum in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(slices.indices.contains(index) ? slices[index].color : theme.accent)
                            .frame(width: 9, height: 9)
                        Text(genuiInline(datum.label))
                            .font(theme.fonts.font(.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        Text("\(GenuiChartMath.formatNumber(datum.value)) · \(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), (clamped.indices.contains(index) ? clamped[index] : 0) / total * 100))%")
                            .font(theme.fonts.font(.caption2).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Donut chart, \(data.count) slices, total \(totalText)")
    }

    // MARK: Summary

    private func chartSummary(prepared: Prepared) -> String {
        let kind: String = switch chart.kind {
        case .bars: "Bar chart"
        case .line: "Line chart"
        case .donut: "Donut chart"
        }
        if prepared.values.count > 1 {
            return "\(kind), \(prepared.values.count) series, \(prepared.labels.count) categories"
        }
        return "\(kind), \(prepared.labels.count) points"
    }
}
