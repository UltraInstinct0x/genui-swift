import SwiftUI
import XCTest
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
@testable import GenuiWidget

/// Renders the actual 0.6.0 resolver-output specs (`Fixtures/v2-fidelity-06.json`, exported by dev-widget-examples
/// from `chief-widgets/native/fidelity-06-fixtures.json`) at real widget sizes with a mock Pim header and 16pt
/// WidgetKit-style content margins. Set `GENUI_WIDGET_SNAPSHOT_DIR` on macOS to keep the PNGs.
final class GenuiWidgetV2PreviewTests: XCTestCase {
    private static let previewTheme = GenuiWidgetTheme(
        accent: Color(red: 79 / 255, green: 142 / 255, blue: 179 / 255),
        success: Color(red: 72 / 255, green: 163 / 255, blue: 132 / 255),
        warning: .orange,
        danger: .red,
        surface: Color(red: 44 / 255, green: 44 / 255, blue: 46 / 255),
        wash: Color.white.opacity(0.12),
        border: Color.white.opacity(0.18),
        cornerRadius: 12,
        fonts: .system
    )

    private static let order = ["today", "progress", "quiz", "streak", "timer"]
    private static let titles = [
        "today": "Bugün — Pim",
        "progress": "İlerleme — Pim",
        "quiz": "Yol seçimi",
        "streak": "Günlük seri",
        "timer": "Sıradaki oturum",
    ]

    private func specs() throws -> [String: GenuiWidgetSpec] {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "v2-fidelity-06", withExtension: "json", subdirectory: "Fixtures"),
            "Missing v2-fidelity-06.json fixture"
        )
        let data = try Data(contentsOf: url)
        let raw = try JSONDecoder().decode([String: GenuiWidgetValue].self, from: data)
        var out: [String: GenuiWidgetSpec] = [:]
        for (key, value) in raw {
            var reader = GenuiWidgetReader()
            out[key] = reader.spec(value)
        }
        return out
    }

    private struct WidgetPreview: View {
        let spec: GenuiWidgetSpec
        let title: String
        let family: GenuiWidgetFamily
        let size: CGSize
        let showsHeader: Bool
        let theme: GenuiWidgetTheme

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                if showsHeader {
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color(red: 0.45, green: 0.86, blue: 0.62))
                            .frame(width: 18, height: 18)
                        Text(title)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        Text(size.width < 200 ? "12 min" : "12 min, 31 sec")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                GenuiWidgetView(spec: spec, family: family, theme: theme)
            }
            .padding(16)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background {
                GenuiWidgetBackgroundView(background: spec.background(for: family), theme: theme)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }

    @MainActor
    private func save(_ view: some View, named name: String, scale: CGFloat = 3, file: StaticString = #filePath, line: UInt = #line) {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        renderer.scale = scale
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
        if let directory = ProcessInfo.processInfo.environment["GENUI_WIDGET_SNAPSHOT_DIR"] {
            let folder = URL(fileURLWithPath: directory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
               let png = bitmap.representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("\(name).png"))
            }
        }
        #endif
    }

    @MainActor
    private func preview(_ icon: String, _ spec: GenuiWidgetSpec, family: GenuiWidgetFamily, size: CGSize) {
        save(
            WidgetPreview(
                spec: spec,
                title: Self.titles[icon] ?? spec.title ?? "Pim",
                family: family,
                size: size,
                showsHeader: true,
                theme: Self.previewTheme
            ),
            named: "v2-\(icon)-\(family.rawValue)"
        )
    }

    @MainActor
    func testV2FidelityMediumPreviews() throws {
        let specs = try specs()
        for icon in Self.order {
            let spec = try XCTUnwrap(specs[icon])
            preview(icon, spec, family: .medium, size: CGSize(width: 338, height: 158))
        }
    }

    @MainActor
    func testV2FidelitySmallPreviews() throws {
        let specs = try specs()
        for icon in Self.order {
            let spec = try XCTUnwrap(specs[icon])
            preview(icon, spec, family: .small, size: CGSize(width: 158, height: 158))
        }
    }

    @MainActor
    func testV2FidelityLargePreviews() throws {
        let specs = try specs()
        for icon in Self.order {
            let spec = try XCTUnwrap(specs[icon])
            preview(icon, spec, family: .large, size: CGSize(width: 338, height: 354))
        }
    }

    @MainActor
    func testV2FidelityMediumContactSheet() throws {
        let specs = try specs()
        let medium: [WidgetPreview] = Self.order.map { icon in
            WidgetPreview(spec: specs[icon] ?? GenuiWidgetSpec(), title: Self.titles[icon] ?? icon, family: .medium, size: CGSize(width: 338, height: 158), showsHeader: true, theme: Self.previewTheme)
        }
        let sheet = VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 20) { medium[0]; medium[1] }
            HStack(spacing: 20) { medium[2]; medium[3] }
            medium[4]
        }
        .padding(28)
        .background(Color(red: 12 / 255, green: 15 / 255, blue: 23 / 255))
        save(sheet, named: "v2-preview-sheet")
    }

    @MainActor
    func testV2FidelitySmallAndLargeContactSheet() throws {
        let specs = try specs()
        let smalls: [WidgetPreview] = Self.order.map { icon in
            WidgetPreview(spec: specs[icon] ?? GenuiWidgetSpec(), title: Self.titles[icon] ?? icon, family: .small, size: CGSize(width: 158, height: 158), showsHeader: true, theme: Self.previewTheme)
        }
        let larges: [WidgetPreview] = ["progress", "streak", "timer"].map { icon in
            WidgetPreview(spec: specs[icon] ?? GenuiWidgetSpec(), title: Self.titles[icon] ?? icon, family: .large, size: CGSize(width: 338, height: 354), showsHeader: true, theme: Self.previewTheme)
        }
        let sheet = VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) { smalls[0]; smalls[1]; smalls[2]; smalls[3]; smalls[4] }
            HStack(alignment: .top, spacing: 20) { larges[0]; larges[1]; larges[2] }
        }
        .padding(28)
        .background(Color(red: 12 / 255, green: 15 / 255, blue: 23 / 255))
        save(sheet, named: "v2-preview-sheet-small-large", scale: 2)
    }
}
