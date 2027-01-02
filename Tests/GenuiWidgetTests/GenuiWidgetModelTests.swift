import XCTest
@testable import GenuiWidget

final class GenuiWidgetModelTests: XCTestCase {
    private func spec(_ json: String) -> GenuiWidgetSpec {
        GenuiWidgetSpec.parse(json)
    }

    // MARK: v1 subset

    func testV1SubsetStillReads() throws {
        let parsed = spec("""
        {
          "title": "Budget",
          "gap": 8,
          "items": [
            {"type": "text", "content": "Hello", "size": "h1", "tone": "success", "mono": true},
            {"type": "row", "justify": "between", "items": [
              {"type": "stat", "label": "Spent", "value": "$420", "delta": "-8%", "spark": [1, 2, 4, 3], "size": "hero"},
              {"type": "badge", "label": "On track", "tone": "success", "icon": "checkmark"}
            ]},
            {"type": "col", "gap": 2, "items": [
              {"type": "grid", "cols": 2, "items": [
                {"type": "card", "title": "Card", "eyebrow": "Now", "tone": "warning", "items": [
                  {"type": "keyvalue", "pairs": [["A", "1"], ["B", "2"]]},
                  {"type": "list", "items": ["one", {"title": "Two", "desc": "Details"}]},
                  {"type": "callout", "title": "Note", "content": "Careful", "tone": "danger"},
                  {"type": "divider", "label": "More"},
                  {"type": "spacer"}
                ]}
              ]}
            ]}
          ]
        }
        """)
        XCTAssertEqual(parsed.title, "Budget")
        XCTAssertEqual(parsed.gap, 8)
        XCTAssertFalse(parsed.containerBackground)
        XCTAssertNil(parsed.background)
        XCTAssertEqual(parsed.items.count, 3)

        guard case .text(let content, let size, _, let tone, let mono) = parsed.items[0].body else {
            return XCTFail("Expected text")
        }
        XCTAssertEqual(content, "Hello")
        XCTAssertEqual(size, .h1)
        XCTAssertEqual(tone, .success)
        XCTAssertTrue(mono)

        guard case .row(let rowItems, let justify) = parsed.items[1].body else {
            return XCTFail("Expected row")
        }
        XCTAssertEqual(justify, .between)
        XCTAssertEqual(rowItems.count, 2)
        guard case .stat(let label, let value, let delta, let spark, let hero) = rowItems[0].body else {
            return XCTFail("Expected stat")
        }
        XCTAssertEqual(label, "Spent")
        XCTAssertEqual(value, "$420")
        XCTAssertEqual(delta, "-8%")
        XCTAssertEqual(spark, [1, 2, 4, 3])
        XCTAssertTrue(hero)
        guard case .badge(let badgeLabel, let badgeTone, let icon) = rowItems[1].body else {
            return XCTFail("Expected badge")
        }
        XCTAssertEqual(badgeLabel, "On track")
        XCTAssertEqual(badgeTone, .success)
        XCTAssertEqual(icon, "checkmark")

        guard case .col(_, let colGap) = parsed.items[2].body else { return XCTFail("Expected col") }
        XCTAssertEqual(colGap, 2)
    }

    // MARK: Background

