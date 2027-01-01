import SwiftUI
import XCTest
@testable import GenuiKit

/// The second set: display and layout components that need no web view and no action round-trip.
final class GenuiWave2DecodeTests: GenuiTestCase {
    func testDivider() throws {
        let spec = try decode(fixture: "divider")
        XCTAssertEqual(spec.items.count, 2)
        guard case .divider(let labeled) = spec.items[0].body, case .divider(let plain) = spec.items[1].body else {
            return XCTFail("Two dividers were expected")
        }
        XCTAssertEqual(labeled.label, "Details")
        XCTAssertNil(plain.label)
    }

    func testSpacer() throws {
        let spec = try decode(fixture: "spacer")
        guard case .row(let row) = spec.items[0].body else { return XCTFail("A row was expected") }
        XCTAssertEqual(row.items.count, 3)
        guard case .spacer = row.items[1].body else { return XCTFail("A spacer was expected in the middle") }
        XCTAssertTrue(row.items[1].grows)
    }

    func testArrow() throws {
        let spec = try decode(fixture: "arrow")
        guard case .row(let row) = spec.items[0].body, row.items.count == 3 else { return XCTFail("A row of three was expected") }
        XCTAssertEqual(row.justify, .center)
        guard case .arrow(let arrow) = row.items[1].body else { return XCTFail("An arrow was expected") }
        XCTAssertEqual(arrow.dir, .right)
        XCTAssertEqual(arrow.length, 40)
        XCTAssertEqual(arrow.label, "parse")
    }

    func testHero() throws {
        let spec = try decode(fixture: "hero")
        guard case .hero(let hero) = spec.items[0].body else { return XCTFail("A hero was expected") }
        XCTAssertEqual(hero.title, "A quiet month")
        XCTAssertEqual(hero.subtitle, "No incident since the switch to the new cluster")
        XCTAssertEqual(hero.value, "99.96%")
        XCTAssertEqual(hero.label, "Uptime, 30 days")
        XCTAssertEqual(hero.delta, "+0.02%")
        XCTAssertEqual(hero.spark?.count, 6)
        XCTAssertEqual(hero.tone, .accent)
        XCTAssertFalse(hero.falling)
    }

    func testProgress() throws {
        let spec = try decode(fixture: "progress")
        XCTAssertEqual(spec.items.count, 2)
        guard case .progress(let bar) = spec.items[0].body, case .progress(let ring) = spec.items[1].body else {
            return XCTFail("Two progress bars were expected")
        }
        XCTAssertEqual(bar.value, 72)
        XCTAssertEqual(bar.label, "Disk")
        XCTAssertEqual(bar.valueLabel, "72%")
        XCTAssertEqual(bar.target, 80)
        XCTAssertEqual(bar.variant, .bar)
        XCTAssertEqual(ring.variant, .ring)
        XCTAssertEqual(ring.value, 91)
        XCTAssertNil(ring.target)
    }

    func testAvatar() throws {
        let spec = try decode(fixture: "avatar")
        XCTAssertEqual(spec.items.count, 2)
        guard case .avatar(let ada) = spec.items[0].body, case .avatar(let grace) = spec.items[1].body else {
            return XCTFail("Two avatars were expected")
        }
        XCTAssertEqual(ada.name, "Ada Lovelace")
        XCTAssertEqual(ada.color, "#3d9e8f")
        XCTAssertEqual(grace.name, "Grace Hopper")
        XCTAssertNil(grace.color)
    }

    func testTimeline() throws {
        let spec = try decode(fixture: "timeline")
        guard case .timeline(let timeline) = spec.items[0].body else { return XCTFail("A timeline was expected") }
        XCTAssertEqual(timeline.items.count, 2)
        XCTAssertEqual(timeline.items[0].time, "09:12")
        XCTAssertEqual(timeline.items[0].title, "Alert")
        XCTAssertEqual(timeline.items[0].desc, "P95 over 400 ms")
        XCTAssertEqual(timeline.items[1].title, "Rolled back")
        XCTAssertNil(timeline.items[1].desc)
    }

    func testSteps() throws {
        let spec = try decode(fixture: "steps")
        guard case .steps(let steps) = spec.items[0].body else { return XCTFail("Steps were expected") }
        XCTAssertEqual(steps.current, 1)
        XCTAssertEqual(steps.steps.map(\.title), ["Build", "Test", "Ship"])
        XCTAssertEqual(steps.steps[1].desc, "Running")
        XCTAssertNil(steps.steps[0].desc)
    }

