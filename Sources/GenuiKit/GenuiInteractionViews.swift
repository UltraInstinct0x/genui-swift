import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Shared bits

struct GenuiFieldLabel: View {
    @Environment(\.genuiTheme) private var theme
    let text: String

    var body: some View {
        Text(genuiInline(text))
            .font(theme.fonts.font(.footnote).weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

struct GenuiInvalidActionNote: View {
    var body: some View {
        GenuiNote(text: "This control has no valid action.", icon: "exclamationmark.triangle")
    }
}

@MainActor
func genuiCopyToClipboard(_ text: String) -> Bool {
    #if canImport(UIKit)
    UIPasteboard.general.string = text
    return true
    #elseif canImport(AppKit)
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    return pasteboard.setString(text, forType: .string)
    #else
    return false
    #endif
}

extension View {
    @ViewBuilder func genuiKeyboard(_ type: GenuiInput.InputType?) -> some View {
        #if canImport(UIKit)
        switch type {
        case .email: keyboardType(.emailAddress)
        case .number: keyboardType(.decimalPad)
        default: self
        }
        #else
        self
        #endif
    }
}

// MARK: - Button

struct GenuiButtonView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    @Environment(\.genuiAction) private var handler
    let node: GenuiButton
    var path = ""

    private var interactive: Bool {
        node.action != nil && !node.invalidAction && handler != nil && controller != nil && controller?.isSending != true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                Task { await controller?.pressButton(node, path: path, handler: handler) }
            } label: {
                HStack(spacing: 6) {
                    if let icon = node.icon, !icon.isEmpty { Text(icon) }
                    Text(genuiInline(node.label))
                        .font(theme.fonts.font(node.small ? .subheadline : .callout).weight(.semibold))
                }
                .foregroundStyle(foreground)
                .padding(.horizontal, node.small ? 10 : 14)
                .padding(.vertical, node.small ? 6 : 9)
                .frame(maxWidth: node.full ? .infinity : nil)
                .background(background, in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 2)))
                .overlay(
                    RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 2))
                        .strokeBorder(node.tone == .ghost || node.tone == nil ? theme.border : Color.clear, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(!interactive)
            .opacity(interactive ? 1 : 0.45)
            .accessibilityLabel(node.label)
            if node.invalidAction { GenuiInvalidActionNote() }
        }
    }

    private var background: Color {
        switch node.tone {
        case .primary: return theme.accent
        case .danger: return theme.danger
        case .success: return theme.success
        case .ghost: return .clear
        case nil: return theme.surface
        }
    }

    private var foreground: Color {
        switch node.tone {
        case .primary, .danger, .success: return .white
        case .ghost, nil: return .primary
        }
    }
}

// MARK: - Choices

