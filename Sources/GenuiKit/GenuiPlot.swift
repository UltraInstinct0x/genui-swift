import Foundation
import SwiftUI

// MARK: - Safe math

/// The plugin's whitelisted math grammar (`safe-math.ts`): no `eval`, no reflection — a small recursive-descent
/// parser over numbers, `x`, parameters, constants, the listed functions and `+ - * / % ^`.
enum GenuiMath {
    static let maxExpressionLength = 512
    static let maxDepth = 32

    static let constants: [String: Double] = [
        "pi": Double.pi,
        "e": M_E,
        "tau": Double.pi * 2,
    ]

    static let functions: Set<String> = [
        "sin", "cos", "tan", "asin", "acos", "atan", "sqrt", "cbrt", "exp", "log", "ln",
        "abs", "floor", "ceil", "round", "min", "max", "pow",
    ]

    /// Compile an expression for plotting: unknown single lowercase letters are implicit parameters with value 1,
    /// declared parameters (and `x`) take their own values, constants win over parameters as on the web.
    static func compile(_ expression: String, params: [String: Double] = [:]) -> ((Double) -> Double)? {
        guard expression.count <= maxExpressionLength, params.values.allSatisfy(\.isFinite) else { return nil }
        var parser = Parser(source: Array(expression), params: params)
        guard let node = try? parser.parse() else { return nil }
        return { x in node.evaluate(x) }
    }

    /// Sample an expression over [xMin, xMax], keeping finite points (non-finite samples are skipped, as on the web).
    static func sample(_ expression: String, from xMin: Double, to xMax: Double, count: Int = 240, params: [String: Double] = [:]) -> [(x: Double, y: Double)] {
        guard let fn = compile(expression, params: params), xMin.isFinite, xMax.isFinite, xMax > xMin, count >= 2 else { return [] }
        let step = (xMax - xMin) / Double(count - 1)
        var points: [(x: Double, y: Double)] = []
        points.reserveCapacity(count)
        for index in 0..<count {
            let x = xMin + step * Double(index)
            let y = fn(x)
            if y.isFinite { points.append((x, y)) }
        }
        return points
    }
}

private indirect enum GenuiMathNode {
    case constant(Double)
    case x
    case negate(GenuiMathNode)
    case binary(Character, GenuiMathNode, GenuiMathNode)
    case call(String, [GenuiMathNode])

    func evaluate(_ x: Double) -> Double {
        switch self {
        case .constant(let value): return value
        case .x: return x
        case .negate(let operand): return -operand.evaluate(x)
        case .binary(let op, let left, let right):
            let a = left.evaluate(x)
            let b = right.evaluate(x)
            switch op {
            case "+": return a + b
            case "-": return a - b
            case "*": return a * b
            case "/": return a / b
            case "%": return a.truncatingRemainder(dividingBy: b)
            case "^": return pow(a, b)
            default: return .nan
            }
        case .call(let name, let arguments):
            let values = arguments.map { $0.evaluate(x) }
            switch name {
            case "sin": return sin(values.first ?? .nan)
            case "cos": return cos(values.first ?? .nan)
            case "tan": return tan(values.first ?? .nan)
            case "asin": return asin(values.first ?? .nan)
            case "acos": return acos(values.first ?? .nan)
            case "atan": return atan(values.first ?? .nan)
            case "sqrt": return sqrt(values.first ?? .nan)
            case "cbrt":
                let value = values.first ?? .nan
                return value < 0 ? -pow(-value, 1.0 / 3.0) : pow(value, 1.0 / 3.0)
            case "exp": return exp(values.first ?? .nan)
            case "log": return log10(values.first ?? .nan)
            case "ln": return log(values.first ?? .nan)
            case "abs": return abs(values.first ?? .nan)
            case "floor": return floor(values.first ?? .nan)
            case "ceil": return ceil(values.first ?? .nan)
            case "round": return round(values.first ?? .nan)
            case "min": return values.min() ?? .infinity
            case "max": return values.max() ?? -.infinity
            case "pow": return pow(values.first ?? .nan, values.count > 1 ? values[1] : .nan)
            default: return .nan
            }
        }
    }
}

private struct Parser {
    let source: [Character]
    var index = 0
    let params: [String: Double]

    struct Failure: Error {}

    mutating func parse() throws -> GenuiMathNode {
        let node = try parseExpr(depth: 0)
        skipWhitespace()
        guard index >= source.count else { throw Failure() }
        return node
    }

    private mutating func skipWhitespace() {
        while index < source.count, source[index].isWhitespace { index += 1 }
    }

    private func peek() -> Character? {
        index < source.count ? source[index] : nil
    }

