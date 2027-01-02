import SwiftUI
import XCTest
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
@testable import GenuiWidget

/// Renders the v2 widget manifests (the chief-widgets designs: Bugün, İlerleme, Yol seçimi, Seri, Sayaç) at real
/// widget sizes with a mock Pim header and WidgetKit-like 16pt content margins, so the visual scale can be judged.
/// Set `GENUI_WIDGET_SNAPSHOT_DIR` on macOS to keep the PNGs.
final class GenuiWidgetV2PreviewTests: XCTestCase {
    private static let todayBackground = ##"{"type":"gradient","angle":132,"stops":[{"color":"#2587db","location":0},{"color":"#1955ce","location":0.5},{"color":"#283e9b","location":1}]}"##
    private static let progressBackground = ##"{"type":"gradient","angle":154,"stops":[{"color":"#29a66d","location":0},{"color":"#147953","location":0.5},{"color":"#0a5745","location":1}]}"##
    private static let quizBackground = ##"{"type":"gradient","angle":141,"stops":[{"color":"#ca66d4","location":0},{"color":"#9d43d9","location":0.5},{"color":"#6623a3","location":1}]}"##
    private static let streakBackground = ##"{"type":"gradient","angle":138,"stops":[{"color":"#9b65ec","location":0},{"color":"#6338cb","location":0.5},{"color":"#342178","location":1}]}"##
    private static let timerBackground = ##"{"type":"gradient","angle":140,"stops":[{"color":"#d68d24","location":0},{"color":"#b85623","location":0.5},{"color":"#8c381f","location":1}]}"##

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

    private func today(_ family: String) -> String {
        switch family {
        case "small":
            return """
            {"title":"Bugün — Pim","containerBackground":true,"background":\(Self.todayBackground),"views":{"small":{"gap":4,"items":[
              {"type":"stat","label":"Birleşen PR","value":"34","size":"hero"},
              {"type":"row","justify":"between","items":[
                {"type":"stat","label":"Açık","value":"3"},
                {"type":"stat","label":"Ajan","value":"0"}
              ]},
              {"type":"badge","label":"Sıradaki: Board spike","tone":"info"}
            ]}}}
            """
        default:
            return """
            {"title":"Bugün — Pim","containerBackground":true,"background":\(Self.todayBackground),"views":{"medium":{"gap":8,"items":[
              {"type":"row","justify":"between","items":[
                {"type":"stat","label":"Birleşen PR","value":"34","size":"hero"},
                {"type":"col","gap":6,"items":[
                  {"type":"stat","label":"Açık","value":"3"},
                  {"type":"stat","label":"Ajan","value":"0"}
                ]}
              ]},
              {"type":"badge","label":"Sıradaki: Board spike","tone":"info","icon":"arrow.forward"}
            ]}}}
            """
        }
    }

    private func progress(_ family: String) -> String {
        let timeline = "[0,1,8,8,16,23,24,30,30,30,30,31,36]"
        switch family {
        case "small":
            return """
            {"title":"İlerleme — Pim","containerBackground":true,"background":\(Self.progressBackground),"views":{"small":{"gap":4,"items":[
              {"type":"stat","label":"Adım","value":"17/28","size":"hero"},
              {"type":"spark","values":\(timeline),"tone":"success","height":23}
            ]}}}
            """
        case "large":
            return """
            {"title":"İlerleme — Pim","containerBackground":true,"background":\(Self.progressBackground),"views":{"large":{"gap":14,"items":[
              {"type":"stat","label":"Adım","value":"17/28","size":"hero"},
              {"type":"col","gap":11,"items":[
                {"type":"bar","value":10,"total":17,"showValue":true,"label":"Render","tone":"success","height":13},
                {"type":"bar","value":5,"total":7,"showValue":true,"label":"Composer","tone":"info","height":13},
                {"type":"bar","value":2,"total":4,"showValue":true,"label":"Upstream","tone":"warning","height":13}
              ]},
              {"type":"spark","values":\(timeline),"tone":"success","height":47,"label":"36 birleştirme commit’i"}
            ]}}}
            """
        default:
            return """
            {"title":"İlerleme — Pim","containerBackground":true,"background":\(Self.progressBackground),"views":{"medium":{"gap":6,"items":[
              {"type":"row","justify":"between","items":[
                {"type":"stat","label":"Adım","value":"17/28","size":"hero"},
                {"type":"col","gap":4,"items":[
                  {"type":"bar","value":10,"total":17,"showValue":false,"label":"Render","tone":"success","height":6},
                  {"type":"bar","value":5,"total":7,"showValue":false,"label":"Composer","tone":"info","height":6},
                  {"type":"bar","value":2,"total":4,"showValue":false,"label":"Upstream","tone":"warning","height":6}
                ]}
              ]}
            ]}}}
            """
        }
    }

