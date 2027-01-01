import CoreGraphics

/// The glyph set a block's `icon` names, mapped onto the system's own symbols: the same 53 names the genui plugin
/// documents, and a neutral dot for a name nobody knows (never a blank).
enum GenuiIcons {
    /// The platform symbol for a component's icon name.
    static func symbolName(for name: String) -> String? {
        symbols[name]
    }

    /// The optical size nearest the one a block asked for (16, 20, 24 or 32; 20 when it asked for none).
    static func size(_ size: Int?) -> CGFloat {
        guard let size else { return 20 }
        let steps: [CGFloat] = [16, 20, 24, 32]
        return steps.reduce(20) { best, step in
            abs(step - CGFloat(size)) < abs(best - CGFloat(size)) ? step : best
        }
    }

    private static let symbols: [String: String] = [
        "Check": "checkmark",
        "CheckCircle": "checkmark.circle.fill",
        "Info": "info.circle",
        "InfoCircle": "info.circle.fill",
        "Warning": "exclamationmark.triangle.fill",
        "Error": "exclamationmark.octagon.fill",
        "X": "xmark",
        "Plus": "plus",
        "Minus": "minus",
        "Circle": "circle",
        "ArrowDown": "arrow.down",
        "ArrowUp": "arrow.up",
        "ArrowRight": "arrow.right",
        "ArrowLeft": "arrow.left",
        "Function": "function",
        "Operator": "plus.forwardslash.minus",
        "Atom": "atom",
        "Nodes": "point.3.connected.trianglepath.dotted",
        "Connect": "point.topleft.down.to.point.bottomright.curvepath",
        "Share": "square.and.arrow.up",
        "Branch": "arrow.triangle.branch",
        "Grid": "square.grid.2x2",
        "Stack": "square.stack",
        "Cube": "cube",
        "Storage": "externaldrive",
        "Chart": "chart.bar",
        "Trending": "chart.line.uptrend.xyaxis",
        "Pulse": "waveform.path.ecg",
        "Speed": "speedometer",
        "Timer": "timer",
        "Clock": "clock",
        "Code": "chevron.left.forwardslash.chevron.right",
        "Terminal": "terminal",
        "File": "doc",
        "FileCode": "doc.text",
        "Folder": "folder",
        "Link": "link",
        "Paperclip": "paperclip",
        "Lightbulb": "lightbulb",
        "Book": "book",
        "BookOpen": "book.pages",
        "Flask": "flask",
        "Lab": "testtube.2",
        "Brain": "brain",
        "Robot": "cpu",
        "Sparkles": "sparkles",
        "ShieldCheck": "checkmark.shield",
        "Lock": "lock",
        "Globe": "globe",
        "Search": "magnifyingglass",
        "Settings": "gearshape",
        "Bolt": "bolt",
        "Compass": "safari",
    ]
}