struct GenuiChoicesView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    @Environment(\.genuiAction) private var handler
    let node: GenuiChoices
    var path = ""

    var body: some View {
        let selected = controller?.choicesSelection(path: path, node: node) ?? []
        let locked = node.isPaper && controller?.locked == true
        let localOnly = !node.isPaper && node.action == nil
        let single = node.isSingle
        VStack(alignment: .leading, spacing: 8) {
            Text(genuiInline(node.title ?? "Pick one"))
                .font(theme.fonts.font(.callout).weight(.semibold))
            if let prompt = node.prompt, !prompt.isEmpty {
                Text(genuiInline(prompt))
                    .font(theme.fonts.font(.subheadline))
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(node.items.enumerated()), id: \.offset) { _, item in
                    let active = selected.contains(item.label)
                    let unavailable = item.disabled || locked
                    Button {
                        controller?.toggleChoice(path: path, node: node, label: item.label)
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: symbol(active: active, single: single))
                                .foregroundStyle(active ? theme.accent : Color.secondary)
                                .font(theme.fonts.font(.callout))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(genuiInline(item.label))
                                        .font(theme.fonts.font(.callout).weight(.medium))
                                    if item.recommended {
                                        GenuiBadgeChip(label: "Recommended", tone: .accent)
                                    }
                                    if unavailable {
                                        GenuiBadgeChip(label: "Unavailable", tone: .warn)
                                    }
                                }
                                if let detail = unavailable ? (item.reason ?? item.hint) : item.hint, !detail.isEmpty {
                                    Text(genuiInline(detail))
                                        .font(theme.fonts.font(.footnote))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 4)
                            if let meta = item.meta, !meta.isEmpty {
                                Text(genuiInline(meta))
                                    .font(theme.fonts.font(.footnote).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(active ? theme.accent.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)))
                        .overlay(RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)).strokeBorder(active ? theme.accent.opacity(0.45) : theme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(unavailable)
                    .opacity(unavailable ? 0.55 : 1)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            footer(selected: selected, localOnly: localOnly, single: single, locked: locked)
            if node.invalidAction { GenuiInvalidActionNote() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func symbol(active: Bool, single: Bool) -> String {
        if single { return active ? "largecircle.fill.circle" : "circle" }
        return active ? "checkmark.square.fill" : "square"
    }

    @ViewBuilder private func footer(selected: [String], localOnly: Bool, single: Bool, locked: Bool) -> some View {
        let sent = controller?.isChoicesSent(path: path) == true && node.action != nil
        let hint: String = if single {
            "Pick one option."
        } else if let max = node.max {
            "Pick up to \(max)."
        } else {
            "Pick any that apply."
        }
        VStack(alignment: .leading, spacing: 4) {
            if !node.isPaper, let submit = node.submit, !submit.isEmpty {
                Button {
                    Task { await controller?.submitChoices(path: path, node: node, handler: handler) }
                } label: {
                    Text(submit)
                        .font(theme.fonts.font(.callout).weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(localOnly || selected.isEmpty ? theme.accent.opacity(0.4) : theme.accent, in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 2)))
                }
                .buttonStyle(.plain)
                .disabled(selected.isEmpty || localOnly || handler == nil || controller?.isSending == true)
            }
            let status: String = if sent {
                node.action == nil ? "Kept locally · nothing was sent" : "Sent · you can still change it"
            } else if node.isPaper {
                hint
            } else if selected.isEmpty {
                hint
            } else {
                "\(selected.count) selected · \(hint)"
            }
            Text(status)
                .font(theme.fonts.font(.footnote))
                .foregroundStyle(.secondary)
                .accessibilityLabel(status)
            if localOnly {
                GenuiNote(text: "This card cannot send your selection to the model", icon: "exclamationmark.triangle")
            }
            if locked { GenuiNote(text: "Graded · start over to answer again", icon: "lock") }
        }
    }
}

// MARK: - Input / textarea / editor

struct GenuiInputView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiInput
    var path = ""
    @State private var localText: String

    init(node: GenuiInput, path: String = "") {
        self.node = node
        self.path = path
        _localText = State(initialValue: node.isColor ? GenuiInteractionController.normalizedColor(node.value) : (node.value ?? ""))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label = node.label, !label.isEmpty { GenuiFieldLabel(text: label) }
            if node.isPassword {
                GenuiNote(text: "Password fields aren't drawn in the app.", icon: "lock")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.wash, in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)))
            } else {
                field
                if node.isNumeric, let message = invalidNumber {
                    GenuiNote(text: message, icon: "exclamationmark.triangle")
                }
            }
            if node.invalidAction { GenuiInvalidActionNote() }
        }
    }

    @ViewBuilder private var field: some View {
        if let id = node.id, let controller {
            TextField(node.placeholder ?? "", text: Binding(
                get: { controller.fieldText(id) ?? node.value ?? "" },
                set: { controller.setField(id: id, value: $0) }
            ))
            .textFieldStyle(.roundedBorder)
            .genuiKeyboard(node.inputType)
        } else {
            TextField(node.placeholder ?? "", text: $localText)
                .textFieldStyle(.roundedBorder)
                .genuiKeyboard(node.inputType)
        }
    }

    private var invalidNumber: String? {
        let value: String
        if let id = node.id, let controller { value = controller.fieldText(id) ?? node.value ?? "" }
        else { value = localText }
        guard node.isNumeric, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, GenuiSafeMath.parseDecimal(value) == nil else { return nil }
        return "Enter a valid decimal number"
    }
}

struct GenuiTextareaView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiTextarea
    var path = ""
    @State private var localText: String

    init(node: GenuiTextarea, path: String = "") {
        self.node = node
        self.path = path
        _localText = State(initialValue: node.value ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label = node.label, !label.isEmpty { GenuiFieldLabel(text: label) }
            field
                .lineLimit(max(1, node.rows ?? 4))
                .textFieldStyle(.roundedBorder)
            if node.invalidAction { GenuiInvalidActionNote() }
        }
    }

    @ViewBuilder private var field: some View {
        if let id = node.id, let controller {
            TextField(node.placeholder ?? "", text: Binding(
                get: { controller.fieldText(id) ?? node.value ?? "" },
                set: { controller.setField(id: id, value: $0) }
            ), axis: .vertical)
        } else {
            TextField(node.placeholder ?? "", text: $localText, axis: .vertical)
        }
    }
}

