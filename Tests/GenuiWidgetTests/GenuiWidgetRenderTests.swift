import SwiftUI
import XCTest
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
@testable import GenuiWidget

/// Every widget shape drawn once through SwiftUI's own rasteriser: the views lay out and paint without a trap.
final class GenuiWidgetRenderTests: XCTestCase {
    @MainActor
    private func draw(
        _ view: some View,
        named name: String? = nil,
        width: CGFloat = 320,
        height: CGFloat = 160,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let renderer = ImageRenderer(content: view.frame(width: width, height: height))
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
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        #else
        // On macOS the rasterised widget can be left on disk for a look:
        // GENUI_WIDGET_SNAPSHOT_DIR=/tmp/genui-widget swift test
        if let directory = ProcessInfo.processInfo.environment["GENUI_WIDGET_SNAPSHOT_DIR"], let name {
            let folder = URL(fileURLWithPath: directory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
               let png = bitmap.representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("\(name).png"))
            }
        }
        #endif
    }

    private func spec(_ json: String) -> GenuiWidgetSpec {
        GenuiWidgetSpec.parse(json)
    }

    @MainActor
    func testV1SubsetDraws() {
        let parsed = spec("""
        {"title": "Budget", "gap": 4, "items": [
          {"type": "text", "content": "Budget", "size": "h1"},
          {"type": "row", "justify": "between", "items": [
            {"type": "stat", "label": "Spent", "value": "$420", "delta": "-8%", "spark": [4, 6, 5, 8, 7]},
            {"type": "badge", "label": "On track", "tone": "success"}
          ]},
          {"type": "grid", "cols": 2, "items": [
            {"type": "card", "title": "Card", "eyebrow": "Now", "tone": "info", "items": [
              {"type": "keyvalue", "pairs": [["Left", "$180"], ["Days", "12"]]},
              {"type": "list", "items": ["Milk", {"title": "Bread", "desc": "Wholegrain"}]},
              {"type": "callout", "title": "Note", "content": "Careful", "tone": "warning"},
              {"type": "divider", "label": "More"},
              {"type": "spacer"}
            ]},
            {"type": "col", "items": [{"type": "text", "content": "Side", "size": "muted", "tone": "muted"}]}
          ]}
        ]}
        """)
        draw(GenuiWidgetView(spec: parsed, family: .medium), named: "v1-medium")
        draw(GenuiWidgetView(spec: parsed, family: .small), named: "v1-small", width: 155, height: 155)
    }

    @MainActor
    func testBackgroundsDraw() {
        let solid = spec(##"{"background": "#101820", "items": [{"type": "text", "content": "Solid"}]}"##)
        let gradient = spec("""
        {"background": {"type": "gradient", "angle": 135, "stops": [
          {"color": "#1b2a41", "location": 0},
          {"color": "accent", "location": 1}
        ]}, "items": [{"type": "text", "content": "Gradient", "tone": "neutral"}]}
        """)
        let image = spec("""
        {"background": {"type": "image", "src": "bg.png", "overlay": "#00000080", "opacity": 0.5},
         "items": [{"type": "text", "content": "Image"}]}
        """)
        draw(GenuiWidgetView(spec: solid), named: "background-solid")
        draw(GenuiWidgetView(spec: gradient), named: "background-gradient")
        draw(GenuiWidgetView(spec: image), named: "background-image-missing")
        draw(GenuiWidgetView(spec: image, images: { _ in Image(systemName: "photo.on.rectangle") }), named: "background-image")
        draw(GenuiWidgetBackgroundView(background: solid.background), named: "background-view-solid", width: 155, height: 155)
        draw(GenuiWidgetBackgroundView(background: gradient.background), named: "background-view-gradient", width: 155, height: 155)
        draw(GenuiWidgetBackgroundView(background: image.background), named: "background-view-image", width: 155, height: 155)
        draw(GenuiWidgetBackgroundView(background: nil), named: "background-view-none", width: 155, height: 155)
    }

    @MainActor
    func testContainerBackgroundLeavesViewTransparent() {
        let parsed = spec("""
        {"containerBackground": true, "background": "surface",
         "items": [{"type": "text", "content": "Host paints the background"}]}
        """)
        XCTAssertTrue(parsed.containerBackground)
        // The host applies the background with containerBackground(for: .widget) in WidgetKit; here we draw both parts.
        draw(
            GenuiWidgetView(spec: parsed)
                .background { GenuiWidgetBackgroundView(background: parsed.background) },
            named: "container-background"
        )
    }

    @MainActor
    func testPerFamilyViewsDraw() {
        let parsed = spec("""
        {
          "view": {"items": [{"type": "text", "content": "Default view"}]},
          "views": {
            "small": {"gap": 2, "items": [
              {"type": "stat", "label": "Spent", "value": "$420", "spark": [4, 6, 5, 8, 7]},
              {"type": "badge", "label": "On track", "tone": "success"}
            ]},
            "medium": {"items": [
              {"type": "ring", "value": 3, "total": 4, "label": "Tasks"},
              {"type": "bar", "value": 42, "label": "Storage"},
              {"type": "spark", "values": [1, 4, 2, 6, 5], "label": "Trend"}
            ]},
            "large": {"background": "wash", "items": [
              {"type": "image", "src": "garden.jpg", "alt": "Garden", "width": 120, "height": 72},
              {"type": "row", "items": [
                {"type": "avatar", "src": "ada.png", "name": "Ada"},
                {"type": "text", "content": "Ada"},
                {"type": "toggle", "label": "Alerts", "action": "alerts.toggle", "value": true}
              ]},
              {"type": "button", "label": "Refresh", "icon": "arrow.clockwise", "action": "refresh"},
              {"type": "button", "label": "Ghost", "action": "ghost", "style": "plain"},
              {"type": "button", "label": "Disabled", "action": "off", "disabled": true}
            ]}
          }
        }
        """)
        for family in GenuiWidgetFamily.allCases {
            draw(
                GenuiWidgetView(
                    spec: parsed,
                    family: family,
                    images: { id in id.hasSuffix(".png") ? Image(systemName: "star.fill") : nil },
                    onAction: { _ in }
                ),
                named: "family-\(family.rawValue)",
                width: family == .small ? 155 : 329,
                height: family == .large ? 345 : (family == .medium ? 155 : 155)
            )
        }
    }

    @MainActor
    func testNewNodesDrawWithAndWithoutHostHooks() {
        let parsed = spec("""
        {"items": [
          {"type": "image", "src": "missing.png", "alt": "Missing", "height": 48},
          {"type": "image", "src": "present.png", "alt": "Present", "height": 48, "cornerRadius": 8},
          {"type": "image", "src": "logo", "circle": true, "width": 40, "height": 40},
          {"type": "avatar", "src": "ada.png", "name": "Ada Lovelace", "size": 36},
          {"type": "ring", "value": 72, "label": "Progress", "tone": "accent", "size": 64, "thickness": 7},
          {"type": "bar", "value": 30, "total": 100, "label": "Disk", "tone": "warning", "showValue": true},
          {"type": "spark", "values": [5, 5, 5], "label": "Flat", "tone": "success", "height": 24},
          {"type": "button", "label": "Refresh", "icon": "arrow.clockwise", "action": "refresh", "style": "filled"},
          {"type": "toggle", "label": "Alerts", "action": "alerts.toggle", "value": true, "tone": "success"},
          {"type": "toggle", "label": "Off", "action": "alerts.toggle", "value": false}
        ]}
        """)
        let images: GenuiWidgetImageProvider = { id in
            id == "present.png" || id == "ada.png" || id == "logo" ? Image(systemName: "star.fill") : nil
        }
        draw(GenuiWidgetView(spec: parsed, family: .large, images: images, onAction: { _ in }), named: "new-nodes-hosted", height: 420)
        // Without an action handler buttons and toggles draw disabled; images draw their placeholders.
        draw(GenuiWidgetView(spec: parsed, family: .large), named: "new-nodes-bare", height: 420)
    }

    @MainActor
    func testImageProviderReceivesEverySource() {
        final class Requested {
            var ids: [String] = []
        }
        let requested = Requested()
        let parsed = spec("""
        {"background": {"type": "image", "src": "bg-id"},
         "items": [
          {"type": "image", "src": "image-id"},
          {"type": "avatar", "src": "avatar-id", "name": "Ada"}
        ]}
        """)
        draw(
            GenuiWidgetView(spec: parsed, images: { id in
                requested.ids.append(id)
                return nil
            }),
            named: "image-provider"
        )
        XCTAssertEqual(Set(requested.ids), Set(["bg-id", "image-id", "avatar-id"]))
    }

    @MainActor
    func testBackgroundImageProxyDraws() {
        // `GenuiWidgetBackgroundView` is the piece a WidgetKit host puts inside .containerBackground(for: .widget).
        let parsed = spec(#"{"background": {"type": "image", "src": "bg-id"}, "containerBackground": true, "items": []}"#)
        draw(GenuiWidgetBackgroundView(background: parsed.background, images: { _ in Image(systemName: "photo") }), width: 155, height: 155)
    }

    @MainActor
    func testThemeEnvironmentApplies() {
        let parsed = spec(#"{"items": [{"type": "text", "content": "Themed", "tone": "accent"}, {"type": "badge", "label": "Ok", "tone": "success"}]}"#)
        let theme = GenuiWidgetTheme(
            accent: .purple,
            success: .green,
            warning: .yellow,
            danger: .pink,
            surface: .gray.opacity(0.2),
            wash: .gray.opacity(0.1),
            border: .gray.opacity(0.3),
            cornerRadius: 14,
            fonts: .system
        )
        draw(GenuiWidgetView(spec: parsed, theme: theme), named: "theme-init")
        draw(GenuiWidgetView(spec: parsed).genuiWidgetTheme(theme), named: "theme-environment")
    }

    func testWidgetTypographyScale() {
        XCTAssertEqual(GenuiWidgetTextStyle.largeTitle.pointSize, 40)
        XCTAssertEqual(GenuiWidgetTextStyle.title.pointSize, 36)
        XCTAssertEqual(GenuiWidgetTextStyle.title2.pointSize, 28)
        XCTAssertEqual(GenuiWidgetTextStyle.title3.pointSize, 23)
        XCTAssertEqual(GenuiWidgetTextStyle.headline.pointSize, 19)
        XCTAssertEqual(GenuiWidgetTextStyle.body.pointSize, 16)
        XCTAssertEqual(GenuiWidgetTextStyle.footnote.pointSize, 14)
        XCTAssertEqual(GenuiWidgetTextStyle.caption.pointSize, 12)
    }

    @MainActor
    func testSparklinePointsStayFiniteForFlatSeries() {
        let box = CGSize(width: 96, height: 24)
        for values in [[5.0, 5.0, 5.0], [0.0, -1.0, 2.5]] {
            let points = GenuiWidgetSparkline.points(values: values, size: box)
            XCTAssertEqual(points.count, values.count)
            for point in points {
                XCTAssertTrue(point.x.isFinite && point.y.isFinite, "\(point)")
                XCTAssertGreaterThanOrEqual(point.y, 0)
                XCTAssertLessThanOrEqual(point.y, box.height)
            }
        }
        let flat = GenuiWidgetSparkline.points(values: [5.0, 5.0, 5.0], size: box)
        for point in flat {
            XCTAssertEqual(point.y, box.height / 2, accuracy: 0.0001)
        }
    }
}