    func testBreadcrumb() throws {
        let spec = try decode(fixture: "breadcrumb")
        guard case .breadcrumb(let breadcrumb) = spec.items[0].body else { return XCTFail("A breadcrumb was expected") }
        XCTAssertEqual(breadcrumb.items, ["Docs", "Guides", "Install"])
    }

    func testIcon() throws {
        let spec = try decode(fixture: "icon")
        guard case .row(let row) = spec.items[0].body, row.items.count == 2 else { return XCTFail("A row of two icons was expected") }
        guard case .icon(let bulb) = row.items[0].body, case .icon(let check) = row.items[1].body else { return XCTFail("Two icons were expected") }
        XCTAssertEqual(bulb.name, "Lightbulb")
        XCTAssertEqual(bulb.tone, .warning)
        XCTAssertTrue(bulb.tile)
        XCTAssertEqual(bulb.label, "Idea")
        XCTAssertEqual(check.name, "CheckCircle")
        XCTAssertEqual(check.tone, .success)
        XCTAssertEqual(check.size, 24)
        XCTAssertFalse(check.tile)
    }

    func testCode() throws {
        let spec = try decode(fixture: "code")
        guard case .code(let code) = spec.items[0].body else { return XCTFail("A code block was expected") }
        XCTAssertEqual(code.code, "export const answer: number = 42;")
        XCTAssertEqual(code.lang, "ts")
    }

    func testJSON() throws {
        let spec = try decode(fixture: "json")
        guard case .json(let json) = spec.items[0].body else { return XCTFail("A JSON value was expected") }
        guard case .object(let object) = json.value else { return XCTFail("An object was expected") }
        XCTAssertEqual(object["ok"], .bool(true))
        XCTAssertEqual(object["retries"], .number(3))
        XCTAssertEqual(object["tags"], .array([.string("a"), .string("b")]))
    }

    func testDiff() throws {
        let spec = try decode(fixture: "diff")
        guard case .diff(let diff) = spec.items[0].body else { return XCTFail("A diff was expected") }
        XCTAssertEqual(diff.diffs.count, 1)
        XCTAssertEqual(diff.diffs[0].path, "src/retry.ts")
        XCTAssertEqual(diff.diffs[0].oldText, "export const tries = 1;\nexport const wait = 100;")
        XCTAssertEqual(diff.diffs[0].newText, "export const tries = 3;\nexport const wait = 100;")
    }

    func testFileTree() throws {
        let spec = try decode(fixture: "file-tree")
        guard case .fileTree(let tree) = spec.items[0].body else { return XCTFail("A file tree was expected") }
        XCTAssertEqual(tree.items.count, 2)
        XCTAssertEqual(tree.items[0].name, "src")
        XCTAssertEqual(tree.items[0].type, .dir)
        XCTAssertTrue(tree.items[0].isDirectory)
        XCTAssertEqual(tree.items[0].children.first?.name, "index.ts")
        XCTAssertEqual(tree.items[0].children.first?.type, .file)
        XCTAssertEqual(tree.items[1].name, "README.md")
        XCTAssertFalse(tree.items[1].isDirectory)
    }
}