    private func quiz(_ family: String) -> String {
        if family == "medium" {
            return """
            {"title":"Yol seçimi","containerBackground":true,"background":\(Self.quizBackground),"views":{"medium":{"gap":8,"items":[
              {"type":"text","content":"Hangi yöne gidelim?","size":"display"},
              {"type":"row","justify":"between","items":[
                {"type":"button","label":"Board spike","id":"answer-a","action":"pim-roadmap-answer","style":"filled","tone":"neutral","disabled":true,"payload":{"questionId":"pim-next-2027-01-02","optionId":"a","answer":"Board spike"}},
                {"type":"button","label":"Genui medya","id":"answer-b","action":"pim-roadmap-answer","style":"filled","tone":"neutral","disabled":true,"payload":{"questionId":"pim-next-2027-01-02","optionId":"b","answer":"Genui medya"}},
                {"type":"button","label":"Widget alanı","id":"answer-c","action":"pim-roadmap-answer","style":"filled","tone":"neutral","disabled":true,"payload":{"questionId":"pim-next-2027-01-02","optionId":"c","answer":"Widget alanı"}}
              ]}
            ]}}}
            """
        }
        return """
        {"title":"Yol seçimi","containerBackground":true,"background":\(Self.quizBackground),"views":{"small":{"gap":4,"items":[
          {"type":"text","content":"Hangi yöne gidelim?","size":"h3"},
          {"type":"col","gap":3,"items":[
            {"type":"button","label":"Board spike","id":"answer-a","action":"pim-roadmap-answer","style":"filled","tone":"neutral","disabled":true,"payload":{"questionId":"q","optionId":"a","answer":"Board spike"}},
            {"type":"button","label":"Genui medya","id":"answer-b","action":"pim-roadmap-answer","style":"filled","tone":"neutral","disabled":true,"payload":{"questionId":"q","optionId":"b","answer":"Genui medya"}},
            {"type":"button","label":"Widget alanı","id":"answer-c","action":"pim-roadmap-answer","style":"filled","tone":"neutral","disabled":true,"payload":{"questionId":"q","optionId":"c","answer":"Widget alanı"}}
          ]}
        ]}}}
        """
    }

    private func streak(_ family: String) -> String {
        if family == "small" {
            return """
            {"title":"Günlük seri","containerBackground":true,"background":\(Self.streakBackground),"views":{"small":{"gap":4,"items":[
              {"type":"row","justify":"center","items":[
                {"type":"ring","value":7,"total":7,"label":"gün","tone":"warning","size":74,"thickness":10,"text":"7"}
              ]},
              {"type":"text","content":"Bugün tamam","size":"caption","align":"center","tone":"muted"}
            ]}}}
            """
        }
        return """
        {"title":"Günlük seri","containerBackground":true,"background":\(Self.streakBackground),"views":{"medium":{"gap":4,"items":[
          {"type":"row","justify":"between","items":[
            {"type":"ring","value":7,"total":7,"label":"gün","tone":"warning","size":86,"thickness":12,"text":"7"},
            {"type":"col","gap":4,"items":[
              {"type":"text","content":"Günlük seri","size":"h2"},
              {"type":"badge","label":"Bugün tamam","tone":"warning","icon":"flame.fill"}
            ]}
          ]}
        ]}}}
        """
    }