    func testSolidBackgroundColoursAndTokens() {
        guard case .solid(.literal(let color))? = spec(##"{"background": "#ff0000", "items": []}"##).background else {
            return XCTFail("Expected literal solid background")
        }
        XCTAssertEqual(color, GenuiWidgetColor(red: 1, green: 0, blue: 0, alpha: 1))

        guard case .solid(.literal(let rgba))? = spec(#"{"background": {"type": "color", "color": "rgba(0, 128, 255, 0.5)"}, "items": []}"#).background else {
            return XCTFail("Expected rgba solid background")
        }
        XCTAssertEqual(rgba.red, 0, accuracy: 0.001)
        XCTAssertEqual(rgba.green, 128.0 / 255.0, accuracy: 0.001)
        XCTAssertEqual(rgba.blue, 1, accuracy: 0.001)
        XCTAssertEqual(rgba.alpha, 0.5, accuracy: 0.001)

        guard case .solid(.token(.surface))? = spec(#"{"background": {"color": "surface"}, "items": []}"#).background else {
            return XCTFail("Expected token solid background")
        }
        XCTAssertNil(spec(#"{"background": "not-a-colour", "items": []}"#).background)
    }

    func testGradientBackgroundStopsAndAngle() {
        let parsed = spec("""
        {"background": {"type": "gradient", "angle": 90, "stops": [
          {"color": "#000000", "location": 0},
          {"color": "accent", "location": "100%"}
        ]}, "items": []}
        """)
        guard case .gradient(let gradient)? = parsed.background else {
            return XCTFail("Expected gradient background")
        }
        XCTAssertEqual(gradient.angle, 90)
        XCTAssertEqual(gradient.stops.count, 2)
        guard case .literal(let first) = gradient.stops[0].paint else { return XCTFail("Expected literal stop") }
        XCTAssertEqual(first, GenuiWidgetColor(red: 0, green: 0, blue: 0))
        XCTAssertEqual(gradient.stops[0].location, 0)
        XCTAssertEqual(gradient.stops[1].paint, .token(.accent))
        XCTAssertEqual(gradient.stops[1].location, 1, accuracy: 0.0001)

        // Evenly spaced stops and a named direction.
        let direction = spec(##"{"background": {"stops": ["#000", "#fff", "#f00"], "direction": "to right"}, "items": []}"##)
        guard case .gradient(let even)? = direction.background else { return XCTFail("Expected gradient") }
        XCTAssertEqual(even.angle, 90)
        XCTAssertEqual(even.stops.map(\.location), [0, 0.5, 1])

        // One stop is not a gradient.
        XCTAssertNil(spec(##"{"background": {"stops": ["#000"]}, "items": []}"##).background)
    }

    func testImageBackground() {
        let parsed = spec("""
        {"background": {"type": "image", "src": "assets/hero.png", "overlay": "#00000080", "opacity": 0.6, "fit": "fit"}, "items": []}
        """)
        guard case .image(let id, let overlay, let opacity, let fit)? = parsed.background else {
            return XCTFail("Expected image background")
        }
        XCTAssertEqual(id, "assets/hero.png")
        XCTAssertEqual(overlay, .literal(GenuiWidgetColor(red: 0, green: 0, blue: 0, alpha: 128.0 / 255.0)))
        XCTAssertEqual(opacity ?? 0, 0.6, accuracy: 0.0001)
        XCTAssertEqual(fit, .fit)

        guard case .image(let shorthandId, _, _, _)? = spec(#"{"background": {"image": "bg-1"}, "items": []}"#).background else {
            return XCTFail("Expected shorthand image background")
        }
        XCTAssertEqual(shorthandId, "bg-1")
        XCTAssertNil(spec(#"{"background": {"type": "image"}, "items": []}"#).background)
    }

    // MARK: Views and families

    func testPerFamilyViewsAndFallback() {
        let parsed = spec("""
        {
          "view": {"items": [{"type": "text", "content": "Default"}], "gap": 6},
          "views": {
            "small": {"items": [{"type": "text", "content": "Small"}], "gap": 2},
            "medium": [{"type": "text", "content": "Medium"}],
            "large": {"items": [{"type": "text", "content": "Large"}], "background": "surface"},
            "watch": {"items": [{"type": "text", "content": "Ignored"}]}
          }
        }
        """)
        func text(_ family: GenuiWidgetFamily) -> String? {
            guard case .text(let content, _, _, _, _) = parsed.items(for: family).first?.body else { return nil }
            return content
        }
        XCTAssertEqual(text(.small), "Small")
        XCTAssertEqual(text(.medium), "Medium")
        XCTAssertEqual(text(.large), "Large")
        XCTAssertEqual(parsed.gap(for: .small), 2)
        XCTAssertEqual(parsed.gap(for: .medium), 6)
        XCTAssertEqual(parsed.gap(for: .large), 6)
        XCTAssertEqual(parsed.background(for: .large), .solid(.token(.surface)))
        XCTAssertNil(parsed.background(for: .small))
        XCTAssertEqual(parsed.items(for: .small).count, 1)
        XCTAssertEqual(parsed.views.count, 3)

        // A missing family falls back to the default view.
        let onlySmall = spec("""
        {"views": {"small": {"items": [{"type": "text", "content": "Small"}]}},
         "view": {"items": [{"type": "text", "content": "Default"}]}}
        """)
        guard case .text(let smallText, _, _, _, _) = onlySmall.items(for: .small).first?.body else { return XCTFail("Expected small text") }
        XCTAssertEqual(smallText, "Small")
        guard case .text(let fallbackText, _, _, _, _) = onlySmall.items(for: .large).first?.body else { return XCTFail("Expected default text") }
        XCTAssertEqual(fallbackText, "Default")

        // v1 `items` remains the default view when there is no `view` or matching family.
        let v1 = spec(#"{"items": [{"type": "text", "content": "Legacy"}]}"#)
        guard case .text(let legacy, _, _, _, _) = v1.items(for: .small).first?.body else { return XCTFail("Expected legacy text") }
        XCTAssertEqual(legacy, "Legacy")
    }

    func testContainerBackgroundFlag() {
        XCTAssertTrue(spec(#"{"containerBackground": true, "background": "surface", "items": []}"#).containerBackground)
        XCTAssertTrue(spec(#"{"container_background": true, "items": []}"#).containerBackground)
        XCTAssertFalse(spec(#"{"items": []}"#).containerBackground)
    }

    // MARK: Images

    func testImageAndAvatarNodes() {
        let parsed = spec("""
        {"items": [
          {"type": "image", "src": "photos/garden.jpg", "alt": "Garden", "width": 120, "height": 80, "fit": "fit", "cornerRadius": 12},
          {"type": "image", "id": "logo", "circle": true},
          {"type": "avatar", "src": "people/ada.png", "name": "Ada Lovelace", "size": 48},
          {"type": "image", "alt": "No source"}
        ]}
        """)
        XCTAssertEqual(parsed.items.count, 3)
        guard case .image(let source, let alt, let circle, let width, let height, let fit, let cornerRadius) = parsed.items[0].body else {
            return XCTFail("Expected image")
        }
        XCTAssertEqual(source, "photos/garden.jpg")
        XCTAssertEqual(alt, "Garden")
        XCTAssertFalse(circle)
        XCTAssertEqual(width, 120)
        XCTAssertEqual(height, 80)
        XCTAssertEqual(fit, .fit)
        XCTAssertEqual(cornerRadius, 12)

        guard case .image(let logoSource, _, let logoCircle, _, _, let logoFit, _) = parsed.items[1].body else {
            return XCTFail("Expected circle image")
        }
        XCTAssertEqual(logoSource, "logo")
        XCTAssertTrue(logoCircle)
        XCTAssertEqual(logoFit, .fill)

        guard case .image(let avatarSource, let avatarAlt, let avatarCircle, let avatarWidth, let avatarHeight, _, _) = parsed.items[2].body else {
            return XCTFail("Expected avatar")
        }
        XCTAssertEqual(avatarSource, "people/ada.png")
        XCTAssertEqual(avatarAlt, "Ada Lovelace")
        XCTAssertTrue(avatarCircle)
        XCTAssertEqual(avatarWidth, 48)
        XCTAssertEqual(avatarHeight, 48)
    }

    // MARK: Figures

    func testRingAndBarNodes() {
        let parsed = spec("""
        {"items": [
          {"type": "ring", "value": 3, "total": 4, "label": "Done", "tone": "success", "size": 88, "thickness": 9, "text": "3/4"},
          {"type": "bar", "value": 42, "label": "Storage"},
          {"type": "bar", "value": 150, "total": 100, "showValue": false, "height": 10},
          {"type": "progress", "value": 75, "variant": "ring"},
          {"type": "progress", "progress": 0.5},
          {"type": "bar", "label": "No value"}
        ]}
        """)
        XCTAssertEqual(parsed.items.count, 5)
        guard case .ring(let value, let total, let label, let tone, let size, let thickness, let text) = parsed.items[0].body else {
            return XCTFail("Expected ring")
        }
        XCTAssertEqual(value, 3)
        XCTAssertEqual(total, 4)
        XCTAssertEqual(label, "Done")
        XCTAssertEqual(tone, .success)
        XCTAssertEqual(size, 88)
        XCTAssertEqual(thickness, 9)
        XCTAssertEqual(text, "3/4")

        guard case .bar(let barValue, let barTotal, let barLabel, _, _, let showValue) = parsed.items[1].body else {
            return XCTFail("Expected bar")
        }
        XCTAssertEqual(barValue, 42)
        XCTAssertEqual(barTotal, 100)
        XCTAssertEqual(barLabel, "Storage")
        XCTAssertTrue(showValue)

        guard case .bar(let clamped, _, _, _, let barHeight, let hiddenValue) = parsed.items[2].body else {
            return XCTFail("Expected clamped bar")
        }
        XCTAssertEqual(clamped, 100)
        XCTAssertEqual(barHeight, 10)
        XCTAssertFalse(hiddenValue)

        guard case .ring(let ringValue, _, _, _, _, _, _) = parsed.items[3].body else {
            return XCTFail("Expected progress ring")
        }
        XCTAssertEqual(ringValue, 75)

        guard case .bar(let fractional, let fractionalTotal, _, _, _, _) = parsed.items[4].body else {
            return XCTFail("Expected progress bar")
        }
        XCTAssertEqual(fractional, 50)
        XCTAssertEqual(fractionalTotal, 100)
    }

    func testBarHeightsClampToWidgetScale() {
        let parsed = spec("""
        {"items": [
          {"type": "bar", "value": 1, "height": 6},
          {"type": "bar", "value": 1, "height": 30},
          {"type": "bar", "value": 1}
        ]}
        """)
        guard case .bar(_, _, _, _, let thin, _) = parsed.items[0].body else { return XCTFail("Expected thin bar") }
        guard case .bar(_, _, _, _, let thick, _) = parsed.items[1].body else { return XCTFail("Expected thick bar") }
        guard case .bar(_, _, _, _, let defaulted, _) = parsed.items[2].body else { return XCTFail("Expected default bar") }
        XCTAssertEqual(thin, 10)
        XCTAssertEqual(thick, 18)
        XCTAssertNil(defaulted)
    }

    func testGlyphNodes() {
        let parsed = spec("""
        {"items": [
          {"type": "glyph", "name": "checkmark", "tone": "info", "size": 42, "radius": 12, "label": "Merged"},
          {"type": "icon", "symbol": "arrow.up.right", "tone": "success", "size": 30, "cornerRadius": 9},
          {"type": "glyph", "emoji": "🔥", "size": 28},
          {"type": "glyph", "name": "star", "tile": false, "size": 18},
          {"type": "glyph"}
        ]}
        """)
        XCTAssertEqual(parsed.items.count, 4)
        guard case .glyph(let name, let tone, let size, let radius, let tile, let label) = parsed.items[0].body else {
            return XCTFail("Expected glyph")
        }
        XCTAssertEqual(name, "checkmark")
        XCTAssertEqual(tone, .info)
        XCTAssertEqual(size, 42)
        XCTAssertEqual(radius, 12)
        XCTAssertTrue(tile)
        XCTAssertEqual(label, "Merged")

        guard case .glyph(let arrowName, let arrowTone, let arrowSize, let arrowRadius, let arrowTile, _) = parsed.items[1].body else {
            return XCTFail("Expected icon alias")
        }
        XCTAssertEqual(arrowName, "arrow.up.right")
        XCTAssertEqual(arrowTone, .success)
        XCTAssertEqual(arrowSize, 30)
        XCTAssertEqual(arrowRadius, 9)
        XCTAssertTrue(arrowTile)

        guard case .glyph(let emoji, let emojiTone, let emojiSize, _, _, _) = parsed.items[2].body else {
            return XCTFail("Expected emoji glyph")
        }
        XCTAssertEqual(emoji, "🔥")
        XCTAssertNil(emojiTone)
        XCTAssertEqual(emojiSize, 28)

        guard case .glyph(let star, _, let starSize, _, let starTile, _) = parsed.items[3].body else {
            return XCTFail("Expected bare glyph")
        }
        XCTAssertEqual(star, "star")
        XCTAssertEqual(starSize, 18)
        XCTAssertFalse(starTile)
    }

    func testTileAliasAndCardItems() {
        let parsed = spec("""
        {"items": [
          {"type": "tile", "items": [{"type": "stat", "label": "Açık", "value": "3"}]},
          {"type": "card", "title": "Panel", "items": [{"type": "stat", "label": "Ajan", "value": "0"}]}
        ]}
        """)
        XCTAssertEqual(parsed.items.count, 2)
        guard case .card(let title, let eyebrow, _, let items) = parsed.items[0].body else { return XCTFail("Expected tile card") }
        XCTAssertNil(title)
        XCTAssertNil(eyebrow)
        XCTAssertEqual(items.count, 1)
        guard case .card(let cardTitle, _, _, let cardItems) = parsed.items[1].body else { return XCTFail("Expected card") }
        XCTAssertEqual(cardTitle, "Panel")
        XCTAssertEqual(cardItems.count, 1)
    }

    func testRadialAndLayeredBackgrounds() {
        let radial = spec("""
        {"background": {"type": "radial", "center": [0.87, 0.01], "radius": 1.05, "stops": [
          {"color": "#a76aff", "location": 0}, {"color": "clear", "location": 0.61}
        ]}, "items": []}
        """)
        guard case .radial(let glow)? = radial.background else { return XCTFail("Expected radial background") }
        XCTAssertEqual(glow.centerX, 0.87, accuracy: 0.0001)
        XCTAssertEqual(glow.centerY, 0.01, accuracy: 0.0001)
        XCTAssertEqual(glow.radius, 1.05, accuracy: 0.0001)
        XCTAssertEqual(glow.stops.count, 2)
        XCTAssertEqual(glow.stops[0].paint, .literal(GenuiWidgetColor.parse("#a76aff")!))
        XCTAssertEqual(glow.stops[1].paint, .token(.clear))
        XCTAssertEqual(glow.stops[1].location, 0.61, accuracy: 0.0001)

        let centered = spec(##"{"background": {"type": "glow", "center": {"x": "98%", "y": -0.13}, "radius": "70%", "stops": ["#ed78df", "clear"]}, "items": []}"##)
        guard case .radial(let centeredGlow)? = centered.background else { return XCTFail("Expected centered radial") }
        XCTAssertEqual(centeredGlow.centerX, 0.98, accuracy: 0.0001)
        XCTAssertEqual(centeredGlow.centerY, -0.13, accuracy: 0.0001)
        XCTAssertEqual(centeredGlow.radius, 0.7, accuracy: 0.0001)

        let layered = spec("""
        {"background": {"type": "layers", "layers": [
          {"type": "gradient", "angle": 123, "stops": [{"color": "#126dd6", "location": 0}, {"color": "#233998", "location": 1}]},
          {"type": "radial", "center": [0, 0.12], "stops": [{"color": "#228cf0", "location": 0}, {"color": "clear", "location": 0.71}]}
        ]}, "items": []}
        """)
        guard case .layers(let layers)? = layered.background, layers.count == 2 else { return XCTFail("Expected two layers") }
        guard case .gradient = layers[0] else { return XCTFail("Expected gradient bottom layer") }
        guard case .radial = layers[1] else { return XCTFail("Expected radial top layer") }

        let arrayShorthand = spec("""
        {"background": ["#000000", {"type": "radial", "stops": ["#ffffff", "clear"]}], "items": []}
        """)
        guard case .layers(let shorthand)? = arrayShorthand.background, shorthand.count == 2 else { return XCTFail("Expected layered array") }
        guard case .solid = shorthand[0] else { return XCTFail("Expected solid bottom") }
        guard case .radial = shorthand[1] else { return XCTFail("Expected radial top") }
    }

    func testFidelity06FixturesDecodeCleanly() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "v2-fidelity-06", withExtension: "json", subdirectory: "Fixtures"))
        let data = try Data(contentsOf: url)
        let raw = try JSONDecoder().decode([String: GenuiWidgetValue].self, from: data)
        XCTAssertEqual(Set(raw.keys), Set(["streak", "today", "quiz", "timer", "progress"]))
        for (key, value) in raw {
            var reader = GenuiWidgetReader()
            let parsed = reader.spec(value)
            XCTAssertEqual(reader.droppedCount, 0, "\(key) has dropped nodes")
            for family in GenuiWidgetFamily.allCases {
                let items = parsed.items(for: family)
                XCTAssertFalse(items.isEmpty, "\(key).\(family.rawValue) should have items")
                if case .layers(let layers)? = parsed.background(for: family) {
                    XCTAssertEqual(layers.count, 2, "\(key).\(family.rawValue) background layers")
                    guard case .radial = layers.last else {
                        XCTFail("\(key).\(family.rawValue) top layer should be a radial glow")
                        continue
                    }
                } else {
                    XCTFail("\(key).\(family.rawValue) should use a layered background")
                }
            }
        }

        var todayReader = GenuiWidgetReader()
        let today = todayReader.spec(try XCTUnwrap(raw["today"]))
        let medium = today.items(for: GenuiWidgetFamily.medium)
        guard case .row(let topItems, _) = medium[0].body else { return XCTFail("today medium starts with a row") }
        // The left side is a nested row: hero stat + checkmark glyph.
        guard case .row(let heroRow, _) = topItems[0].body else { return XCTFail("today medium hero row") }
        guard case .glyph(let checkName, let checkTone, let checkSize, let checkRadius, _, _) = heroRow[1].body else {
            return XCTFail("today medium checkmark glyph")
        }
        XCTAssertEqual(checkName, "checkmark")
        XCTAssertEqual(checkTone, GenuiWidgetTone.info)
        XCTAssertEqual(checkSize, 42)
        XCTAssertEqual(checkRadius, 12)
        guard case .card(_, _, _, let cardItems) = topItems[1].body else { return XCTFail("today medium counter card") }
        XCTAssertEqual(cardItems.count, 2)

        var progressReader = GenuiWidgetReader()
        let progress = progressReader.spec(try XCTUnwrap(raw["progress"]))
        let progressMedium = progress.items(for: GenuiWidgetFamily.medium)
        guard case .row(let columns, _) = progressMedium[0].body, columns.count == 2 else { return XCTFail("progress medium row") }
        guard case .col(let leftItems, _) = columns[0].body, leftItems.count == 2 else { return XCTFail("progress medium left col") }
        guard case .spark(_, _, let sparkTone, let sparkHeight) = leftItems[1].body else { return XCTFail("progress medium spark") }
        XCTAssertEqual(sparkTone, GenuiWidgetTone.neutral)
        XCTAssertEqual(sparkHeight ?? 0, 26)
    }

    func testSparkNode() {
        let parsed = spec("""
        {"items": [
          {"type": "spark", "values": [1, "2.5", true, null], "label": "Trend", "tone": "accent", "height": 32},
          {"type": "spark", "data": [5]},
          {"type": "spark", "values": ["bad", 2]}
        ]}
        """)
        XCTAssertEqual(parsed.items.count, 1)
        guard case .spark(let values, let label, let tone, let height) = parsed.items[0].body else {
            return XCTFail("Expected spark")
        }
        XCTAssertEqual(values, [1, 2.5, 1, 0])
        XCTAssertEqual(label, "Trend")
        XCTAssertEqual(tone, .accent)
        XCTAssertEqual(height, 32)

        let raw = (0..<40).map { String($0) }.joined(separator: ",")
        let long = spec("{\"items\": [{\"type\": \"spark\", \"values\": [\(raw)]}]}")
        guard case .spark(let capped, _, _, _) = long.items.first?.body else { return XCTFail("Expected capped spark") }
        XCTAssertEqual(capped.count, GenuiWidgetLimits.sparkPoints)
    }

    // MARK: Actions

    func testButtonNodeFieldsPayloadAndValidation() {
        let parsed = spec("""
        {"items": [
          {"type": "button", "label": "Refresh", "icon": "arrow.clockwise", "action": "refresh.home", "id": "btn-1",
           "payload": {"scope": "home", "count": 2, "nested": {"ok": true}}, "tone": "accent", "style": "outline"},
          {"type": "button", "label": "Disabled", "action": "do.it", "disabled": true},
          {"type": "button", "label": "ID only", "id": "custom-id", "enabled": false},
          {"type": "button", "label": "Bad name", "action": "bad name!"},
          {"type": "button", "action": "no.label"}
        ]}
        """)
        XCTAssertEqual(parsed.items.count, 4)
        guard case .button(let label, let icon, let id, let name, let payload, let tone, let style, let disabled) = parsed.items[0].body else {
            return XCTFail("Expected button")
        }
        XCTAssertEqual(label, "Refresh")
        XCTAssertEqual(icon, "arrow.clockwise")
        XCTAssertEqual(id, "btn-1")
        XCTAssertEqual(name, "refresh.home")
        XCTAssertEqual(payload["scope"], .string("home"))
        XCTAssertEqual(payload["count"], .number(2))
        XCTAssertEqual(payload["nested"], .object(["ok": .bool(true)]))
        XCTAssertEqual(tone, .accent)
        XCTAssertEqual(style, .outline)
        XCTAssertFalse(disabled)

        guard case .button(_, _, _, let disabledName, _, _, _, let isDisabled) = parsed.items[1].body else {
            return XCTFail("Expected disabled button")
        }
        XCTAssertEqual(disabledName, "do.it")
        XCTAssertTrue(isDisabled)

        guard case .button(_, _, let onlyID, let onlyName, _, _, _, let idDisabled) = parsed.items[2].body else {
            return XCTFail("Expected id button")
        }
        XCTAssertEqual(onlyID, "custom-id")
        XCTAssertEqual(onlyName, "custom-id")
        XCTAssertTrue(idDisabled)

        guard case .button(_, _, _, let badName, _, _, _, _) = parsed.items[3].body else {
            return XCTFail("Expected invalid-name button")
        }
        XCTAssertNil(badName)

        // The whole payload is capped, deterministically by sorted key.
        let keys = (0..<40).map { "\"k\($0)\": \($0)" }.joined(separator: ",")
        let big = spec("{\"items\": [{\"type\": \"button\", \"label\": \"Big\", \"action\": \"big\", \"payload\": {\(keys)}}]}")
        guard case .button(_, _, _, _, let cappedPayload, _, _, _) = big.items.first?.body else { return XCTFail("Expected button") }
        XCTAssertEqual(cappedPayload.count, GenuiWidgetLimits.payloadKeys)
        XCTAssertNotNil(cappedPayload["k0"])
    }

    func testToggleNode() {
        let parsed = spec("""
        {"items": [
          {"type": "toggle", "label": "Hide done", "action": "filter.hideDone", "id": "hide-done", "value": true, "payload": {"list": "tasks"}, "tone": "success"},
          {"type": "toggle", "label": "Default", "action": "toggle.default"},
          {"type": "switch", "label": "Enabled", "action": "toggle.enabled", "enabled": false},
          {"type": "toggle", "action": "no.label"}
        ]}
        """)
        XCTAssertEqual(parsed.items.count, 3)
        guard case .toggle(let label, let on, let id, let name, let payload, let tone, let disabled) = parsed.items[0].body else {
            return XCTFail("Expected toggle")
        }
        XCTAssertEqual(label, "Hide done")
        XCTAssertTrue(on)
        XCTAssertEqual(id, "hide-done")
        XCTAssertEqual(name, "filter.hideDone")
        XCTAssertEqual(payload, ["list": .string("tasks")])
        XCTAssertEqual(tone, .success)
        XCTAssertFalse(disabled)

        guard case .toggle(_, let defaultOn, _, _, _, _, _) = parsed.items[1].body else { return XCTFail("Expected toggle") }
        XCTAssertFalse(defaultOn)

        guard case .toggle(_, _, _, let switchName, _, _, let switchDisabled) = parsed.items[2].body else { return XCTFail("Expected switch") }
        XCTAssertEqual(switchName, "toggle.enabled")
        XCTAssertTrue(switchDisabled)
    }

    func testActionTypeAndNameValidation() {
        XCTAssertEqual(GenuiWidgetActionName.valid("  refresh.home  "), "refresh.home")
        XCTAssertEqual(GenuiWidgetActionName.valid("a-b_c.1"), "a-b_c.1")
        XCTAssertNil(GenuiWidgetActionName.valid(""))
        XCTAssertNil(GenuiWidgetActionName.valid("bad name"))
        XCTAssertNil(GenuiWidgetActionName.valid(String(repeating: "a", count: 65)))

        let action = GenuiWidgetAction(id: "n1", name: "toggle.one", payload: ["value": .bool(true)], kind: .toggle, value: true)
        XCTAssertEqual(action.kind, .toggle)
        XCTAssertEqual(action.value, true)
        XCTAssertEqual(action.payload["value"], .bool(true))
    }

    // MARK: Reader bounds and entry points

    func testParseInvalidAndOversizedJSON() {
        XCTAssertTrue(spec("{ not json }").items.isEmpty)
        XCTAssertTrue(spec("[]").items.isEmpty)
        let huge = "{\"items\": [{\"type\": \"text\", \"content\": \"" + String(repeating: "a", count: GenuiWidgetLimits.rawBytes + 100) + "\"}]}"
        XCTAssertTrue(spec(huge).items.isEmpty)
    }

    func testNodeLimitDropsExtraNodes() {
        let texts = (0..<60).map { "{\"type\": \"text\", \"content\": \"Line \($0)\"}" }.joined(separator: ",")
        let parsed = spec("{\"items\": [\(texts)]}")
        XCTAssertEqual(parsed.items.count, GenuiWidgetLimits.nodes)
    }

    func testDepthLimitDropsTooDeepContainers() {
        var node = "{\"type\": \"text\", \"content\": \"Deep\"}"
        for _ in 0..<6 {
            node = "{\"type\": \"col\", \"items\": [\(node)]}"
        }
        let parsed = spec("{\"items\": [\(node)]}")
        // depth 0..4 are allowed; the deepest container's child is dropped.
        var depth = 0
        var current = parsed.items.first
        while let node = current {
            guard case .col(let items, _) = node.body else { break }
            depth += 1
            current = items.first
        }
        XCTAssertEqual(depth, GenuiWidgetLimits.depth + 1)
        XCTAssertNil(current)
    }

    func testReaderAcceptsDecodedValue() throws {
        let json = Data(#"{"view": {"items": [{"type": "text", "content": "Decoded"}]}, "background": "accent"}"#.utf8)
        let value = try JSONDecoder().decode(GenuiWidgetValue.self, from: json)
        var reader = GenuiWidgetReader()
        let parsed = reader.spec(value)
        XCTAssertEqual(parsed.items.count, 1)
        XCTAssertEqual(parsed.background, .solid(.token(.accent)))
        XCTAssertEqual(reader.droppedCount, 0)
    }

    func testSpecCanBeBuiltInCode() {
        let node = GenuiWidgetNode(body: .toggle(label: "On", on: true, id: "sw", name: "sample.toggle", payload: [:], tone: nil, disabled: false))
        let spec = GenuiWidgetSpec(
            title: "Built",
            gap: 4,
            background: .gradient(GenuiWidgetGradient(stops: [
                .init(paint: .token(.accent), location: 0),
                .init(paint: .token(.surface), location: 1),
            ], angle: 135)),
            containerBackground: true,
            items: [node],
            views: [.small: GenuiWidgetFamilyView(items: [node], gap: 2, background: .solid(.token(.wash)))]
        )
        XCTAssertEqual(spec.items(for: .small).count, 1)
        XCTAssertEqual(spec.gap(for: .small), 2)
        XCTAssertEqual(spec.background(for: .small), .solid(.token(.wash)))
        XCTAssertEqual(spec.background(for: .large), spec.background)
        XCTAssertEqual(spec.background(for: .large)?.gradientAngleForTesting, 135)
    }
}

private extension GenuiWidgetBackground {
    var gradientAngleForTesting: Double? {
        guard case .gradient(let gradient) = self else { return nil }
        return gradient.angle
    }
}
