import Foundation

/// One line of a file's change: kept, added or removed, with the line number it carried on either side.
struct GenuiDiffLine: Equatable {
    enum Kind: Equatable { case same, add, del }

    var kind: Kind
    var text: String
    var before: Int?
    var after: Int?
}

/// A diff row as the view draws it: a line, or the gap left by unchanged lines far from any change.
enum GenuiDiffRow: Equatable {
    case line(GenuiDiffLine)
    case gap
}

/// The line diff the genui plugin's `DiffBlock` draws (`primitives.tsx`): a longest common subsequence over what
/// differs between the equal ends of the two texts, then hunks of changed lines with three lines of context.
enum GenuiLineDiff {
    /// Above this many cell comparisons the changed middle shows as one removed and one added block.
    static let maxCells = 400_000
    static let context = 3

    static func lines(before: String, after: String) -> [GenuiDiffLine] {
        let a = split(before)
        let b = split(after)
        var start = 0
        while start < a.count, start < b.count, a[start] == b[start] { start += 1 }
        var end = 0
        while end < a.count - start, end < b.count - start, a[a.count - 1 - end] == b[b.count - 1 - end] { end += 1 }
        let x = Array(a[start..<(a.count - end)])
        let y = Array(b[start..<(b.count - end)])
        var middle: [GenuiDiffLine] = []
        let table = x.count * y.count > maxCells ? nil : commonLengths(x, y)
        var i = 0
        var j = 0
        while i < x.count || j < y.count {
            if table != nil, i < x.count, j < y.count, x[i] == y[j] {
                middle.append(GenuiDiffLine(kind: .same, text: x[i], before: start + i + 1, after: start + j + 1))
                i += 1
                j += 1
            } else if i < x.count, j >= y.count || table == nil || tableAt(table!, i + 1, j, y.count + 1) >= tableAt(table!, i, j + 1, y.count + 1) {
                middle.append(GenuiDiffLine(kind: .del, text: x[i], before: start + i + 1))
                i += 1
            } else {
                middle.append(GenuiDiffLine(kind: .add, text: y[j], after: start + j + 1))
                j += 1
            }
        }
        var out: [GenuiDiffLine] = []
        for index in 0..<start {
            out.append(GenuiDiffLine(kind: .same, text: a[index], before: index + 1, after: index + 1))
        }
        out.append(contentsOf: middle)
        for index in 0..<end {
            let position = a.count - end + index
            out.append(GenuiDiffLine(kind: .same, text: a[position], before: position + 1, after: position + 1 + b.count - a.count))
        }
        return out
    }

    /// The lines without the unchanged stretches further than `context` lines from a change.
    static func hunks(_ lines: [GenuiDiffLine]) -> [GenuiDiffRow] {
        var near = [Bool](repeating: false, count: lines.count)
        for (index, line) in lines.enumerated() where line.kind != .same {
            for mark in max(0, index - context)..<min(lines.count, index + context + 1) { near[mark] = true }
        }
        var rows: [GenuiDiffRow] = []
        for (index, line) in lines.enumerated() {
            if near[index] {
                rows.append(.line(line))
            } else if case .gap = rows.last {
                continue
            } else {
                rows.append(.gap)
            }
        }
        return rows
    }

    private static func split(_ text: String) -> [String] {
        if text.isEmpty { return [] }
        var body = text
        if body.hasSuffix("\n") { body.removeLast() }
        return body.components(separatedBy: "\n")
    }

    /// The LCS length table, flattened row by row: `(x.count + 1) * (y.count + 1)` entries.
    private static func commonLengths(_ x: [String], _ y: [String]) -> [UInt32] {
        let columns = y.count + 1
        var table = [UInt32](repeating: 0, count: (x.count + 1) * columns)
        if x.isEmpty || y.isEmpty { return table }
        for i in stride(from: x.count - 1, through: 0, by: -1) {
            for j in stride(from: y.count - 1, through: 0, by: -1) {
                let below = Int(table[(i + 1) * columns + j])
                let right = Int(table[i * columns + j + 1])
                table[i * columns + j] = x[i] == y[j]
                    ? table[(i + 1) * columns + j + 1] + 1
                    : UInt32(max(below, right))
            }
        }
        return table
    }

    private static func tableAt(_ table: [UInt32], _ i: Int, _ j: Int, _ columns: Int) -> UInt32 {
        table[i * columns + j]
    }
}