    private func timer(_ family: String) -> String {
        if family == "small" {
            return """
            {"title":"Sıradaki oturum","containerBackground":true,"background":\(Self.timerBackground),"views":{"small":{"gap":4,"items":[
              {"type":"col","gap":2,"items":[
                {"type":"text","content":"Günlük review","size":"h3"},
                {"type":"text","content":"12:11","size":"display","mono":true},
                {"type":"text","content":"Hedef saat · TSİ","size":"caption","tone":"muted"}
              ]},
              {"type":"bar","value":0,"total":1080000,"showValue":false,"label":"Duraklatılan süre","tone":"warning","height":10}
            ]}}}
            """
        }
        return """
        {"title":"Sıradaki oturum","containerBackground":true,"background":\(Self.timerBackground),"views":{"medium":{"gap":8,"items":[
          {"type":"row","justify":"between","items":[
            {"type":"col","gap":2,"items":[
              {"type":"text","content":"Günlük review","size":"h2"},
              {"type":"text","content":"12:11","size":"display","mono":true},
              {"type":"text","content":"Hedef saat · TSİ","size":"caption","tone":"muted"}
            ]},
            {"type":"bar","value":0,"total":1080000,"showValue":false,"label":"Duraklatılan süre","tone":"warning","height":12}
          ]}
        ]}}}
        """
    }

    private struct WidgetPreview: View {
        let spec: GenuiWidgetSpec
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
                        Text(spec.title ?? "Pim")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        Text("12 min, 31 sec")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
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
    private func preview(_ json: String, family: GenuiWidgetFamily, size: CGSize, named name: String) {
        let spec = GenuiWidgetSpec.parse(json)
        save(
            WidgetPreview(spec: spec, family: family, size: size, showsHeader: true, theme: Self.previewTheme),
            named: name
        )
    }

    @MainActor
    func testV2MediumWidgetsRender() {
        preview(today("medium"), family: .medium, size: CGSize(width: 338, height: 158), named: "v2-today-medium")
        preview(progress("medium"), family: .medium, size: CGSize(width: 338, height: 158), named: "v2-progress-medium")
        preview(quiz("medium"), family: .medium, size: CGSize(width: 338, height: 158), named: "v2-quiz-medium")
        preview(streak("medium"), family: .medium, size: CGSize(width: 338, height: 158), named: "v2-streak-medium")
        preview(timer("medium"), family: .medium, size: CGSize(width: 338, height: 158), named: "v2-timer-medium")
    }

    @MainActor
    func testV2SmallAndLargeWidgetsRender() {
        preview(progress("small"), family: .small, size: CGSize(width: 158, height: 158), named: "v2-progress-small")
        preview(today("small"), family: .small, size: CGSize(width: 158, height: 158), named: "v2-today-small")
        preview(quiz("small"), family: .small, size: CGSize(width: 158, height: 158), named: "v2-quiz-small")
        preview(streak("small"), family: .small, size: CGSize(width: 158, height: 158), named: "v2-streak-small")
        preview(timer("small"), family: .small, size: CGSize(width: 158, height: 158), named: "v2-timer-small")
        preview(progress("large"), family: .large, size: CGSize(width: 338, height: 354), named: "v2-progress-large")
    }

    @MainActor
    func testV2MediumContactSheet() {
        let items: [(String, String)] = [
            ("v2-today-medium", today("medium")),
            ("v2-progress-medium", progress("medium")),
            ("v2-quiz-medium", quiz("medium")),
            ("v2-streak-medium", streak("medium")),
            ("v2-timer-medium", timer("medium")),
        ]
        let sheet = VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 20) {
                WidgetPreview(spec: .parse(items[0].1), family: .medium, size: CGSize(width: 338, height: 158), showsHeader: true, theme: Self.previewTheme)
                WidgetPreview(spec: .parse(items[1].1), family: .medium, size: CGSize(width: 338, height: 158), showsHeader: true, theme: Self.previewTheme)
            }
            HStack(spacing: 20) {
                WidgetPreview(spec: .parse(items[2].1), family: .medium, size: CGSize(width: 338, height: 158), showsHeader: true, theme: Self.previewTheme)
                WidgetPreview(spec: .parse(items[3].1), family: .medium, size: CGSize(width: 338, height: 158), showsHeader: true, theme: Self.previewTheme)
            }
            WidgetPreview(spec: .parse(items[4].1), family: .medium, size: CGSize(width: 338, height: 158), showsHeader: true, theme: Self.previewTheme)
        }
        .padding(28)
        .background(Color(red: 12 / 255, green: 15 / 255, blue: 23 / 255))
        save(sheet, named: "v2-preview-sheet")
    }
}
