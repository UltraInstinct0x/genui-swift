import SwiftUI
import XCTest
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
@testable import GenuiKit

/// Every fixture drawn once through SwiftUI's own rasteriser: the views lay out and paint without a trap.
final class GenuiRenderTests: GenuiTestCase {
    @MainActor
    private func draw(_ view: some View, named name: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        // The plain view at a phone's width: no background or scheme of its own, so ScrollViews (a table's, a code
        // block's) lay out as they do in the app and ImageRenderer keeps them.
        let renderer = ImageRenderer(content: view.frame(width: 390).padding(16))
        renderer.scale = 2
        #if canImport(UIKit)
        let drawn = renderer.uiImage
        #else
        let drawn = renderer.nsImage
        #endif
        guard let image = drawn else {
            XCTFail("Nothing was drawn", file: file, line: line)
            return
        }
        XCTAssertGreaterThan(image.size.width, 0, file: file, line: line)
        XCTAssertGreaterThan(image.size.height, 0, file: file, line: line)
        #if canImport(UIKit)
        // Kept with the test result, so what the app drew can be looked at beside a failing run.
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        #else
        // On macOS the rasterised block can be left on disk for a look: GENUI_SNAPSHOT_DIR=/tmp/genui swift test
        if let directory = ProcessInfo.processInfo.environment["GENUI_SNAPSHOT_DIR"], let name {
            let folder = URL(fileURLWithPath: directory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("\(name).png"))
            }
        }
        #endif
    }

    @MainActor
    func testEveryFixtureDraws() throws {
        for name in ["text", "row", "col", "grid", "card", "stat", "list", "table", "callout", "badge", "keyvalue", "divider", "spacer", "arrow", "hero", "progress", "avatar", "timeline", "steps", "breadcrumb", "icon", "code", "json", "diff", "file-tree", "blocks", "chart", "plot", "entity-card", "x-post", "linkedin-post", "gallery", "button", "choices", "input", "textarea", "editor", "select", "segmented-control", "date-picker", "slider", "checkbox", "radio", "submit", "tabs", "accordion", "popover", "copy", "link", "interactions-mixed"] {
            let spec = try decode(fixture: name)
            draw(GenuiBlockView(spec: spec), named: name)
        }
    }

    @MainActor
    func testUnsupportedAndUnreadableBlocksDraw() throws {
        let unknown = try decode(#"{"items":[{"type":"echart","preset":"bar","data":[]},{"type":"quiz","question":"2 + 2?","options":["3","4"]},{"type":"text","content":"Still here"}]}"#)
        draw(GenuiBlockView(spec: unknown))

        let groups = try decode("""
        {"items":[{"type":"table","columns":["Group","Value"],"types":["group","num"],"rows":[["North",""],["a",1],["b",2]],"total":true,
          "details":[null,null,[{"type":"callout","tone":"danger","content":"why"}]]}]}
        """)
        draw(GenuiBlockView(spec: groups))

        // A fence still being written shows its code; one that cannot be read shows its code and why.
        draw(GenuiView(raw: #"{"items":[{"type":"text","content":"Partial"#, settled: false))
        draw(GenuiView(raw: #"{ not json }"#))
    }

    @MainActor
    func testInteractionStatesDraw() throws {
        // A block with a handler (controls enabled) and one graded locally (locked, score list visible).
        let mixed = try decode(fixture: "interactions-mixed")
        draw(GenuiBlockView(spec: mixed, onAction: { _ in .sent }), named: "interactions-handled")

        let graded = try decode(#"""
        {"items":[
          {"type":"radio","group":"quiz","label":"2 + 2?","options":["3","4"],"answer":1,"explanation":"Two and two make four."},
          {"type":"submit","label":"Check","action":"grade"}
        ]}
        """#)
        let store = GenuiInteractionStore()
        let controller = store.controller(forKey: "graded", spec: graded)
        controller.setAnswer(group: "quiz", choice: "3")
        controller.setLocked(true)
        draw(GenuiBlockView(spec: graded, blockKey: "graded").genuiInteractionStore(store), named: "interactions-graded")

        // A spec with computed templates resolved from its default field values.
        let computed = try decode(#"{"title":"Invoice {{total}}","items":[{"type":"input","id":"price","inputType":"number","value":"10"},{"type":"text","content":"Total: {{total}}"},{"type":"table","columns":["Item","Value"],"rows":[["A",{"$computed":"total"}]]}],"computed":[{"id":"total","expr":"price * 2","format":{"style":"currency","currency":"USD","locale":"en-US"}}]}"#)
        draw(GenuiBlockView(spec: computed, blockKey: "computed"), named: "interactions-computed")
    }

    @MainActor
    func testSparklinePointsStayFiniteForFlatSeries() {
        let box = CGSize(width: 96, height: 24)
        for values in [[5.0, 5.0, 5.0], [0.0, -1.0, 2.5]] {
            let points = GenuiSparkline.points(values: values, size: box)
            XCTAssertEqual(points.count, values.count)
            for point in points {
                XCTAssertTrue(point.x.isFinite && point.y.isFinite, "\(point)")
                XCTAssertGreaterThanOrEqual(point.y, 0)
                XCTAssertLessThanOrEqual(point.y, box.height)
            }
        }
        let flat = GenuiSparkline.points(values: [5.0, 5.0, 5.0], size: box)
        XCTAssertEqual(flat[0].y, flat[1].y, accuracy: 0.0001)
        XCTAssertEqual(flat[1].y, flat[2].y, accuracy: 0.0001)
    }

    @MainActor
    func testGatedNodeDraws() throws {
        let spec = try decode("""
        {"items":[
          {"type":"text","content":"waits","enableWhen":{"field":"count","op":"gt","value":3},"disabledReason":"Count first"},
          {"type":"text","content":"hidden later","when":{"field":"entity","op":"eq","value":"公司"}}
        ]}
        """)
        draw(GenuiBlockView(spec: spec))
    }
}