struct GenuiEditorView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiEditor
    var path = ""
    @State private var edited = false
    @State private var copied = false

    private var value: String {
        controller?.fieldText(node.id) ?? node.value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                GenuiFieldLabel(text: node.label ?? "Draft")
                Text(edited ? "Draft updated" : "Draft ready to edit")
                    .font(theme.fonts.font(.caption))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button {
                    if genuiCopyToClipboard(value) { copied = true }
                } label: {
                    Text(copied ? "✓ Copied" : "Copy")
                        .font(theme.fonts.font(.footnote).weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.accent)
                .accessibilityLabel(copied ? "Copied to clipboard" : "Copy")
            }
            TextField(node.placeholder ?? "", text: Binding(
                get: { value },
                set: { newValue in
                    controller?.setField(id: node.id, value: String(newValue.prefix(GenuiLimits.editorChars)))
                    edited = true
                }
            ), axis: .vertical)
            .lineLimit(max(3, node.rows ?? 8))
            .textFieldStyle(.roundedBorder)
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copied = false }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Select / segmented control

struct GenuiSelectView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiSelect
    var path = ""
    @State private var localSelection: String

    init(node: GenuiSelect, path: String = "") {
        self.node = node
        self.path = path
        let initial: String
        if let selected = node.selected, node.options.indices.contains(selected) { initial = node.options[selected] } else { initial = "" }
        _localSelection = State(initialValue: initial)
    }

    private var selection: String {
        if let id = node.id {
            let stored = controller?.fields[id] ?? ""
            return node.options.contains(stored) ? stored : ""
        }
        return node.options.contains(localSelection) ? localSelection : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label = node.label, !label.isEmpty { GenuiFieldLabel(text: label) }
            Picker(selection: Binding(
                get: { selection },
                set: { newValue in
                    guard !newValue.isEmpty else { return }
                    if let id = node.id {
                        controller?.setField(id: id, value: newValue)
                    } else {
                        localSelection = newValue
                    }
                }
            )) {
                if selection.isEmpty {
                    Text("Choose…").tag("")
                }
                ForEach(Array(node.options.enumerated()), id: \.offset) { _, option in
                    Text(option).tag(option)
                }
            } label: {
                Text(labelOrDefault)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            if node.invalidAction { GenuiInvalidActionNote() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var labelOrDefault: String { node.label ?? "Choose" }
}

struct GenuiSegmentedControlView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiSegmentedControl
    var path = ""
    @State private var localSelection: String

    init(node: GenuiSegmentedControl, path: String = "") {
        self.node = node
        self.path = path
        let initial = node.value.flatMap { node.options.contains($0) ? $0 : nil } ?? ""
        _localSelection = State(initialValue: initial)
    }

    private var selection: String {
        if let id = node.id {
            let stored = controller?.fields[id] ?? ""
            if node.options.contains(stored) { return stored }
            if let value = node.value, node.options.contains(value) { return value }
            return ""
        }
        if node.options.contains(localSelection) { return localSelection }
        if let value = node.value, node.options.contains(value) { return value }
        return ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label = node.label, !label.isEmpty { GenuiFieldLabel(text: label) }
            Picker(selection: Binding(
                get: { selection },
                set: { newValue in
                    guard !newValue.isEmpty else { return }
                    if let id = node.id {
                        controller?.setField(id: id, value: newValue)
                    } else {
                        localSelection = newValue
                    }
                }
            )) {
                ForEach(Array(node.options.enumerated()), id: \.offset) { _, option in
                    Text(option).tag(option)
                }
            } label: {
                Text(node.label ?? "Choose an option")
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            if node.invalidAction { GenuiInvalidActionNote() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Date picker

struct GenuiDatePickerView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiDatePicker
    var path = ""

    private var draft: GenuiDateDraft {
        controller?.dateDraft(path: path, node: node) ?? GenuiDateDraft()
    }

    private var fallback: Date {
        GenuiDatePicker.parse(node.min ?? "") ?? Date()
    }

    private func date(_ iso: String) -> Date {
        GenuiDatePicker.parse(iso) ?? fallback
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GenuiFieldLabel(text: node.label ?? (node.isRange ? "Date range" : "Date"))
            if node.isRange {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("Start date").font(theme.fonts.font(.footnote)).foregroundStyle(.secondary)
                        DatePicker(selection: Binding(
                            get: { date(draft.start) },
                            set: { controller?.setDate(path: path, node: node, start: GenuiDatePicker.iso(from: $0), end: draft.end) }
                        ), displayedComponents: .date) { Text("Start date") }
                        .labelsHidden()
                    }
                    HStack(spacing: 8) {
                        Text("End date").font(theme.fonts.font(.footnote)).foregroundStyle(.secondary)
                        DatePicker(selection: Binding(
                            get: { date(draft.end.isEmpty ? draft.start : draft.end) },
                            set: { controller?.setDate(path: path, node: node, start: draft.start, end: GenuiDatePicker.iso(from: $0)) }
                        ), displayedComponents: .date) { Text("End date") }
                        .labelsHidden()
                    }
                }
            } else {
                DatePicker(selection: Binding(
                    get: { date(draft.start) },
                    set: { controller?.setDate(path: path, node: node, start: GenuiDatePicker.iso(from: $0)) }
                ), displayedComponents: .date) { Text(node.label ?? "Date") }
                .labelsHidden()
            }
            if let error = controller?.dateError(path: path, node: node) {
                GenuiNote(text: error == .invalidRange ? "End date must be on or after the start date." : "Date must be within the available range.", icon: "exclamationmark.triangle")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Slider

struct GenuiSliderView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    @Environment(\.genuiAction) private var handler
    let node: GenuiSlider
    var path = ""
    @State private var localValue: Double = 0

    private var value: Double {
        controller?.sliderValue(path: path, node: node) ?? localValue
    }

    var body: some View {
        let range = node.min...Swift.max(node.min, node.max)
        VStack(alignment: .leading, spacing: 4) {
            if let label = node.label, !label.isEmpty { GenuiFieldLabel(text: label) }
            HStack(spacing: 10) {
                Slider(value: Binding(
                    get: { value },
                    set: { newValue in
                        if let controller {
                            controller.sliderChanged(path: path, node: node, value: newValue)
                        } else {
                            localValue = newValue
                        }
                    }
                ), in: range, step: node.step ?? 1) { editing in
                    if !editing { controller?.sliderReleased(path: path, node: node, handler: handler) }
                }
                .accessibilityLabel(node.label ?? "Slider")
                Text(GenuiActText.normalizedNumber(value))
                    .font(theme.fonts.font(.footnote).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 36, alignment: .trailing)
            }
            if node.invalidAction { GenuiInvalidActionNote() }
        }
        .onAppear { localValue = node.value }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Checkbox / radio

struct GenuiCheckboxView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiCheckbox
    var path = ""

    private var checked: Bool {
        controller?.isChecked(path: path, node: node) ?? node.checked
    }

    private var locked: Bool {
        node.group != nil && controller?.locked == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                controller?.toggleCheckbox(path: path, node: node, checked: !checked)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: checked ? "checkmark.square.fill" : "square")
                        .foregroundStyle(checked ? theme.accent : Color.secondary)
                    Text(genuiInline(node.label))
                        .font(theme.fonts.font(.callout))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(locked)
            .opacity(locked ? 0.55 : 1)
            .accessibilityLabel(node.label)
            .accessibilityValue(checked ? "Checked" : "Not checked")
            if node.group == nil, node.invalidAction { GenuiInvalidActionNote() }
        }
    }
}

struct GenuiRadioView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiRadio
    var path = ""

    private var selection: Int? {
        controller?.radioIndex(path: path, node: node) ?? node.selected
    }

    private var locked: Bool {
        node.group != nil && controller?.locked == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label = node.label, !label.isEmpty { GenuiFieldLabel(text: label) }
            ForEach(Array(node.options.enumerated()), id: \.offset) { index, option in
                let active = selection == index
                Button {
                    controller?.selectRadio(path: path, node: node, index: index)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: active ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(active ? theme.accent : Color.secondary)
                        Text(genuiInline(option))
                            .font(theme.fonts.font(.callout))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(locked)
                .opacity(locked ? 0.55 : 1)
                .accessibilityLabel(option)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            if node.group == nil, node.invalidAction { GenuiInvalidActionNote() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Submit

struct GenuiSubmitView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    @Environment(\.genuiAction) private var handler
    let node: GenuiSubmit
    var path = ""

    var body: some View {
        if let grading = controller?.gradingResult(for: node) {
            gradingView(grading)
        } else {
            submitView
        }
    }

    private var submitView: some View {
        let resolution = controller?.submitResolution(for: node, handlerAvailable: handler != nil) ?? GenuiSubmitResolution()
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Button {
                    Task { await controller?.submitForm(path: path, node: node, handler: handler) }
                } label: {
                    Text(genuiInline(node.label))
                        .font(theme.fonts.font(.callout).weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(resolution.ready && controller?.isSending != true ? theme.accent : theme.accent.opacity(0.4), in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 2)))
                }
                .buttonStyle(.plain)
                .disabled(!resolution.ready || controller?.isSending == true)
                .opacity(resolution.ready ? 1 : 0.6)
                if resolution.total > 0 {
                    Text("\(resolution.answered)/\(resolution.total) answered")
                        .font(theme.fonts.font(.footnote))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("\(resolution.answered) of \(resolution.total) answered")
                }
            }
            if !resolution.unknownGroups.isEmpty {
                GenuiNote(text: "This form waits for a field the app can't draw yet: \(resolution.unknownGroups.joined(separator: ", "))", icon: "lock")
            }
            if node.invalidAction { GenuiInvalidActionNote() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func gradingView(_ grading: GenuiGradingResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(grading.score) / \(grading.graded)")
                    .font(theme.fonts.font(.title3).weight(.semibold).monospacedDigit())
                Text(grading.graded < grading.scopeCount ? "Score (\(grading.scopeCount - grading.graded) unanswered, not scored)" : "Score")
                    .font(theme.fonts.font(.footnote))
                    .foregroundStyle(.secondary)
            }
            ForEach(grading.items, id: \.key) { item in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(genuiInline(item.label))
                            .font(theme.fonts.font(.callout).weight(.medium))
                        if let isCorrect = item.isCorrect {
                            Image(systemName: isCorrect ? "checkmark" : "xmark")
                                .foregroundStyle(isCorrect ? theme.success : theme.danger)
                                .font(theme.fonts.font(.footnote).weight(.bold))
                        }
                    }
                    Text("Your answer: \(item.yourAnswer)")
                        .font(theme.fonts.font(.footnote))
                        .foregroundStyle(.secondary)
                    if let correct = item.correctAnswer, item.isCorrect == false {
                        Text(" Correct answer: \(correct)")
                            .font(theme.fonts.font(.footnote))
                            .foregroundStyle(theme.success)
                    }
                    if let explanation = item.explanation, !explanation.isEmpty {
                        Text(genuiInline(explanation))
                            .font(theme.fonts.font(.footnote))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.wash, in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)))
            }
            Button {
                Task { await controller?.resetSubmit(path: path, node: node, handler: handler) }
            } label: {
                Text("Start over")
                    .font(theme.fonts.font(.callout).weight(.medium))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .overlay(RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 2)).strokeBorder(theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(controller?.isSending == true)
            .accessibilityLabel("Start over")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
    }
}

// MARK: - Tabs, accordion, popover

struct GenuiTabsView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.genuiController) private var controller
    let node: GenuiTabs
    var depth = 0
    var path = ""
    @State private var active = 0

    private var list: [GenuiTabs.Tab] { Array(node.tabs.prefix(GenuiLimits.tabs)) }
    private var safeActive: Int { list.isEmpty ? 0 : min(max(active, 0), list.count - 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !list.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(list.enumerated()), id: \.offset) { index, tab in
                            let selected = index == safeActive
                            Button {
                                active = index
                            } label: {
                                Text(genuiInline(tab.label))
                                    .font(theme.fonts.font(.footnote).weight(selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? theme.accent : Color.secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(selected ? theme.accent.opacity(0.12) : Color.clear, in: Capsule())
                                    .overlay(Capsule().strokeBorder(selected ? theme.accent.opacity(0.4) : theme.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tab.label)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                if list.indices.contains(safeActive) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(list[safeActive].items.enumerated()), id: \.offset) { childIndex, child in
                            GenuiNodeView(node: child, depth: depth + 1, path: "\(path).tabs[\(safeActive)].items[\(childIndex)]")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GenuiAccordionView: View {
    @Environment(\.genuiTheme) private var theme
    let node: GenuiAccordion
    var depth = 0
    var path = ""
    @State private var open: Int? = 0

    private var items: [GenuiAccordion.Item] { Array(node.items.prefix(GenuiLimits.accordionItems)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let isOpen = open == index
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        open = isOpen ? nil : index
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(genuiInline(item.title))
                                .font(theme.fonts.font(.callout).weight(.semibold))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(theme.fonts.font(.caption).weight(.semibold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(isOpen ? 90 : 0))
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
                    if isOpen {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(item.items.enumerated()), id: \.offset) { childIndex, child in
                                GenuiNodeView(node: child, depth: depth + 1, path: "\(path).items[\(index)].items[\(childIndex)]")
                            }
                        }
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if index < items.count - 1 {
                    Divider().overlay(theme.border)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.wash, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(theme.border, lineWidth: 1))
    }
}

struct GenuiPopoverView: View {
    @Environment(\.genuiTheme) private var theme
    let node: GenuiPopover
    @State private var open = false

    var body: some View {
        Button {
            open.toggle()
        } label: {
            HStack(spacing: 4) {
                Text(genuiInline(node.label))
                    .font(theme.fonts.font(.callout).weight(.medium))
                    .underline()
                Image(systemName: "info.circle")
                    .font(theme.fonts.font(.footnote))
            }
            .foregroundStyle(theme.accent)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if node.trigger == .hover { open = hovering }
        }
        .popover(isPresented: $open) {
            VStack(alignment: .leading, spacing: 8) {
                Text(genuiInline(node.content))
                    .font(theme.fonts.font(.callout))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Close") { open = false }
                        .font(theme.fonts.font(.footnote))
                        .accessibilityLabel("Close details")
                }
            }
            .padding(14)
            .frame(minWidth: 180, maxWidth: 300, alignment: .leading)
            .presentationCompactAdaptation(.popover)
        }
    }
}

// MARK: - Copy, link

struct GenuiCopyView: View {
    @Environment(\.genuiTheme) private var theme
    let node: GenuiCopy
    @State private var copied = false
    @State private var expanded = false

    private var bounded: String { String(String.UnicodeScalarView(node.text.unicodeScalars.prefix(GenuiLimits.maxCopyPreview))) }
    private var lines: Int { max(0, min(GenuiLimits.maxCopyPreviewLines, node.previewLines ?? 0)) }
    private var preview: String {
        if expanded { return bounded }
        return lines > 0 ? GenuiCopy.firstLines(bounded, lines) : ""
    }
    private var visible: Bool { expanded || lines > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    if genuiCopyToClipboard(node.text) { copied = true }
                } label: {
                    Group {
                        if copied {
                            Text("✓ Copied")
                        } else if let label = node.label {
                            Text(genuiInline(label))
                        } else {
                            Text("Copy")
                        }
                    }
                    .font(theme.fonts.font(.footnote).weight(.medium))
                    .foregroundStyle(copied ? theme.success : theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)))
                    .overlay(RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)).strokeBorder(theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copied ? "Copied to clipboard" : (node.label ?? "Copy"))
                if node.expandable {
                    Button {
                        expanded.toggle()
                    } label: {
                        Text(expanded ? "Hide text" : "View text")
                            .font(theme.fonts.font(.footnote).weight(.medium))
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .overlay(RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)).strokeBorder(theme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded ? "Hide text" : "View text")
                }
            }
            if node.expandable, visible {
                Text(preview)
                    .font(theme.fonts.font(.footnote).monospaced())
                    .foregroundStyle(.primary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.wash, in: RoundedRectangle(cornerRadius: max(6, theme.cornerRadius - 3)))
                if preview.unicodeScalars.count < node.text.unicodeScalars.count {
                    Text("Preview truncated. Copy still includes the component’s full text.")
                        .font(theme.fonts.font(.caption))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copied = false }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GenuiLinkView: View {
    @Environment(\.genuiTheme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.genuiOpenLink) private var openLink
    let node: GenuiLink

    var body: some View {
        switch node.target {
        case .external(let href):
            if openLink != nil {
                linkButton { openLink?(node.target) }
            } else {
                linkButton {
                    if let url = URL(string: href) { openURL(url) }
                }
            }
        case .file:
            if openLink != nil {
                linkButton { openLink?(node.target) }
            } else {
                inertText
            }
        case .invalid:
            inertText
        }
    }

    private func linkButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(genuiInline(node.label))
                .font(theme.fonts.font(.callout))
                .foregroundStyle(theme.accent)
                .underline()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(node.label)
        .accessibilityHint("Opens the link")
    }

    private var inertText: some View {
        Text(genuiInline(node.label))
            .font(theme.fonts.font(.callout))
            .foregroundStyle(.secondary)
    }
}