    private mutating func parseExpr(depth: Int) throws -> GenuiMathNode {
        var left = try parseTerm(depth: depth)
        while true {
            skipWhitespace()
            guard let op = peek(), op == "+" || op == "-" else { return left }
            index += 1
            let right = try parseTerm(depth: depth)
            left = .binary(op, left, right)
        }
    }

    private mutating func parseTerm(depth: Int) throws -> GenuiMathNode {
        var left = try parseUnary(depth: depth)
        while true {
            skipWhitespace()
            guard let op = peek(), op == "*" || op == "/" || op == "%" else { return left }
            index += 1
            let right = try parseUnary(depth: depth)
            left = .binary(op, left, right)
        }
    }

    private mutating func parseUnary(depth: Int) throws -> GenuiMathNode {
        skipWhitespace()
        guard let c = peek(), c == "-" || c == "+" else { return try parsePower(depth: depth) }
        index += 1
        guard depth + 1 <= GenuiMath.maxDepth else { throw Failure() }
        let operand = try parseUnary(depth: depth + 1)
        return c == "-" ? .negate(operand) : operand
    }

    private mutating func parsePower(depth: Int) throws -> GenuiMathNode {
        let base = try parseAtom(depth: depth)
        skipWhitespace()
        if peek() == "^" {
            index += 1
            guard depth + 1 <= GenuiMath.maxDepth else { throw Failure() }
            let exponent = try parsePower(depth: depth + 1)
            return .binary("^", base, exponent)
        }
        return base
    }

    private mutating func parseAtom(depth: Int) throws -> GenuiMathNode {
        skipWhitespace()
        guard let c = peek() else { throw Failure() }
        if c == "(" {
            index += 1
            guard depth + 1 <= GenuiMath.maxDepth else { throw Failure() }
            let inner = try parseExpr(depth: depth + 1)
            skipWhitespace()
            guard peek() == ")" else { throw Failure() }
            index += 1
            return inner
        }
        if c.isASCII && (c.isNumber || c == ".") { return try parseNumber() }
        if c.isASCII && (c.isLetter || c == "_") { return try parseIdentifier(depth: depth) }
        throw Failure()
    }

    private mutating func parseNumber() throws -> GenuiMathNode {
        let start = index
        var sawDigit = false
        while index < source.count, source[index].isASCII, source[index].isNumber {
            sawDigit = true
            index += 1
        }
        if peek() == "." {
            index += 1
            while index < source.count, source[index].isASCII, source[index].isNumber {
                sawDigit = true
                index += 1
            }
        }
        guard sawDigit else { throw Failure() }
        if let e = peek(), e == "e" || e == "E" {
            index += 1
            if let sign = peek(), sign == "+" || sign == "-" { index += 1 }
            let exponentStart = index
            while index < source.count, source[index].isASCII, source[index].isNumber { index += 1 }
            guard index > exponentStart else { throw Failure() }
        }
        var text = String(source[start..<index])
        if text.hasPrefix(".") { text = "0" + text }
        if text.hasSuffix(".") { text += "0" }
        guard let value = Double(text), value.isFinite else { throw Failure() }
        return .constant(value)
    }

    private mutating func parseIdentifier(depth: Int) throws -> GenuiMathNode {
        let start = index
        while index < source.count, source[index].isASCII, source[index].isLetter || source[index].isNumber || source[index] == "_" {
            index += 1
        }
        let name = String(source[start..<index])
        skipWhitespace()
        if peek() == "(" {
            guard GenuiMath.functions.contains(name) else { throw Failure() }
            index += 1
            var arguments: [GenuiMathNode] = []
            skipWhitespace()
            if peek() == ")" {
                index += 1
            } else {
                while true {
                    guard depth + 1 <= GenuiMath.maxDepth else { throw Failure() }
                    arguments.append(try parseExpr(depth: depth + 1))
                    skipWhitespace()
                    let separator = peek()
                    if separator == "," { index += 1; continue }
                    if separator == ")" { index += 1; break }
                    throw Failure()
                }
            }
            return .call(name, arguments)
        }
        if let constant = GenuiMath.constants[name] { return .constant(constant) }
        if name == "x" { return .x }
        if let value = params[name] { return .constant(value) }
        // An undeclared single lowercase letter is an implicit parameter with value 1 (never a global name).
        if name.count == 1, let letter = name.first, letter.isASCII, letter.isLowercase { return .constant(1) }
        throw Failure()
    }
}

// MARK: - Plot view