/// The plugin's aliases, drops and limits for the second set.
final class GenuiWave2RepairTests: GenuiTestCase {
    func testFieldAliases() throws {
        let spec = try decode("""
        {"items":[
          {"type":"divider","title":"Chapter"},
          {"type":"divider","text":"Part two"},
          {"type":"arrow","direction":"right"},
          {"type":"icon","icon":"Bolt"},
          {"type":"code","content":"let a = 1"},
          {"type":"code","text":"let b = 2"},
          {"type":"steps","items":[{"title":"One"},{"title":"Two","desc":"next"}]},
          {"type":"diff","items":[{"path":"a.txt","newText":"new"}]},
          {"type":"diff","files":[{"path":"b.txt","oldText":null,"newText":"b"}]},
          {"type":"file-tree","nodes":[{"label":"README.md","type":"file"}]},
          {"type":"file-step","items":[]}
        ]}
        """)
        guard case .divider(let first) = spec.items[0].body, case .divider(let second) = spec.items[1].body else { return XCTFail("dividers") }
        XCTAssertEqual(first.label, "Chapter")
        XCTAssertEqual(second.label, "Part two")
        guard case .arrow(let arrow) = spec.items[2].body else { return XCTFail("arrow") }
        XCTAssertEqual(arrow.dir, .right)
        guard case .icon(let icon) = spec.items[3].body else { return XCTFail("icon") }
        XCTAssertEqual(icon.name, "Bolt")
        guard case .code(let content) = spec.items[4].body, case .code(let text) = spec.items[5].body else { return XCTFail("code") }
        XCTAssertEqual(content.code, "let a = 1")
        XCTAssertEqual(text.code, "let b = 2")
        guard case .steps(let steps) = spec.items[6].body else { return XCTFail("steps") }
        XCTAssertEqual(steps.steps.map(\.title), ["One", "Two"])
        XCTAssertEqual(steps.steps[1].desc, "next")
        XCTAssertNil(steps.current)
        guard case .diff(let items) = spec.items[7].body, case .diff(let files) = spec.items[8].body else { return XCTFail("diff") }
        XCTAssertEqual(items.diffs[0].path, "a.txt")
        XCTAssertNil(items.diffs[0].oldText)
        XCTAssertEqual(files.diffs[0].path, "b.txt")
        XCTAssertNil(files.diffs[0].oldText)
        guard case .fileTree(let tree) = spec.items[9].body else { return XCTFail("file-tree") }
        XCTAssertEqual(tree.items[0].name, "README.md")
        guard case .unsupported(let type) = spec.items[10].body else { return XCTFail("unknown type") }
        XCTAssertEqual(type, "file-step")
    }

