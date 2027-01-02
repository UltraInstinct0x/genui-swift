import SwiftUI
import XCTest
@testable import GenuiKit

/// Wave 4 core: action names, the act-text message (plugin golden vectors), payloads, link/date validation.
final class GenuiInteractionCoreTests: GenuiTestCase {
    private struct GoldenCase: Decodable {
        let name: String
        let text: String
    }

    private func goldenTexts() throws -> [String: String] {
        let data = try Data(contentsOf: try XCTUnwrap(Bundle.module.url(forResource: "act-golden", withExtension: "json", subdirectory: "Fixtures")))
        let cases = try JSONDecoder().decode([GoldenCase].self, from: data)
        return Dictionary(uniqueKeysWithValues: cases.map { ($0.name, $0.text) })
    }

    private func f(_ name: String, _ value: GenuiActionValue) -> GenuiActionPayload.Field {
        .init(name, value)
    }

    /// The plugin's `web/act.ts` outputs, produced by Node 26 running the plugin source (Fixtures/act-golden.json).
    func testActTextGoldenVectors() throws {
        let golden = try goldenTexts()
        var cases: [(String, String, GenuiActionPayload)] = []

        cases.append(("approve", "approve", GenuiPayloadBuilder.button(label: "Approve")))
        cases.append(("book", "book", GenuiPayloadBuilder.submit(
            answers: [f("size", .string("M")), f("extras", .array([.string("Breakfast"), .string("Late checkout")]))],
            fields: [f("guest", .string("Ada Lovelace")), f("notes", .string("line1\nline2"))],
            total: 2,
            answered: 2
        )))
        cases.append(("choose_migration", "choose_migration", GenuiPayloadBuilder.choices(question: "Which way?", selected: ["In place"], mode: "single")))
        cases.append(("toggle", "toggle", GenuiPayloadBuilder.switchToggle(checked: true, label: "Notify me")))
        cases.append(("go", "go", GenuiActionPayload([
            f("type", .string("button")),
            f("empty", .object([])),
            f("arr", .array([.number(1), .number(2)])),
            f("q", .string("say \"hi\"")),
            f("t", .string(" a ")),
        ])))
        cases.append(("field", "save_email", GenuiPayloadBuilder.input(value: "ada@example.com", id: "email", submit: true)))
        cases.append(("slider", "budget", GenuiPayloadBuilder.slider(value: 400, id: "budget")))
        cases.append(("checkbox_plain", "toggle", GenuiPayloadBuilder.checkbox(checked: false, label: "Email me")))
        cases.append(("flat_strings", "check", GenuiActionPayload([
            f("plain", .string("hello world")),
            f("risky", .string("line1\nline2")),
            f("quoted", .string("say \"hi\"")),
            f("padded", .string(" a ")),
            f("empty", .string("")),
            f("tab", .string("a\tb")),
            f("slash", .string("a/b")),
            f("backslash", .string("a\\b")),
            f("unicode", .string("公司 ✓")),
            f("bool", .bool(true)),
            f("off", .bool(false)),
            f("n", .number(0)),
            f("neg", .number(-3.5)),
            f("nested", .object([
                f("inner", .object([f("deep", .string("ok")), f("empty", .object([]))])),
                f("empty", .object([])),
            ])),
            f("list", .array([.number(1), .string("a"), .bool(true), .null, .object([f("k", .string("v"))])])),
        ])))
        cases.append(("truncate", "long", GenuiPayloadBuilder.textarea(value: String(repeating: "a", count: 20050), id: "notes")))
        cases.append(("bad_name", "approve\nfields.x: y", GenuiPayloadBuilder.button(label: "Approve")))
        cases.append(("empty_object_only", "noop", GenuiActionPayload([
            f("type", .string("button")),
            f("o", .object([])),
            f("a", .array([])),
        ])))

        for (name, actionName, payload) in cases {
            let expected = try XCTUnwrap(golden[name], "Missing golden case \(name)")
            XCTAssertEqual(GenuiActText.text(name: actionName, payload: payload), expected, name)
        }
        // The design doc's own vectors (without the label extra on the bare toggle).
        XCTAssertEqual(GenuiActText.text(name: "toggle", payload: GenuiPayloadBuilder.switchToggle(checked: true)), "[genui-action] toggle\nchecked: true")
        let long = GenuiActText.text(name: "long", payload: GenuiPayloadBuilder.textarea(value: String(repeating: "a", count: 20050), id: "notes"))
        XCTAssertTrue(long.contains("\n… (cut: "))
    }

    func testTruncationCutsAtTwentyThousandUTF16Units() {
        let text = GenuiActText.text(name: "a", payload: GenuiPayloadBuilder.textarea(value: String(repeating: "b", count: 21_000)))
        XCTAssertTrue(text.contains("… (cut: "))
        let firstLine = text.components(separatedBy: "\n… (cut: ").first ?? ""
        XCTAssertEqual(firstLine.utf16.count, GenuiActText.maxCharacters)
    }

    func testActionNameValidation() {
        for valid in ["approve", "choose.migration", "a_b-1", "A", String(repeating: "x", count: 64)] {
            XCTAssertEqual(GenuiActionName.normalized(valid), valid, valid)
        }
        for invalid in ["", "   ", "approve\nfields.x: y", "approve now", "two words", "ünïcode", String(repeating: "x", count: 65)] {
            XCTAssertNil(GenuiActionName.normalized(invalid), invalid)
        }
        XCTAssertEqual(GenuiActionName.normalized("  approve  "), "approve")
    }