/// Mathematical functions of x as a chart: grid, axes, one drawn curve per series, a legend and the parameter values
/// they were drawn at. The web block's sliders and play button are interaction; here the plot shows the declared
/// values, without a remote fetch and without touching the host's theme.
struct GenuiPlotView: View {
    @Environment(\.genuiTheme) private var theme
    let plot: GenuiPlot

    private static let samples = 240

    var body: some View {
        let xMin = plot.xMin ?? -5
        let xMax = plot.xMax ?? 5
        let validDomain = xMin.isFinite && xMax.isFinite && xMax > xMin
        let prepared = validDomain ? sampleAll(xMin: xMin, xMax: xMax) : []
        let hasData = prepared.contains { !$0.points.isEmpty }
        let allPoints = prepared.flatMap(\.points)
        let auto = fitY(allPoints)
        let lo = plot.yMin ?? auto.lo
        let hi = plot.yMax ?? auto.hi
        let validY = lo.isFinite && hi.isFinite && hi > lo
        let xTicks = validDomain ? plotTicks(xMin, xMax) : []
        let yTicks = validY ? plotTicks(lo, hi) : []
        let invalidSeries = prepared.filter { $0.points.isEmpty }.map(\.series)

        VStack(alignment: .leading, spacing: 8) {
            if let title = plot.title, !title.isEmpty {
                Text(genuiInline(title))
                    .font(theme.fonts.font(.callout).weight(.semibold))
                    .foregroundStyle(.primary)
            }
            if validDomain, hasData, validY {
                Canvas { context, size in
                    drawPlot(context: context, size: size, xMin: xMin, xMax: xMax, lo: lo, hi: hi, xTicks: xTicks, yTicks: yTicks, prepared: prepared)
                }
                .frame(height: 220)
                .accessibilityHidden(true)
            } else {
                GenuiNote(text: validDomain ? "This plot's expressions could not be drawn." : "This plot's x range is empty, so it has nothing to draw.", icon: "function")
            }
            if !invalidSeries.isEmpty, hasData {
                ForEach(Array(invalidSeries.enumerated()), id: \.offset) { _, entry in
                    GenuiNote(text: "Could not draw \(entry.expr)", icon: "function")
                }
            }
            if plot.series.count > 1 || hasParams {
                legend
            }
            if hasParams, validDomain, hasData {
                parameters
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plot.title ?? "Function plot")
        .accessibilityValue(accessibilitySummary(prepared: prepared))
    }

    private var hasParams: Bool {
        plot.series.contains { !$0.params.isEmpty }
    }

    private struct Sampled {
        var series: GenuiPlot.Series
        var points: [(x: Double, y: Double)]
    }

    private func sampleAll(xMin: Double, xMax: Double) -> [Sampled] {
        plot.series.prefix(GenuiLimits.plotSeries).map { series in
            var params: [String: Double] = [:]
            for param in series.params.prefix(GenuiLimits.plotParams) { params[param.name] = param.value }
            let points = GenuiMath.sample(series.expr, from: xMin, to: xMax, count: Self.samples, params: params)
            return Sampled(series: series, points: points)
        }
    }

    private func fitY(_ points: [(x: Double, y: Double)]) -> (lo: Double, hi: Double) {
        var low = Double.infinity
        var high = -Double.infinity
        for point in points {
            if point.y < low { low = point.y }
            if point.y > high { high = point.y }
        }
        guard low.isFinite, high.isFinite else { return (-1, 1) }
        if low == high { low -= 1; high += 1 }
        let pad = (high - low) * 0.08
        return (low - pad, high + pad)
    }

    /// Plot ticks: a step on 1/2/5×10ⁿ chosen so about five land on the range.
    private func plotTicks(_ minimum: Double, _ maximum: Double, target: Int = 5) -> [Double] {
        let span = maximum - minimum
        guard span.isFinite, span > 0 else { return [] }
        let step = pow(10, floor(log10(span / Double(target))))
        let error = span / Double(target) / step
        let multiplier: Double = error >= 7.5 ? 10 : error >= 3.5 ? 5 : error >= 1.5 ? 2 : 1
        let size = step * multiplier
        var ticks: [Double] = []
        var value = ceil(minimum / size) * size
        var guardCount = 0
        while value <= maximum + size * 1e-9, guardCount < 100 {
            ticks.append((value * 1e9).rounded() / 1e9)
            value += size
            guardCount += 1
        }
        return ticks
    }

    private func seriesColor(_ index: Int, explicit: String?) -> Color {
        GenuiChartPalette.color(index, count: plot.series.count, explicit: explicit, palette: nil, fallback: theme.accent)
    }

    private func drawPlot(context: GraphicsContext, size: CGSize, xMin: Double, xMax: Double, lo: Double, hi: Double, xTicks: [Double], yTicks: [Double], prepared: [Sampled]) {
        let padL: CGFloat = 34
        let padR: CGFloat = 10
        let padT: CGFloat = 14
        let padB: CGFloat = 24
        let plotW = max(1, size.width - padL - padR)
        let plotH = max(1, size.height - padT - padB)
        let fromX: (Double) -> CGFloat = { x in padL + CGFloat((x - xMin) / (xMax - xMin)) * plotW }
        let toY: (Double) -> CGFloat = { y in padT + (1 - CGFloat((y - lo) / (hi - lo))) * plotH }

        // Grid and ticks.
        for tick in yTicks {
            let y = toY(tick)
            var line = Path()
            line.move(to: CGPoint(x: padL, y: y))
            line.addLine(to: CGPoint(x: padL + plotW, y: y))
            context.stroke(line, with: .color(Color.primary.opacity(0.08)), lineWidth: 1)
            let text = context.resolve(Text(GenuiChartMath.formatPlotTick(tick))
                .font(theme.fonts.font(.caption2))
                .foregroundStyle(.secondary))
            context.draw(text, at: CGPoint(x: padL - 6, y: y), anchor: .trailing)
        }
        for tick in xTicks {
            let x = fromX(tick)
            var line = Path()
            line.move(to: CGPoint(x: x, y: padT))
            line.addLine(to: CGPoint(x: x, y: padT + plotH))
            context.stroke(line, with: .color(Color.primary.opacity(0.08)), lineWidth: 1)
            let text = context.resolve(Text(GenuiChartMath.formatPlotTick(tick))
                .font(theme.fonts.font(.caption2))
                .foregroundStyle(.secondary))
            context.draw(text, at: CGPoint(x: x, y: padT + plotH + 4), anchor: .top)
        }

        // Axes.
        var axes = Path()
        axes.move(to: CGPoint(x: padL, y: padT + plotH))
        axes.addLine(to: CGPoint(x: padL + plotW, y: padT + plotH))
        axes.move(to: CGPoint(x: padL, y: padT))
        axes.addLine(to: CGPoint(x: padL, y: padT + plotH))
        context.stroke(axes, with: .color(Color.secondary.opacity(0.45)), lineWidth: 1)

        let baseline = toY(lo)
        for (index, entry) in prepared.enumerated() where !entry.points.isEmpty {
            let color = seriesColor(index, explicit: entry.series.color)
            let kind = entry.series.kind ?? .line
            switch kind {
            case .scatter:
                for point in entry.points {
                    let p = CGPoint(x: fromX(point.x), y: toY(point.y))
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2)), with: .color(color))
                }
            case .area:
                guard entry.points.count > 1 else { continue }
                var area = Path()
                let first = entry.points[0]
                let last = entry.points[entry.points.count - 1]
                area.move(to: CGPoint(x: fromX(first.x), y: baseline))
                for point in entry.points {
                    area.addLine(to: CGPoint(x: fromX(point.x), y: toY(point.y)))
                }
                area.addLine(to: CGPoint(x: fromX(last.x), y: baseline))
                area.closeSubpath()
                context.fill(area, with: .color(color.opacity(0.18)))
            case .line:
                guard entry.points.count > 1 else { continue }
                var path = Path()
                for (position, point) in entry.points.enumerated() {
                    let p = CGPoint(x: fromX(point.x), y: toY(point.y))
                    if position == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private var legend: some View {
        GenuiRowLayout(spacing: 12, justify: .start, wrap: true) {
            ForEach(Array(plot.series.enumerated()), id: \.offset) { index, series in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(seriesColor(index, explicit: series.color))
                        .frame(width: 10, height: 10)
                    Text(genuiInline(series.label ?? series.expr))
                        .font(theme.fonts.font(.caption))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// The declared parameter values the curves were drawn at: a readout, not sliders (no round trip here).
    private var parameters: some View {
        GenuiRowLayout(spacing: 10, justify: .start, wrap: true) {
            ForEach(Array(plot.series.enumerated()), id: \.offset) { _, series in
                ForEach(Array(series.params.enumerated()), id: \.offset) { _, param in
                    Text("\(series.label ?? series.expr) · \(param.name) = \(GenuiChartMath.formatNumber(param.value))")
                        .font(theme.fonts.font(.caption2).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.wash, in: Capsule())
                }
            }
        }
    }

    private func accessibilitySummary(prepared: [Sampled]) -> String {
        let drawable = prepared.filter { !$0.points.isEmpty }
        if drawable.isEmpty { return "No drawable curves" }
        let names = drawable.map { $0.series.label ?? $0.series.expr }
        return "Plots \(names.joined(separator: ", "))"
    }
}