    func testLimits() throws {
        let longCode = String(repeating: "a", count: 13_000)
        let longLabel = String(repeating: "d", count: 100)
        let longNew = String(repeating: "n", count: 21_000)
        let stepItems = Array(repeating: #"{"title":"step"}"#, count: 30).joined(separator: ",")
        let timelineItems = Array(repeating: #"{"title":"event"}"#, count: 30).joined(separator: ",")
        let crumbs = Array(repeating: "\"crumb\"", count: 20).joined(separator: ",")
        let diffs = Array(repeating: #"{"path":"f","newText":"x"}"#, count: 30).joined(separator: ",")
        let spec = try decode("""
        {"items":[
          {"type":"steps","steps":[\(stepItems)],"current":99},
          {"type":"timeline","items":[\(timelineItems)]},
          {"type":"breadcrumb","items":[\(crumbs)]},
          {"type":"diff","diffs":[\(diffs)]},
          {"type":"diff","diffs":[{"path":"big","newText":"\(longNew)"}]},
          {"type":"code","code":"\(longCode)"},
          {"type":"divider","label":"\(longLabel)"},
          {"type":"icon","name":"Bolt","size":200},
          {"type":"icon","name":"Bolt","size":2},
          {"type":"progress","value":150},
          {"type":"progress","value":-5},
          {"type":"progress","value":"half"},
          {"type":"hero","value":"99"},
          {"type":"avatar"},
          {"type":"icon"}
        ]}
        """)
        guard case .steps(let steps) = spec.items[0].body else { return XCTFail("steps") }
        XCTAssertEqual(steps.steps.count, 24)
        XCTAssertEqual(steps.current, 24)
        guard case .timeline(let timeline) = spec.items[1].body else { return XCTFail("timeline") }
        XCTAssertEqual(timeline.items.count, 24)
        guard case .breadcrumb(let breadcrumb) = spec.items[2].body else { return XCTFail("breadcrumb") }
        XCTAssertEqual(breadcrumb.items.count, 12)
        guard case .diff(let many) = spec.items[3].body else { return XCTFail("diff") }
        XCTAssertEqual(many.diffs.count, 24)
        guard case .diff(let big) = spec.items[4].body else { return XCTFail("diff") }
        XCTAssertEqual(big.diffs[0].newText.count, 20_000)
        guard case .code(let code) = spec.items[5].body else { return XCTFail("code") }
        XCTAssertEqual(code.code.count, 12_000)
        guard case .divider(let divider) = spec.items[6].body else { return XCTFail("divider") }
        XCTAssertEqual(divider.label?.count, 64)
        guard case .icon(let bigIcon) = spec.items[7].body, case .icon(let smallIcon) = spec.items[8].body else { return XCTFail("icons") }
        XCTAssertEqual(bigIcon.size, 96)
        XCTAssertEqual(smallIcon.size, 8)
        guard case .progress(let high) = spec.items[9].body, case .progress(let low) = spec.items[10].body else { return XCTFail("progress") }
        XCTAssertEqual(high.value, 100)
        XCTAssertEqual(low.value, 0)
        // The rest are dropped: a progress needs a number, a hero a title, an avatar a name, an icon a name.
        XCTAssertEqual(spec.items.count, 11)
    }

    func testStepsCurrentClamps() throws {
        let spec = try decode("""
        {"items":[
          {"type":"steps","steps":[{"title":"A"},{"title":"B"}],"current":-3},
          {"type":"steps","steps":[{"title":"A"}],"current":"one"}
        ]}
        """)
        guard case .steps(let clamped) = spec.items[0].body, case .steps(let ignored) = spec.items[1].body else { return XCTFail("steps") }
        XCTAssertEqual(clamped.current, 0)
        XCTAssertNil(ignored.current)
    }

    func testJSONRules() throws {
        func nested(_ levels: Int) -> String {
            var inner = "1"
            for _ in 0..<levels { inner = "[\(inner)]" }
            return inner
        }
        let spec = try decode("""
        {"items":[
          {"type":"json","value":\(nested(32))},
          {"type":"json","value":\(nested(33))},
          {"type":"json"},
          {"type":"json","value":null},
          {"type":"json","value":"plain"}
        ]}
        """)
        XCTAssertEqual(spec.items.count, 3)
        guard case .json(let deep) = spec.items[0].body else { return XCTFail("json") }
        XCTAssertNotNil(deep.value)
        guard case .json(let null) = spec.items[1].body else { return XCTFail("json") }
        XCTAssertEqual(null.value, .null)
        guard case .json(let plain) = spec.items[2].body else { return XCTFail("json") }
        XCTAssertEqual(plain.value, .string("plain"))
    }

    func testFileTreeDepthAndBudget() throws {
        var leaf = #"{"name":"leaf","type":"file"}"#
        for index in 0..<8 { leaf = "{\"name\":\"d\(index)\",\"type\":\"dir\",\"children\":[\(leaf)]}" }
        let many = Array(repeating: #"{"name":"f","type":"file"}"#, count: 60).joined(separator: ",")
        let spec = try decode("{\"items\":[{\"type\":\"file-tree\",\"items\":[\(leaf)]},{\"type\":\"file-tree\",\"items\":[\(many)]}]}")
        guard case .fileTree(let deep) = spec.items[0].body else { return XCTFail("file-tree") }
        var depth = 0
        var item = deep.items[0]
        while let child = item.children.first {
            depth += 1
            item = child
        }
        // Six levels of children below the root, and the seventh is gone.
        XCTAssertEqual(depth, 6)
        guard case .fileTree(let wide) = spec.items[1].body else { return XCTFail("file-tree") }
        XCTAssertEqual(wide.items.count, 50)
    }

    func testEmptyListsAreDropped() throws {
        let spec = try decode("""
        {"items":[
          {"type":"timeline","items":[]},
          {"type":"steps","steps":[]},
          {"type":"breadcrumb","items":[]},
          {"type":"diff","diffs":[]},
          {"type":"file-tree","items":[]},
          {"type":"text","content":"Survivor"}
        ]}
        """)
        XCTAssertEqual(spec.items.count, 1)
        guard case .text(let text) = spec.items[0].body else { return XCTFail("text") }
        XCTAssertEqual(text.content, "Survivor")
    }
}

/// Reading values out and the tools the display views run on.
final class GenuiWave2ToolTests: XCTestCase {
    func testIconCatalog() {
        let names = """
        Check CheckCircle Info InfoCircle Warning Error X Plus Minus Circle ArrowDown ArrowUp ArrowRight ArrowLeft Function
        Operator Atom Nodes Connect Share Branch Grid Stack Cube Storage Chart Trending Pulse Speed Timer Clock Code Terminal
        File FileCode Folder Link Paperclip Lightbulb Book BookOpen Flask Lab Brain Robot Sparkles ShieldCheck Lock Globe
        Search Settings Bolt Compass
        """.split(whereSeparator: \.isWhitespace).map(String.init)
        XCTAssertEqual(names.count, 53)
        for name in names {
            XCTAssertNotNil(GenuiIcons.symbolName(for: name), name)
        }
        XCTAssertNil(GenuiIcons.symbolName(for: "NotAnIcon"))
        XCTAssertEqual(GenuiIcons.size(nil), 20)
        XCTAssertEqual(GenuiIcons.size(8), 16)
        XCTAssertEqual(GenuiIcons.size(18), 20)
        XCTAssertEqual(GenuiIcons.size(17), 16)
        XCTAssertEqual(GenuiIcons.size(19), 20)
        XCTAssertEqual(GenuiIcons.size(23), 24)
        XCTAssertEqual(GenuiIcons.size(30), 32)
        XCTAssertEqual(GenuiIcons.size(96), 32)
    }

    func testDiffLines() {
        let lines = GenuiLineDiff.lines(before: "export const tries = 1;\nexport const wait = 100;", after: "export const tries = 3;\nexport const wait = 100;")
        XCTAssertEqual(lines.map(\.kind), [.del, .add, .same])
        XCTAssertEqual(lines[0].text, "export const tries = 1;")
        XCTAssertEqual(lines[0].before, 1)
        XCTAssertNil(lines[0].after)
        XCTAssertEqual(lines[1].text, "export const tries = 3;")
        XCTAssertEqual(lines[1].after, 1)
        XCTAssertEqual(lines[2].before, 2)
        XCTAssertEqual(lines[2].after, 2)

        // A new file (nil old text): every line is added.
        let added = GenuiLineDiff.lines(before: "", after: "one\ntwo")
        XCTAssertEqual(added.map(\.kind), [.add, .add])
        XCTAssertEqual(added.map(\.after), [1, 2])
        // A removed file (empty new text): every line is removed.
        let removed = GenuiLineDiff.lines(before: "one\ntwo", after: "")
        XCTAssertEqual(removed.map(\.kind), [.del, .del])
        // An empty pair has no lines.
        XCTAssertTrue(GenuiLineDiff.lines(before: "", after: "").isEmpty)
    }

    func testDiffHunksFoldLongUnchangedStretches() {
        let old = (1...80).map { "line \($0)" }.joined(separator: "\n")
        let new = old.replacingOccurrences(of: "line 40", with: "line forty")
        let rows = GenuiLineDiff.hunks(GenuiLineDiff.lines(before: old, after: new))
        XCTAssertTrue(rows.contains(.gap))
        // Three lines of context around the change, then the gap.
        let shown = rows.compactMap { row -> GenuiDiffLine? in
            if case .line(let line) = row { return line }
            return nil
        }
        XCTAssertEqual(shown.count, 8) // 37..39 kept, 40 removed and added, 41..43 kept
        XCTAssertEqual(shown.first?.before, 37)
        XCTAssertEqual(shown.last?.after, 43)
    }

    func testJSONText() {
        let value = GenuiValue.object([
            "ok": .bool(true),
            "retries": .number(3),
            "tags": .array([.string("a"), .string("b")]),
            "note": .string("say \"hi\"\n"),
        ])
        XCTAssertEqual(value.jsonText, #"{"note":"say \"hi\"\n","ok":true,"retries":3,"tags":["a","b"]}"#)
        let pretty = value.jsonString(pretty: true)
        XCTAssertTrue(pretty.hasPrefix("{\n  \"note\": \"say \\\"hi\\\"\\n\","))
        XCTAssertTrue(pretty.contains("\n  \"tags\": [\n    \"a\",\n    \"b\"\n  ]\n}"))
        XCTAssertEqual(GenuiValue.string("plain").plainText, "plain")
        XCTAssertEqual(GenuiValue.number(2.5).jsonText, "2.5")
        XCTAssertEqual(GenuiValue.null.jsonText, "null")
    }

    func testColorParsing() {
        XCTAssertNotNil(genuiColor("#3d9e8f"))
        XCTAssertNotNil(genuiColor("#abc"))
        XCTAssertNotNil(genuiColor("#11223344"))
        XCTAssertNotNil(genuiColor("rgb(10, 20, 30)"))
        XCTAssertNotNil(genuiColor("rgba(10,20,30,0.5)"))
        XCTAssertNil(genuiColor("red"))
        XCTAssertNil(genuiColor("url(https://example.com)"))
        XCTAssertNil(genuiColor(nil))
    }
}