    func testInvalidActionAtDecodeDisablesControl() throws {
        let spec = try decode(#"{"items":[{"type":"button","label":"Approve","action":"approve\nfields.x: y"}]}"#)
        guard case .button(let button) = spec.items[0].body else { return XCTFail("A button was expected") }
        XCTAssertNil(button.action)
        XCTAssertTrue(button.invalidAction)
        XCTAssertFalse(GenuiActionName.isValid("bad\naction"))
    }

    func testPayloadBuilders() {
        XCTAssertEqual(GenuiActText.text(name: "approve", payload: GenuiPayloadBuilder.button(label: "Approve")), "[genui-action] approve\nlabel: Approve")
        XCTAssertEqual(GenuiActText.text(name: "choose", payload: GenuiPayloadBuilder.choices(question: "Which?", selected: ["A", "B"], mode: "multi")), "[genui-action] choose\nquestion: Which?\nselected: [\"A\",\"B\"]\nmode: multi")
        XCTAssertEqual(GenuiActText.text(name: "in", payload: GenuiPayloadBuilder.input(value: "hi", id: "name", submit: true)), "[genui-action] in\nvalue: hi\nid: name\nsubmit: true")
        XCTAssertEqual(GenuiActText.text(name: "in", payload: GenuiPayloadBuilder.input(value: "hi")), "[genui-action] in\nvalue: hi")
        XCTAssertEqual(GenuiActText.text(name: "ta", payload: GenuiPayloadBuilder.textarea(value: "two\nlines", id: "notes")), "[genui-action] ta\nvalue: \"two\\nlines\"\nid: notes")
        XCTAssertEqual(GenuiActText.text(name: "sel", payload: GenuiPayloadBuilder.select(value: "prod", id: "env")), "[genui-action] sel\nvalue: prod\nid: env")
        XCTAssertEqual(GenuiActText.text(name: "seg", payload: GenuiPayloadBuilder.segmentedControl(value: "Week", id: "view")), "[genui-action] seg\nvalue: Week\nid: view")
        XCTAssertEqual(GenuiActText.text(name: "sl", payload: GenuiPayloadBuilder.slider(value: 4.5, id: "x")), "[genui-action] sl\nvalue: 4.5\nid: x")
        XCTAssertEqual(GenuiActText.text(name: "cb", payload: GenuiPayloadBuilder.checkbox(checked: true, label: "Email")), "[genui-action] cb\nchecked: true\nlabel: Email")
        XCTAssertEqual(GenuiActText.text(name: "sw", payload: GenuiPayloadBuilder.switchToggle(checked: false, label: "Dark")), "[genui-action] sw\nchecked: false\nlabel: Dark")
        XCTAssertEqual(GenuiActText.text(name: "rd", payload: GenuiPayloadBuilder.radio(value: "M", label: "Size")), "[genui-action] rd\nvalue: M\nlabel: Size")
        XCTAssertEqual(GenuiActText.text(name: "reset", payload: GenuiPayloadBuilder.submitReset(groups: ["q1", "q2"])), "[genui-action] reset\ngroups: [\"q1\",\"q2\"]")
    }

    func testLinkClassificationAndFileLinks() {
        XCTAssertEqual(GenuiLinkTarget.classify("https://pi.dev/x"), .external("https://pi.dev/x"))
        XCTAssertEqual(GenuiLinkTarget.classify("  http://example.com  "), .external("http://example.com"))
        XCTAssertEqual(GenuiLinkTarget.classify("mailto:ada@example.com"), .external("mailto:ada@example.com"))
        XCTAssertEqual(GenuiLinkTarget.classify("javascript:alert(1)"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("data:text/html,<b>x</b>"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("//host/path"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("mailto:not-an-address"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify(String(repeating: "a", count: 2049)), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("https://pi.dev/\u{0001}"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("src/app.ts#L12"), .file(path: "src/app.ts", line: 12))
        XCTAssertEqual(GenuiLinkTarget.classify("src/my%20file.ts#L12-L14"), .file(path: "src/my file.ts", line: 12))
        XCTAssertEqual(GenuiLinkTarget.classify("src/app.ts"), .file(path: "src/app.ts", line: nil))
        XCTAssertEqual(GenuiLinkTarget.classify("src/app.ts#L0"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("src/app.ts#L14-L12"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("src/app.ts?raw=1"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("ftp://example.com/x"), .invalid)
        XCTAssertEqual(GenuiLinkTarget.classify("C:\\work\\file.txt#L3"), .file(path: "C:\\work\\file.txt", line: 3))
        XCTAssertEqual(GenuiLinkTarget.classify(nil), .invalid)
    }

    func testLinkDecodeKeepsOnlySafeTargets() throws {
        let spec = try decode(#"{"items":[{"type":"link","label":"Pi","href":"https://pi.dev"},{"type":"link","label":"File","href":"src/app.ts#L12"},{"type":"link","label":"Bad","href":"javascript:alert(1)"}]}"#)
        guard case .link(let online) = spec.items[0].body,
              case .link(let file) = spec.items[1].body,
              case .link(let bad) = spec.items[2].body else { return XCTFail("Three links were expected") }
        XCTAssertEqual(online.target, .external("https://pi.dev"))
        XCTAssertEqual(file.href, "src/app.ts#L12")
        XCTAssertEqual(file.target, .file(path: "src/app.ts", line: 12))
        XCTAssertNil(bad.href)
        XCTAssertEqual(bad.target, .invalid)
    }

    func testDatePickerValidation() {
        XCTAssertTrue(GenuiDatePicker.isISODate("2026-10-12"))
        XCTAssertTrue(GenuiDatePicker.isISODate("2024-02-29"))
        XCTAssertFalse(GenuiDatePicker.isISODate("2023-02-29"))
        XCTAssertFalse(GenuiDatePicker.isISODate("2026-02-30"))
        XCTAssertFalse(GenuiDatePicker.isISODate("0000-01-01"))
        XCTAssertFalse(GenuiDatePicker.isISODate("2026-1-1"))
        XCTAssertTrue(GenuiDatePicker.isValidValue("2026-10-12", mode: .single))
        XCTAssertFalse(GenuiDatePicker.isValidValue("2026-10-12/2026-10-13", mode: .single))
        XCTAssertTrue(GenuiDatePicker.isValidValue("2026-10-12/2026-10-18", mode: .range))
        XCTAssertFalse(GenuiDatePicker.isValidValue("2026-10-18/2026-10-12", mode: .range))
        XCTAssertFalse(GenuiDatePicker.isValidValue("2026-10-12/", mode: .range))
        XCTAssertFalse(GenuiDatePicker.isValidValue("2026-10-10", mode: .single, min: "2026-10-12"))
        XCTAssertTrue(GenuiDatePicker.isValidValue("2026-10-12", mode: .single, min: "2026-10-12", max: "2026-10-20"))
        XCTAssertFalse(GenuiDatePicker.isValidValue("2026-10-21", mode: .single, min: "2026-10-12", max: "2026-10-20"))
    }

    func testCopyFirstLines() {
        XCTAssertEqual(GenuiCopy.firstLines("a\nb\nc", 2), "a\nb")
        XCTAssertEqual(GenuiCopy.firstLines("a\r\nb\r\nc", 2), "a\r\nb")
        XCTAssertEqual(GenuiCopy.firstLines("one line", 1), "one line")
        XCTAssertEqual(GenuiCopy.firstLines("a\nb", 0), "")
    }

    func testDecodeInteractionFixtures() throws {
        let buttonSpec = try decode(fixture: "button")
        guard case .row(let row) = buttonSpec.items[0].body, row.items.count == 2,
              case .button(let approve) = row.items[0].body, case .button(let reject) = row.items[1].body else {
            return XCTFail("A row of two buttons was expected")
        }
        XCTAssertEqual(approve.label, "Approve")
        XCTAssertEqual(approve.tone, .primary)
        XCTAssertEqual(approve.action, "approve")
        XCTAssertFalse(approve.invalidAction)
        XCTAssertEqual(reject.tone, .ghost)
        XCTAssertEqual(reject.action, "reject")

        let choicesSpec = try decode(fixture: "choices")
        guard case .choices(let choices) = choicesSpec.items[0].body else { return XCTFail("choices") }
        XCTAssertEqual(choices.prompt, "Which way should we migrate?")
        XCTAssertEqual(choices.items.count, 3)
        XCTAssertTrue(choices.items[0].recommended)
        XCTAssertTrue(choices.items[2].disabled)
        XCTAssertEqual(choices.items[2].reason, "The certificate ends on Friday")
        XCTAssertEqual(choices.submit, "Use this one")
        XCTAssertEqual(choices.action, "choose_migration")
        XCTAssertFalse(choices.isPaper)
        XCTAssertTrue(choices.isSingle)
        XCTAssertEqual(choices.resolvedMax, 1)

        let inputSpec = try decode(fixture: "input")
        guard case .input(let input) = inputSpec.items[0].body else { return XCTFail("input") }
        XCTAssertEqual(input.id, "email")
        XCTAssertEqual(input.inputType, .email)
        XCTAssertEqual(input.placeholder, "you@example.com")
        XCTAssertFalse(input.isPassword)

        let editorSpec = try decode(fixture: "editor")
        guard case .editor(let editor) = editorSpec.items[0].body else { return XCTFail("editor") }
        XCTAssertEqual(editor.id, "draft")
        XCTAssertEqual(editor.rows, 5)
        XCTAssertEqual(editor.value, "Hello Ann,\n\n")

        let selectSpec = try decode(fixture: "select")
        guard case .select(let select) = selectSpec.items[0].body else { return XCTFail("select") }
        XCTAssertEqual(select.options, ["dev", "staging", "production"])
        XCTAssertNil(select.selected)

        let segSpec = try decode(fixture: "segmented-control")
        guard case .segmentedControl(let seg) = segSpec.items[0].body else { return XCTFail("segmented") }
        XCTAssertEqual(seg.value, "Week")

        let dateSpec = try decode(fixture: "date-picker")
        guard case .datePicker(let picker) = dateSpec.items[0].body else { return XCTFail("date-picker") }
        XCTAssertTrue(picker.isRange)
        XCTAssertEqual(picker.value, "2026-10-12/2026-10-18")

        let sliderSpec = try decode(fixture: "slider")
        guard case .slider(let slider) = sliderSpec.items[0].body else { return XCTFail("slider") }
        XCTAssertEqual(slider.min, 0)
        XCTAssertEqual(slider.max, 1000)
        XCTAssertEqual(slider.step, 50)
        XCTAssertEqual(slider.value, 400)

        let checkboxSpec = try decode(fixture: "checkbox")
        XCTAssertEqual(checkboxSpec.items.count, 2)
        guard case .checkbox(let first) = checkboxSpec.items[0].body, case .checkbox(let second) = checkboxSpec.items[1].body else { return XCTFail("checkboxes") }
        XCTAssertEqual(first.group, "extras")
        XCTAssertTrue(first.checked)
        XCTAssertFalse(second.checked)
        XCTAssertEqual(first.value, "Breakfast")

        let radioSpec = try decode(fixture: "radio")
        guard case .radio(let radio) = radioSpec.items[0].body else { return XCTFail("radio") }
        XCTAssertEqual(radio.group, "size")
        XCTAssertEqual(radio.options, ["S", "M", "L"])
        XCTAssertNil(radio.selected)

        let submitSpec = try decode(fixture: "submit")
        guard case .submit(let submit) = submitSpec.items[2].body else { return XCTFail("submit") }
        XCTAssertEqual(submit.action, "book")
        XCTAssertEqual(submit.groups, ["guest"])
        guard case .slider(let nights) = submitSpec.items[1].body else { return XCTFail("slider") }
        XCTAssertEqual(nights.min, 1)
        XCTAssertEqual(nights.max, 14)

        let tabsSpec = try decode(fixture: "tabs")
        guard case .tabs(let tabs) = tabsSpec.items[0].body else { return XCTFail("tabs") }
        XCTAssertEqual(tabs.tabs.map(\.label), ["npm", "pnpm"])
        XCTAssertEqual(tabs.tabs[0].items.count, 1)
        guard case .code(let code) = tabs.tabs[0].items[0].body else { return XCTFail("code in tab") }
        XCTAssertEqual(code.code, "npm install pele")

        let accordionSpec = try decode(fixture: "accordion")
        guard case .accordion(let accordion) = accordionSpec.items[0].body else { return XCTFail("accordion") }
        XCTAssertEqual(accordion.items[0].title, "Why so slow?")
        XCTAssertEqual(accordion.items[0].items.count, 1)

        let popoverSpec = try decode(fixture: "popover")
        guard case .popover(let popover) = popoverSpec.items[0].body else { return XCTFail("popover") }
        XCTAssertEqual(popover.label, "What is P95?")
        XCTAssertEqual(popover.content, "95 of 100 requests are faster than this.")

        let copySpec = try decode(fixture: "copy")
        guard case .copy(let copy) = copySpec.items[0].body else { return XCTFail("copy") }
        XCTAssertEqual(copy.text, "10 Downing Street")
        XCTAssertEqual(copy.label, "Copy the address")
        XCTAssertFalse(copy.expandable)
    }

    func testDecodeLimitsAndAliases() throws {
        // A password field is decoded (drawn disabled with a note, never collected); textarea options objects adopt labels.
        let spec = try decode(#"{"items":[{"type":"input","id":"pw","label":"Password","inputType":"password"},{"type":"select","id":"pick","options":[{"label":"One"},{"value":"Two"}],"selected":1},{"type":"tabs","tabs":[{"label":"A","content":{"type":"text","content":"inside"}}]},{"type":"checkbox","label":"Plain"}]}"#)
        guard case .input(let password) = spec.items[0].body, case .select(let select) = spec.items[1].body,
              case .tabs(let tabs) = spec.items[2].body, case .checkbox(let plain) = spec.items[3].body else {
            return XCTFail("Expected decoded controls")
        }
        XCTAssertTrue(password.isPassword)
        XCTAssertEqual(select.options, ["One", "Two"])
        XCTAssertEqual(select.selected, 1)
        XCTAssertEqual(tabs.tabs.count, 1)
        XCTAssertEqual(tabs.tabs[0].items.count, 1)
        XCTAssertNil(plain.group)
        XCTAssertEqual(plain.value, "Plain")

        // Slider repair: min/max swap, value clamps, defaults apply.
        let sliders = try decode(#"{"items":[{"type":"slider","max":10,"min":-5,"value":50},{"type":"slider"}]}"#)
        guard case .slider(let first) = sliders.items[0].body, case .slider(let second) = sliders.items[1].body else { return XCTFail("sliders") }
        XCTAssertEqual(first.min, -5)
        XCTAssertEqual(first.max, 10)
        XCTAssertEqual(first.value, 10)
        XCTAssertEqual(second.min, 0)
        XCTAssertEqual(second.max, 100)
        XCTAssertEqual(second.value, 0)

        // Choices over 8 keeps the first 8; submit without action survives.
        let items = (0..<11).map { "{\"label\":\"item \($0)\"}" }.joined(separator: ",")
        let many = try decode("{\"items\":[{\"type\":\"choices\",\"items\":[\(items)],\"submit\":\"Pick\"},{\"type\":\"submit\",\"label\":\"Send\"}]}")
        guard case .choices(let capped) = many.items[0].body, case .submit(let noAction) = many.items[1].body else { return XCTFail("choices") }
        XCTAssertEqual(capped.items.count, 8)
        XCTAssertNil(capped.action)
        XCTAssertNil(noAction.action)
        XCTAssertFalse(noAction.invalidAction)

        // Missing required fields drop the node, as the plugin's repair does; a drawable node keeps the block.
        let dropped = try decode(#"{"items":[{"type":"button"},{"type":"choices","items":[]},{"type":"editor","id":"x"},{"type":"tabs","tabs":[]},{"type":"accordion","items":[]},{"type":"text","content":"kept"}]}"#)
        XCTAssertEqual(dropped.items.count, 1)
        guard case .text(let kept) = dropped.items[0].body else { return XCTFail("the kept text") }
        XCTAssertEqual(kept.content, "kept")

        // Reset action is validated like the action.
        let reset = try decode(#"{"items":[{"type":"submit","label":"Again","resetAction":"bad\nname"}]}"#)
        guard case .submit(let submit) = reset.items[0].body else { return XCTFail("submit") }
        XCTAssertNil(submit.resetAction)
    }
}

// MARK: - Controller, state and submission

@MainActor
final class ActionRecorder {
    var actions: [GenuiAction] = []
    var outcomes: [GenuiActionOutcome] = []
    var nextOutcome: GenuiActionOutcome = .sent
    var delay: Duration?

    func handler() -> GenuiActionHandler {
        { [self] action in
            actions.append(action)
            if let delay { try? await Task.sleep(for: delay) }
            let outcome = nextOutcome
            outcomes.append(outcome)
            return outcome
        }
    }
}

@MainActor
final class GenuiInteractionControllerTests: GenuiTestCase {
    private func controller(_ raw: String, key: String = "block", debounce: Duration = .milliseconds(20)) throws -> (GenuiInteractionController, GenuiSpec) {
        let spec = try decode(raw)
        return (GenuiInteractionController(key: key, spec: spec, debounceDelay: debounce), spec)
    }

    func testBlockKeyAndStore() throws {
        XCTAssertEqual(GenuiBlockKey.fingerprint("{\"items\":[]}"), "4ew0qd")
        XCTAssertEqual(GenuiBlockKey.make(itemID: "item-1", fenceIndex: 2, raw: "{\"items\":[]}"), "item-1/2:4ew0qd")
        XCTAssertNotEqual(GenuiBlockKey.fingerprint("a"), GenuiBlockKey.fingerprint("b"))

        let spec = try decode(#"{"items":[{"type":"input","id":"name","label":"Name"},{"type":"button","label":"Go","action":"go"}]}"#)
        let store = GenuiInteractionStore(maxBlocks: 2)
        let first = store.controller(forKey: "a", spec: spec)
        first.setField(id: "name", value: "Ada")
        XCTAssertTrue(store.controller(forKey: "a", spec: spec) === first)
        XCTAssertEqual(store.controller(forKey: "a", spec: spec).fields["name"], "Ada")
        _ = store.controller(forKey: "b", spec: spec)
        _ = store.controller(forKey: "c", spec: spec)
        XCTAssertEqual(store.count, 2)
        XCTAssertNil(store.controller(for: "a"))
        XCTAssertNotNil(store.controller(for: "b"))
    }

    func testDefaultsSeededFromModel() throws {
        let raw = #"""
        {"items":[
          {"type":"input","id":"name","value":"Ada"},
          {"type":"input","id":"pw","inputType":"password","value":"hunter2"},
          {"type":"textarea","id":"notes","value":"hello"},
          {"type":"editor","id":"draft","value":"Hi"},
          {"type":"select","id":"env","options":["dev","prod"],"selected":1},
          {"type":"segmented-control","id":"view","options":["Week","Month"],"value":"Month"},
          {"type":"slider","id":"nights","min":1,"max":14,"value":3},
          {"type":"date-picker","id":"when","value":"2026-10-12"},
          {"type":"checkbox","group":"extras","label":"Breakfast","checked":true},
          {"type":"checkbox","group":"extras","label":"Late checkout"},
          {"type":"radio","group":"size","options":["S","M","L"],"selected":1}
        ]}
        """#
        let (controller, _) = try controller(raw)
        XCTAssertEqual(controller.fields["name"], "Ada")
        XCTAssertEqual(controller.fields["notes"], "hello")
        XCTAssertEqual(controller.fields["draft"], "Hi")
        XCTAssertEqual(controller.fields["env"], "prod")
        XCTAssertEqual(controller.fields["view"], "Month")
        XCTAssertEqual(controller.fields["nights"], "3")
        XCTAssertEqual(controller.fields["when"], "2026-10-12")
        XCTAssertNil(controller.fields["pw"])
        XCTAssertNil(controller.rawFields["pw"])
        XCTAssertEqual(controller.multiAnswers["extras"], ["Breakfast"])
        XCTAssertEqual(controller.answers["size"], "M")

        // Clearing stores "", not removes; clearing a checkbox group keeps an explicit empty array.
        controller.setField(id: "name", value: "")
        XCTAssertEqual(controller.rawFields["name"], "")
        XCTAssertEqual(controller.fields["name"], "")
        controller.setMultiAnswer(group: "extras", value: "Breakfast", checked: false)
        XCTAssertEqual(controller.multiAnswers["extras"], [])
        XCTAssertEqual(controller.rawMultiAnswers["extras"], [])
    }

    func testFieldValidationAndSecrets() throws {
        let raw = #"{"items":[{"type":"input","id":"pw","inputType":"password"},{"type":"input","id":"n","inputType":"number"},{"type":"segmented-control","id":"seg","options":["A","B"],"value":"A"},{"type":"date-picker","id":"day","min":"2026-01-01","max":"2026-12-31"}]}"#
        let (controller, _) = try controller(raw)
        controller.setField(id: "pw", value: "secret")
        XCTAssertNil(controller.rawFields["pw"])
        XCTAssertNil(controller.fields["pw"])

        controller.setField(id: "n", value: "12")
        XCTAssertEqual(controller.fields["n"], "12")
        XCTAssertEqual(controller.numericValues["n"], 12)
        controller.setField(id: "n", value: "abc")
        XCTAssertTrue(controller.invalidNumericFields.contains("n"))
        XCTAssertEqual(controller.numericValues["n"], 12)
        controller.setField(id: "n", value: "")
        XCTAssertTrue(controller.invalidNumericFields.isEmpty)

        controller.setField(id: "seg", value: "Z")
        XCTAssertEqual(controller.fields["seg"], "A")
        controller.setField(id: "seg", value: "B")
        XCTAssertEqual(controller.fields["seg"], "B")

        controller.setField(id: "day", value: "2026-02-30")
        XCTAssertEqual(controller.fields["day"], "")
        controller.setField(id: "day", value: "2026-05-05")
        XCTAssertEqual(controller.fields["day"], "2026-05-05")
    }

    func testAnswersFilterToOptionsAndExplicitEmpty() throws {
        let raw = #"{"items":[{"type":"radio","group":"size","options":["S","M"]},{"type":"choices","group":"pick","items":[{"label":"A"},{"label":"B"}]},{"type":"checkbox","group":"extras","label":"Breakfast"}]}"#
        let (controller, _) = try controller(raw)
        controller.setAnswer(group: "size", choice: "XL")
        XCTAssertNil(controller.answers["size"])
        controller.setAnswer(group: "size", choice: "M")
        XCTAssertEqual(controller.answers["size"], "M")
        controller.setAnswer(group: "pick", choice: "A")
        XCTAssertEqual(controller.answers["pick"], "A")
        controller.setMultiAnswer(group: "extras", value: "Other", checked: true)
        XCTAssertEqual(controller.multiAnswers["extras"], [])
    }

    func testSubmissionRegistryDiagnostics() throws {
        let raw = #"""
        {"items":[
          {"type":"input","id":"email"},
          {"type":"input","id":"email"},
          {"type":"input","id":"pw","inputType":"password"},
          {"type":"radio","group":"q1","options":["A","B"],"answer":1},
          {"type":"choices","group":"q1","items":[{"label":"A"}]},
          {"type":"checkbox","group":"extras","label":"One"},
          {"type":"checkbox","group":"extras","label":"Two"},
          {"type":"submit","label":"Send","action":"go","groups":["q1","q1","pw","missing"]}
        ]}
        """#
        let (controller, _) = try controller(raw)
        let registry = controller.registry
        XCTAssertEqual(registry.keys, ["email", "pw", "q1", "extras"])
        XCTAssertEqual(registry.diagnostics.count, 5, "\(registry.diagnostics)")
        XCTAssertTrue(registry.diagnostics.contains { $0.contains("conflicts") })
        XCTAssertTrue(registry.diagnostics.contains { $0.contains("duplicate submission member 'q1'") })
        XCTAssertTrue(registry.diagnostics.contains { $0.contains("cannot require secret field 'pw'") })
        XCTAssertTrue(registry.diagnostics.contains { $0.contains("unknown submission member 'missing'") })
        guard case .checkbox(_, let choices)? = registry.member("extras") else { return XCTFail("checkbox member") }
        XCTAssertEqual(choices.map(\.value), ["One", "Two"])
        guard case .radio(_, let label, let options, let answer?, let explanation)? = registry.member("q1") else { return XCTFail("radio member") }
        XCTAssertEqual(label, "q1")
        XCTAssertEqual(options, ["A", "B"])
        XCTAssertEqual(answer, .number(1))
        XCTAssertNil(explanation)
    }

    func testSubmitPayloadGoldenBook() async throws {
        let raw = #"""
        {"items":[
          {"type":"radio","group":"size","label":"Size","options":["S","M","L"]},
          {"type":"checkbox","group":"extras","label":"Breakfast"},
          {"type":"checkbox","group":"extras","label":"Late checkout"},
          {"type":"input","id":"guest","label":"Name"},
          {"type":"textarea","id":"notes","label":"Notes"},
          {"type":"input","id":"pw","label":"Password","inputType":"password"},
          {"type":"input","id":"bad","label":"Amount","inputType":"number"},
          {"type":"date-picker","id":"day","label":"Day"},
          {"type":"submit","label":"Book","action":"book","groups":["size","extras"]}
        ]}
        """#
        let (controller, spec) = try controller(raw)
        controller.setAnswer(group: "size", choice: "M")
        controller.toggleCheckbox(path: "1", node: checkbox(spec.items[1]), checked: true)
        controller.toggleCheckbox(path: "2", node: checkbox(spec.items[2]), checked: true)
        controller.setField(id: "guest", value: "Ada Lovelace")
        controller.setField(id: "notes", value: "line1\nline2")
        controller.setField(id: "bad", value: "abc")
        controller.setField(id: "day", value: "bogus")
        guard case .submit(let submit) = spec.items[8].body else { return XCTFail("submit") }
        let payload = controller.submitPayload(for: submit)
        XCTAssertEqual(GenuiActText.text(name: "book", payload: payload), "[genui-action] book\nanswers.size: M\nanswers.extras: [\"Breakfast\",\"Late checkout\"]\nfields.guest: Ada Lovelace\nfields.notes: \"line1\\nline2\"\ntotal: 2\nanswered: 2")

        let resolution = controller.submitResolution(for: submit)
        XCTAssertTrue(resolution.ready)
        XCTAssertTrue(resolution.hasOutOfScopePayload)
        XCTAssertFalse(resolution.hasUnknownMember)
        XCTAssertEqual(resolution.total, 2)
        XCTAssertEqual(resolution.answered, 2)

        let recorder = ActionRecorder()
        let outcome = await controller.submitForm(path: "8", node: submit, handler: recorder.handler())
        XCTAssertEqual(outcome, .sent)
        XCTAssertEqual(recorder.actions.count, 1)
        XCTAssertEqual(recorder.actions[0].name, "book")
        XCTAssertEqual(GenuiActText.text(for: recorder.actions[0]), "[genui-action] book\nanswers.size: M\nanswers.extras: [\"Breakfast\",\"Late checkout\"]\nfields.guest: Ada Lovelace\nfields.notes: \"line1\\nline2\"\ntotal: 2\nanswered: 2")
        XCTAssertEqual(recorder.actions[0].origin?.blockKey, "block")
        XCTAssertEqual(recorder.actions[0].origin?.nodePath, "8")
    }

    private func checkbox(_ node: GenuiNode) -> GenuiCheckbox {
        if case .checkbox(let checkbox) = node.body { return checkbox }
        return GenuiCheckbox(label: "")
    }

    func testSubmitReadyNeedsAnswersAndHandler() throws {
        let raw = #"{"items":[{"type":"input","id":"name"},{"type":"submit","label":"Send","action":"send","groups":["name"]}]}"#
        let (controller, spec) = try controller(raw)
        guard case .submit(let submit) = spec.items[1].body else { return XCTFail("submit") }
        XCTAssertFalse(controller.submitResolution(for: submit).ready)
        controller.setField(id: "name", value: "Ada")
        XCTAssertTrue(controller.submitResolution(for: submit, handlerAvailable: true).ready)
        XCTAssertFalse(controller.submitResolution(for: submit, handlerAvailable: false).ready)
        // Blank is not answered.
        controller.setField(id: "name", value: "   ")
        XCTAssertFalse(controller.submitResolution(for: submit).ready)
    }

    func testLocalGradingRadioOnly() async throws {
        let raw = #"""
        {"items":[
          {"type":"radio","group":"q1","label":"2 + 2?","options":["3","4"],"answer":1,"explanation":"Two and two make four."},
          {"type":"radio","group":"q2","label":"Capital of France?","options":["Paris","Rome"],"answer":"Paris"},
          {"type":"submit","label":"Check","action":"grade","resetAction":"grade_reset"}
        ]}
        """#
        let (controller, spec) = try controller(raw)
        guard case .submit(let submit) = spec.items[2].body else { return XCTFail("submit") }
        controller.setAnswer(group: "q1", choice: "3")
        controller.setAnswer(group: "q2", choice: "Paris")
        let resolution = controller.submitResolution(for: submit)
        XCTAssertEqual(resolution.total, 2)
        XCTAssertEqual(resolution.answered, 2)
        XCTAssertTrue(resolution.localGradeEligible)
        XCTAssertTrue(resolution.shouldGradeLocally)
        XCTAssertTrue(resolution.ready)

        let recorder = ActionRecorder()
        let outcome = await controller.submitForm(path: "2", node: submit, handler: recorder.handler())
        XCTAssertNil(outcome)
        XCTAssertTrue(recorder.actions.isEmpty, "Local grading sends no message")
        XCTAssertTrue(controller.locked)
        let grading = try XCTUnwrap(controller.gradingResult(for: submit))
        XCTAssertEqual(grading.score, 1)
        XCTAssertEqual(grading.graded, 2)
        XCTAssertEqual(grading.scopeCount, 2)
        XCTAssertEqual(grading.items.map(\.isCorrect), [false, true])
        XCTAssertEqual(grading.items[0].yourAnswer, "3")
        XCTAssertEqual(grading.items[0].correctAnswer, "4")
        XCTAssertEqual(grading.items[0].explanation, "Two and two make four.")
        XCTAssertNil(grading.items[1].explanation)

        // Start over: state clears, the round bumps, resetAction sends one message.
        let resetOutcome = await controller.resetSubmit(path: "2", node: submit, handler: recorder.handler())
        XCTAssertEqual(resetOutcome, .sent)
        XCTAssertFalse(controller.locked)
        XCTAssertTrue(controller.answers.isEmpty)
        XCTAssertEqual(controller.round, 1)
        XCTAssertEqual(recorder.actions.last?.name, "grade_reset")
        XCTAssertEqual(GenuiActText.text(for: try XCTUnwrap(recorder.actions.last)), "[genui-action] grade_reset\ngroups: [\"q1\",\"q2\"]")
    }

    func testOutOfScopePreventsLocalGrading() async throws {
        let raw = #"""
        {"items":[
          {"type":"radio","group":"q1","label":"2 + 2?","options":["3","4"],"answer":1},
          {"type":"input","id":"note","label":"Note"},
          {"type":"submit","label":"Check","action":"grade","groups":["q1"]}
        ]}
        """#
        let (controller, spec) = try controller(raw)
        guard case .submit(let submit) = spec.items[2].body else { return XCTFail("submit") }
        controller.setAnswer(group: "q1", choice: "4")
        controller.setField(id: "note", value: "hello")
        let resolution = controller.submitResolution(for: submit)
        XCTAssertTrue(resolution.localGradeEligible)
        XCTAssertTrue(resolution.hasOutOfScopePayload)
        XCTAssertFalse(resolution.shouldGradeLocally)
        XCTAssertTrue(resolution.ready)
        let recorder = ActionRecorder()
        let outcome = await controller.submitForm(path: "2", node: submit, handler: recorder.handler())
        XCTAssertEqual(outcome, .sent)
        XCTAssertEqual(recorder.actions.count, 1)
        XCTAssertEqual(GenuiActText.text(for: recorder.actions[0]), "[genui-action] grade\nanswers.q1: 4\nfields.note: hello\ntotal: 1\nanswered: 1")
        XCTAssertFalse(controller.locked)
    }

    func testUnknownGroupDisablesSubmit() throws {
        let raw = #"{"items":[{"type":"input","id":"name"},{"type":"submit","label":"Send","action":"go","groups":["name","map-pin"]}]}"#
        let (controller, spec) = try controller(raw)
        guard case .submit(let submit) = spec.items[1].body else { return XCTFail("submit") }
        controller.setField(id: "name", value: "Ada")
        let resolution = controller.submitResolution(for: submit)
        XCTAssertTrue(resolution.hasUnknownMember)
        XCTAssertEqual(resolution.unknownGroups, ["map-pin"])
        XCTAssertEqual(resolution.total, 2)
        XCTAssertEqual(resolution.answered, 1)
        XCTAssertFalse(resolution.ready)
    }

    func testHiddenFieldsLeaveSubmit() throws {
        let raw = #"""
        {"items":[
          {"type":"select","id":"env","options":["dev","prod"]},
          {"type":"input","id":"host","label":"Host","when":{"field":"env","op":"eq","value":"prod"}},
          {"type":"submit","label":"Send","action":"go","groups":["host"]}
        ]}
        """#
        let (controller, spec) = try controller(raw)
        guard case .submit(let submit) = spec.items[2].body else { return XCTFail("submit") }
        controller.setField(id: "host", value: "example.com")
        controller.setField(id: "env", value: "dev")
        XCTAssertTrue(controller.hiddenKeys.contains("host"))
        XCTAssertTrue(controller.hiddenKeys.contains("env") == false)
        let resolution = controller.submitResolution(for: submit)
        XCTAssertEqual(resolution.total, 0)
        XCTAssertFalse(resolution.ready, "answered 0 and nothing required: ready needs a scope")
        XCTAssertEqual(GenuiActText.text(name: "go", payload: controller.submitPayload(for: submit)), "[genui-action] go\nfields.env: dev\ntotal: 0\nanswered: 0")
        controller.setField(id: "env", value: "prod")
        XCTAssertFalse(controller.hiddenKeys.contains("host"))
        let shown = controller.submitResolution(for: submit)
        XCTAssertEqual(shown.total, 1)
        XCTAssertEqual(shown.answered, 1)
        XCTAssertTrue(shown.ready)
        XCTAssertEqual(GenuiActText.text(name: "go", payload: controller.submitPayload(for: submit)), "[genui-action] go\nfields.env: prod\nfields.host: example.com\ntotal: 1\nanswered: 1")
    }

    func testButtonPressAndFailureRetry() async throws {
        let raw = #"{"items":[{"type":"button","label":"Approve","action":"approve"},{"type":"button","label":"Broken","action":"bad\nname"},{"type":"button","label":"No action"}]}"#
        let (controller, spec) = try controller(raw)
        guard case .button(let approve) = spec.items[0].body,
              case .button(let broken) = spec.items[1].body,
              case .button(let inert) = spec.items[2].body else { return XCTFail("buttons") }
        let recorder = ActionRecorder()
        recorder.nextOutcome = .failed("Network is off")
        let first = await controller.pressButton(approve, path: "0", handler: recorder.handler())
        XCTAssertEqual(first, .failed("Network is off"))
        XCTAssertEqual(controller.failure, "Network is off")
        XCTAssertNotNil(controller.failedAction)
        let failedID = try XCTUnwrap(controller.failedAction?.id)
        XCTAssertEqual(recorder.actions.count, 1)
        XCTAssertEqual(GenuiActText.text(for: recorder.actions[0]), "[genui-action] approve\nlabel: Approve")
        XCTAssertEqual(recorder.actions[0].origin?.nodePath, "0")

        // Retry re-sends the same action, same id; a sent outcome clears the failure.
        recorder.nextOutcome = .sent
        let retried = await controller.retry(handler: recorder.handler())
        XCTAssertEqual(retried, .sent)
        XCTAssertEqual(recorder.actions.count, 2)
        XCTAssertEqual(recorder.actions[1].id, failedID)
        XCTAssertNil(controller.failure)
        XCTAssertNil(controller.failedAction)

        // Invalid action and missing action never press.
        let recorder2 = ActionRecorder()
        let brokenOutcome = await controller.pressButton(broken, path: "1", handler: recorder2.handler())
        XCTAssertNil(brokenOutcome)
        let inertOutcome = await controller.pressButton(inert, path: "2", handler: recorder2.handler())
        XCTAssertNil(inertOutcome)
        let noHandler = await controller.pressButton(approve, path: "0", handler: nil)
        XCTAssertNil(noHandler)
        XCTAssertTrue(recorder2.actions.isEmpty)
    }

    func testInFlightLockDropsSecondPress() async throws {
        let raw = #"{"items":[{"type":"button","label":"Go","action":"go"}]}"#
        let (controller, spec) = try controller(raw)
        guard case .button(let button) = spec.items[0].body else { return XCTFail("button") }
        let recorder = ActionRecorder()
        recorder.delay = .milliseconds(120)
        let handler = recorder.handler()
        let first = Task { await controller.pressButton(button, path: "0", handler: handler) }
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertTrue(controller.isSending)
        let second = await controller.pressButton(button, path: "0", handler: handler)
        XCTAssertNil(second, "A second press while in flight makes no action")
        let firstOutcome = await first.value
        XCTAssertEqual(firstOutcome, .sent)
        XCTAssertFalse(controller.isSending)
        XCTAssertEqual(recorder.actions.count, 1)
    }

    func testChoicesLocalAndPaperModes() async throws {
        let raw = #"""
        {"items":[
          {"type":"choices","title":"Pick","items":[{"label":"A"},{"label":"B"},{"label":"C","disabled":true}],"submit":"Send","action":"choose","mode":"multi","max":2},
          {"type":"choices","group":"paper","title":"Exam","items":[{"label":"X"},{"label":"Y"}],"submit":"Ignored","action":"choose","mode":"multi"}
        ]}
        """#
        let (controller, spec) = try controller(raw)
        guard case .choices(let local) = spec.items[0].body, case .choices(let paper) = spec.items[1].body else { return XCTFail("choices") }
        XCTAssertEqual(local.resolvedMax, 2)
        controller.toggleChoice(path: "0", node: local, label: "A")
        controller.toggleChoice(path: "0", node: local, label: "B")
        controller.toggleChoice(path: "0", node: local, label: "C") // disabled
        XCTAssertEqual(controller.choicesSelection(path: "0", node: local), ["A", "B"])
        controller.toggleChoice(path: "0", node: local, label: "A")
        XCTAssertEqual(controller.choicesSelection(path: "0", node: local), ["B"])

        let recorder = ActionRecorder()
        let outcome = await controller.submitChoices(path: "0", node: local, handler: recorder.handler())
        XCTAssertEqual(outcome, .sent)
        XCTAssertEqual(GenuiActText.text(for: recorder.actions[0]), "[genui-action] choose\nquestion: Pick\nselected: [\"B\"]\nmode: multi")
        XCTAssertTrue(controller.isChoicesSent(path: "0"))
        controller.toggleChoice(path: "0", node: local, label: "A")
        XCTAssertFalse(controller.isChoicesSent(path: "0"), "Changing the selection clears the sent line")

        // A choices without an action is local only: never sends.
        let localOnly = try decode(#"{"items":[{"type":"choices","items":[{"label":"A"}],"submit":"Send"}]}"#)
        guard case .choices(let noAction) = localOnly.items[0].body else { return XCTFail("choices") }
        let (c2, _) = try self.controller(#"{"items":[{"type":"choices","items":[{"label":"A"}],"submit":"Send"}]}"#)
        c2.toggleChoice(path: "0", node: noAction, label: "A")
        let localOnlyOutcome = await c2.submitChoices(path: "0", node: noAction, handler: recorder.handler())
        XCTAssertNil(localOnlyOutcome)

        // Paper mode records the answer (single even when mode is multi) and has no own submit.
        controller.toggleChoice(path: "1", node: paper, label: "X")
        XCTAssertEqual(controller.answers["paper"], "X")
        controller.toggleChoice(path: "1", node: paper, label: "Y")
        XCTAssertEqual(controller.answers["paper"], "Y")
        let paperOutcome = await controller.submitChoices(path: "1", node: paper, handler: recorder.handler())
        XCTAssertNil(paperOutcome)
    }

    func testRadioAndCheckboxLocalState() throws {
        let raw = #"""
        {"items":[
          {"type":"radio","group":"size","options":["S","M","L"],"selected":0},
          {"type":"radio","options":["One","Two"],"selected":1},
          {"type":"checkbox","group":"extras","label":"Breakfast","checked":true},
          {"type":"checkbox","label":"Standalone","checked":true}
        ]}
        """#
        let (controller, spec) = try controller(raw)
        guard case .radio(let grouped) = spec.items[0].body, case .radio(let single) = spec.items[1].body,
              case .checkbox(let groupedBox) = spec.items[2].body, case .checkbox(let plainBox) = spec.items[3].body else {
            return XCTFail("controls")
        }
        XCTAssertEqual(controller.answers["size"], "S")
        XCTAssertEqual(controller.radioIndex(path: "0", node: grouped), 0)
        controller.selectRadio(path: "0", node: grouped, index: 2)
        XCTAssertEqual(controller.answers["size"], "L")
        XCTAssertEqual(controller.radioIndex(path: "0", node: grouped), 2)

        XCTAssertEqual(controller.radioIndex(path: "1", node: single), 1)
        controller.selectRadio(path: "1", node: single, index: 0)
        XCTAssertEqual(controller.radioIndex(path: "1", node: single), 0)
        XCTAssertNil(controller.answers["single"])

        XCTAssertTrue(controller.isChecked(path: "2", node: groupedBox))
        controller.toggleCheckbox(path: "2", node: groupedBox, checked: false)
        XCTAssertFalse(controller.isChecked(path: "2", node: groupedBox))
        XCTAssertEqual(controller.rawMultiAnswers["extras"], [])

        XCTAssertTrue(controller.isChecked(path: "3", node: plainBox))
        controller.toggleCheckbox(path: "3", node: plainBox, checked: false)
        XCTAssertFalse(controller.isChecked(path: "3", node: plainBox))

        // A locked paper ignores grouped choices but still allows local controls.
        controller.setLocked(true)
        controller.toggleCheckbox(path: "2", node: groupedBox, checked: true)
        XCTAssertFalse(controller.isChecked(path: "2", node: groupedBox))
        controller.toggleCheckbox(path: "3", node: plainBox, checked: true)
        XCTAssertTrue(controller.isChecked(path: "3", node: plainBox))
    }

    func testDatePickerDrafts() throws {
        let raw = #"""
        {"items":[
          {"type":"date-picker","id":"day","min":"2026-01-01","max":"2026-12-31"},
          {"type":"date-picker","id":"span","mode":"range","value":"2026-10-12/2026-10-18"}
        ]}
        """#
        let (controller, spec) = try controller(raw)
        guard case .datePicker(let day) = spec.items[0].body, case .datePicker(let span) = spec.items[1].body else { return XCTFail("date pickers") }
        controller.setDate(path: "0", node: day, start: "2026-05-05")
        XCTAssertEqual(controller.fields["day"], "2026-05-05")
        XCTAssertNil(controller.dateError(path: "0", node: day))
        controller.setDate(path: "0", node: day, start: "2027-01-01")
        XCTAssertEqual(controller.fields["day"], "")
        XCTAssertEqual(controller.dateError(path: "0", node: day), .invalidDate)

        XCTAssertEqual(controller.fields["span"], "2026-10-12/2026-10-18")
        controller.setDate(path: "1", node: span, start: "2026-10-20", end: "2026-10-18")
        XCTAssertEqual(controller.fields["span"], "")
        XCTAssertEqual(controller.dateError(path: "1", node: span), .invalidRange)
        controller.setDate(path: "1", node: span, start: "2026-10-12", end: "2026-10-14")
        XCTAssertEqual(controller.fields["span"], "2026-10-12/2026-10-14")
        XCTAssertNil(controller.dateError(path: "1", node: span))
        controller.setDate(path: "1", node: span, start: "2026-10-12", end: "")
        XCTAssertEqual(controller.fields["span"], "")
        XCTAssertNil(controller.dateError(path: "1", node: span))
    }

    func testSliderDebounceAndSeparateIDs() async throws {
        let raw = #"""
        {"items":[
          {"type":"slider","id":"budget","label":"Budget","min":0,"max":1000,"step":50,"value":400,"action":"save"},
          {"type":"slider","id":"nights","label":"Nights","min":1,"max":14,"value":3,"action":"save"}
        ]}
        """#
        // A long delay plus an explicit flush keeps the trailing-debounce assertion off the wall clock.
        let (controller, spec) = try controller(raw, debounce: .seconds(30))
        guard case .slider(let budget) = spec.items[0].body, case .slider(let nights) = spec.items[1].body else { return XCTFail("sliders") }
        XCTAssertEqual(controller.fields["budget"], "400")
        XCTAssertEqual(controller.fields["nights"], "3")

        let recorder = ActionRecorder()
        let handler = recorder.handler()
        controller.sliderChanged(path: "0", node: budget, value: 450)
        controller.sliderChanged(path: "0", node: budget, value: 500)
        controller.sliderReleased(path: "0", node: budget, handler: handler)
        // A further release before the deadline replaces the pending value (trailing debounce).
        controller.sliderChanged(path: "0", node: budget, value: 550)
        controller.sliderReleased(path: "0", node: budget, handler: handler)
        // Another slider sharing the action name does not displace this one.
        controller.sliderChanged(path: "1", node: nights, value: 5)
        controller.sliderReleased(path: "1", node: nights, handler: handler)
        XCTAssertTrue(recorder.actions.isEmpty, "Nothing fires before the debounce elapses")
        await controller.flushPendingDebouncedActions()
        XCTAssertEqual(recorder.actions.count, 2, "\(recorder.actions.map(\.name))")
        XCTAssertEqual(recorder.actions.map { GenuiActText.text(for: $0) }, [
            "[genui-action] save\nvalue: 550\nid: budget",
            "[genui-action] save\nvalue: 5\nid: nights",
        ])
        XCTAssertEqual(controller.fields["budget"], "550")
        XCTAssertEqual(controller.fields["nights"], "5")
    }

    func testSliderDebounceFiresAfterItsDelay() async throws {
        let raw = #"""
        {"items":[{"type":"slider","id":"budget","label":"Budget","min":0,"max":1000,"step":50,"value":400,"action":"save"}]}
        """#
        let (controller, spec) = try controller(raw, debounce: .milliseconds(30))
        guard case .slider(let budget) = spec.items[0].body else { return XCTFail("slider") }
        let recorder = ActionRecorder()
        controller.sliderChanged(path: "0", node: budget, value: 450)
        controller.sliderReleased(path: "0", node: budget, handler: recorder.handler())
        XCTAssertTrue(recorder.actions.isEmpty, "The driver cannot run before this task suspends")
        let deadline = ContinuousClock().now.advanced(by: .seconds(2))
        while recorder.actions.isEmpty, ContinuousClock().now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(recorder.actions.count, 1)
        XCTAssertEqual(GenuiActText.text(for: try XCTUnwrap(recorder.actions.first)), "[genui-action] save\nvalue: 450\nid: budget")
        controller.cancelPendingActions()
    }

    func testComputedEvaluationAndTemplates() throws {
        // Golden values from the plugin's computed.ts (run with Node 26).
        let raw = #"""
        {"items":[
          {"type":"input","id":"price","label":"Price","inputType":"number","value":"12.5"},
          {"type":"input","id":"qty","label":"Qty","inputType":"number","value":"3"},
          {"type":"input","id":"tax","label":"Tax","inputType":"number"},
          {"type":"slider","id":"rate","label":"Rate","min":0,"max":30,"value":10},
          {"type":"select","id":"plan","label":"Plan","options":["basic","pro"],"selected":1},
          {"type":"input","id":"secret","label":"Password","inputType":"password","value":"hunter2"},
          {"type":"text","content":"Subtotal: {{subtotal}}"}
        ],
        "computed":[
          {"id":"subtotal","expr":"price * qty","format":{"style":"currency","currency":"USD","locale":"en-US"}},
          {"id":"total","expr":"subtotal * (1 + tax / 100)","format":{"style":"currency","currency":"USD","locale":"en-US"}},
          {"id":"share","expr":"subtotal / (price * 3)","format":{"style":"percent","locale":"en-US","maximumFractionDigits":1}}
        ]}
        """#
        let spec = try decode(raw)
        XCTAssertEqual(spec.computed.map(\.id), ["subtotal", "total", "share"])
        let evaluation = GenuiComputedEvaluator.evaluate(spec: spec, fields: [:])
        XCTAssertEqual(evaluation.values["subtotal"] ?? 0, 37.5, accuracy: 1e-9)
        XCTAssertEqual(evaluation.formatted["subtotal"], "$37.50")
        XCTAssertEqual(evaluation.formatted["share"], "100%")
        XCTAssertNil(evaluation.values["total"])
        XCTAssertEqual(evaluation.errors["total"], "字段 tax 需要有效数值")

        let filled = GenuiComputedEvaluator.evaluate(spec: spec, fields: ["price": "10", "tax": "10"])
        XCTAssertEqual(filled.values["subtotal"] ?? 0, 30, accuracy: 1e-9)
        XCTAssertEqual(filled.values["total"] ?? 0, 33, accuracy: 1e-9)
        XCTAssertEqual(filled.formatted["total"], "$33.00")
        XCTAssertEqual(filled.formatted["share"], "100%")
        XCTAssertTrue(filled.errors.isEmpty)

        // Price is a numeric input: the controller computes from its field text and re-resolves its templates.
        let controller = GenuiInteractionController(key: "computed", spec: spec)
        XCTAssertEqual(controller.computedEvaluation.formatted["subtotal"], "$37.50")
        controller.setField(id: "tax", value: "10")
        XCTAssertEqual(controller.computedEvaluation.formatted["total"], "$41.25")
        let resolved = controller.resolvedSpec
        guard case .text(let text) = resolved.items[6].body else { return XCTFail("text") }
        XCTAssertEqual(text.content, "Subtotal: $37.50")
        // Invalid numeric text keeps the last valid number for computed fields.
        controller.setField(id: "price", value: "abc")
        XCTAssertEqual(controller.computedEvaluation.formatted["subtotal"], "$37.50")
        controller.setField(id: "price", value: "10")
        controller.setField(id: "qty", value: "2")
        XCTAssertEqual(controller.computedEvaluation.formatted["subtotal"], "$20.00")
        guard case .text(let updated) = controller.resolvedSpec.items[6].body else { return XCTFail("text") }
        XCTAssertEqual(updated.content, "Subtotal: $20.00")
    }

    func testComputedCheckboxLabelReachesSubmitPayload() throws {
        let raw = #"""
        {"items":[
          {"type":"input","id":"price","inputType":"number","value":"10"},
          {"type":"checkbox","group":"extras","label":"Plan {{total}}","checked":true},
          {"type":"submit","label":"Send","action":"go","groups":["extras"]}
        ],
        "computed":[{"id":"total","expr":"price * 2","format":{"style":"currency","currency":"USD","locale":"en-US"}}]}
        """#
        let spec = try decode(raw)
        let controller = GenuiInteractionController(key: "computed-checkbox", spec: spec)
        guard case .submit(let submit) = spec.items[2].body else { return XCTFail("submit") }
        let resolved = controller.resolvedSpec
        guard case .checkbox(let resolvedBox) = resolved.items[1].body else { return XCTFail("checkbox") }
        XCTAssertEqual(resolvedBox.label, "Plan $20.00")
        XCTAssertEqual(resolvedBox.value, "Plan {{total}}")
        XCTAssertTrue(controller.isChecked(path: "1", node: resolvedBox))
        let payload = controller.submitPayload(for: submit)
        XCTAssertEqual(GenuiActText.text(name: "go", payload: payload), "[genui-action] go\nanswers.extras: [\"Plan $20.00\"]\nfields.price: 10\ntotal: 1\nanswered: 1")
    }

    func testComputedErrorsAndResolutionRules() throws {
        let badSpec = GenuiSpec(title: nil, gap: nil, panel: false, items: [], computed: [
            GenuiComputed(id: "div", expr: "a / b"),
            GenuiComputed(id: "inner", expr: "outer + 1"),
            GenuiComputed(id: "outer", expr: "missing + 1"),
            GenuiComputed(id: "cyc1", expr: "cyc2 + 1"),
            GenuiComputed(id: "cyc2", expr: "cyc1 + 1"),
            GenuiComputed(id: "badid", expr: "a +"),
            GenuiComputed(id: "a", expr: "a + 1"),
            GenuiComputed(id: "prec", expr: "2 + 3 * 4 ^ 2"),
            GenuiComputed(id: "fn", expr: "sqrt(16) + min(a, 3) + pi"),
            GenuiComputed(id: "pct", expr: "b", format: GenuiComputedFormat(locale: "en-US", style: .percent)),
        ], rawNodes: nil)
        let parsed = try decode(#"{"items":[{"type":"input","id":"a","inputType":"number"},{"type":"input","id":"b","inputType":"number"}]}"#)
        var spec = badSpec
        spec.items = parsed.items
        let evaluation = GenuiComputedEvaluator.evaluate(spec: spec, fields: ["a": "8", "b": "0"])
        XCTAssertEqual(evaluation.values["prec"] ?? 0, 50, accuracy: 1e-9)
        XCTAssertEqual(evaluation.formatted["pct"], "0%")
        XCTAssertNotNil(evaluation.errors["a"])
        XCTAssertNotNil(evaluation.errors["outer"])
        XCTAssertNotNil(evaluation.errors["badid"])
        XCTAssertNotNil(evaluation.errors["div"])
        XCTAssertNotNil(evaluation.errors["inner"])
        XCTAssertNotNil(evaluation.errors["cyc1"])
        XCTAssertNotNil(evaluation.errors["cyc2"])
        XCTAssertNotNil(evaluation.errors["fn"])

        // Safe-math parsing and decimal literals.
        XCTAssertEqual(GenuiSafeMath.parseDecimal("1."), 1)
        XCTAssertEqual(GenuiSafeMath.parseDecimal(".5"), 0.5)
        XCTAssertEqual(GenuiSafeMath.parseDecimal("1e3"), 1000)
        XCTAssertEqual(GenuiSafeMath.parseDecimal("-2.5E-1"), -0.25)
        XCTAssertNil(GenuiSafeMath.parseDecimal("0x10"))
        XCTAssertNil(GenuiSafeMath.parseDecimal("Infinity"))
        XCTAssertNil(GenuiSafeMath.parseDecimal(""))
        XCTAssertNil(GenuiSafeMath.compile("constructor", vars: [:]))
        XCTAssertNil(GenuiSafeMath.compile("1 +", vars: [:]))
        XCTAssertNil(GenuiSafeMath.compile("unknown(1)", vars: [:]))

        // Template rules: title/stat text and table computed cells resolve; action/href stay untouched.
        let templateRaw = #"""
        {"items":[
          {"type":"input","id":"price","inputType":"number","value":"10"},
          {"type":"text","content":"Total: {{total}}"},
          {"type":"table","columns":["Item","Value"],"rows":[["A",{"$computed":"total"}],["B",{"$computed":"missing"}]]},
          {"type":"button","label":"Pay {{total}}","action":"pay_{{total}}"},
          {"type":"link","label":"{{total}}","href":"https://example.com/{{total}}"},
          {"type":"checkbox","label":"Plan {{total}}","group":"g"}
        ],"computed":[{"id":"total","expr":"price * 2","format":{"style":"currency","currency":"USD","locale":"en-US"}}]}
        """#
        let templateSpec = try decode(templateRaw)
        let templateController = GenuiInteractionController(key: "templates", spec: templateSpec)
        let resolved = templateController.resolvedSpec
        guard case .text(let resolvedText) = resolved.items[1].body,
              case .table(let resolvedTable) = resolved.items[2].body,
              case .button(let resolvedButton) = resolved.items[3].body,
              case .link(let resolvedLink) = resolved.items[4].body,
              case .checkbox(let resolvedCheckbox) = resolved.items[5].body else {
            return XCTFail("Expected resolved nodes")
        }
        XCTAssertEqual(resolvedText.content, "Total: $20.00")
        XCTAssertEqual(resolvedTable.rows[0][1], .computedValue(20, "$20.00"))
        XCTAssertEqual(resolvedTable.rows[1][1], .text("Invalid input"))
        XCTAssertEqual(resolvedButton.label, "Pay $20.00")
        // Action names are validated at decode, so a template in an action is no valid action (never sent).
        XCTAssertNil(resolvedButton.action)
        XCTAssertTrue(resolvedButton.invalidAction)
        XCTAssertEqual(resolvedLink.label, "$20.00")
        XCTAssertEqual(resolvedLink.href, "https://example.com/{{total}}")
        XCTAssertEqual(resolvedCheckbox.label, "Plan $20.00")
        XCTAssertEqual(resolvedCheckbox.value, "Plan {{total}}")
    }
}
