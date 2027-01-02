import Foundation
import Observation

// MARK: - Small public result types

public struct GenuiDateDraft: Sendable, Equatable {
    public var start: String
    public var end: String

    public init(start: String = "", end: String = "") {
        self.start = start
        self.end = end
    }
}

public enum GenuiDateError: Sendable, Equatable {
    case invalidRange
    case invalidDate
}

public struct GenuiSubmitResolution: Sendable, Equatable {
    public var ready = false
    public var shouldGradeLocally = false
    public var canSendAction = false
    public var answered = 0
    public var total = 0
    public var localGradeEligible = false
    public var hasOutOfScopePayload = false
    public var hasUnknownMember = false
    public var unknownGroups: [String] = []
    public var hidden: Set<String> = []
    public var scope: [GenuiSubmissionRegistry.Member] = []

    public init() {}
}

public struct GenuiGradingItem: Sendable, Equatable {
    public var key: String
    public var label: String
    public var yourAnswer: String
    public var correctAnswer: String?
    public var explanation: String?
    /// Whether the answer is right; nil for a question without a declared answer (shown ungraded).
    public var isCorrect: Bool?
}

public struct GenuiGradingResult: Sendable, Equatable {
    public var score: Int
    public var graded: Int
    public var scopeCount: Int
    public var items: [GenuiGradingItem]
}

// MARK: - Controller

/// One block's interaction state and control model: fields, answers, computed values, submission resolution and
/// action dispatch. Views only call it; tests run it without a view. The plugin's `GenuiBlockInstance` +
/// form control handlers, in one place.
@MainActor
@Observable
public final class GenuiInteractionController {
    public let key: String
    public let spec: GenuiSpec
    /// How long a slider waits after the finger lifts before its action goes (300 ms trailing debounce).
    public var debounceDelay: Duration

    // Stored state (the plugin's answers / multiAnswers / fields / locked / round).
    /// group → chosen label, as recorded (derived `answers` filters choices that are not options).
    public private(set) var rawAnswers: [String: String] = [:]
    /// group → chosen checkbox values (stable raw labels), including an explicit empty array.
    public private(set) var rawMultiAnswers: [String: [String]] = [:]
    /// field id → text as typed or defaulted (name a secret is never stored here).
    public private(set) var rawFields: [String: String] = [:]
    /// The last valid number of a numeric field, for computed fields.
    public private(set) var numericValues: [String: Double] = [:]
    public private(set) var locked = false
    public private(set) var round = 0

    // Local UI state that lives with the block (survives a recycled view, no persistence).
    public private(set) var dateDrafts: [String: GenuiDateDraft] = [:]
    public private(set) var localChoices: [String: [String]] = [:]
    public private(set) var choicesSent: Set<String> = []
    public private(set) var localChecks: [String: Bool] = [:]
    public private(set) var localRadios: [String: Int] = [:]
    public private(set) var localSliders: [String: Double] = [:]

    // Action dispatch state.
    public private(set) var isSending = false
    public private(set) var failure: String?
    public private(set) var failedAction: GenuiAction?

    @ObservationIgnored private let baseRegistry: GenuiSubmissionRegistry
    @ObservationIgnored let info: GenuiFieldInfo
    @ObservationIgnored private var pendingDebounced: [String: PendingDebouncedAction] = [:]
    @ObservationIgnored private var debounceDriver: Task<Void, Never>?
    @ObservationIgnored private var debounceSequence = 0
    @ObservationIgnored private var debounceGeneration = 0
    @ObservationIgnored private var version = 0
    @ObservationIgnored private var resolvedCache: (version: Int, spec: GenuiSpec)?
    @ObservationIgnored private var computedCache: (version: Int, evaluation: GenuiComputedEvaluation)?
    @ObservationIgnored private var registryCache: (version: Int, registry: GenuiSubmissionRegistry)?

    /// The submission members of the block as drawn: computed templates can change a label (not its stable value),
    /// so a block with computed fields reads its registry from the resolved spec, as the web does.
    var registry: GenuiSubmissionRegistry {
        if spec.computed.isEmpty { return baseRegistry }
        if let cached = registryCache, cached.version == version { return cached.registry }
        let resolved = GenuiSubmissionRegistry.analyze(resolvedSpec)
        registryCache = (version, resolved)
        return resolved
    }

    public init(key: String, spec: GenuiSpec, debounceDelay: Duration = .milliseconds(300)) {
        self.key = key
        self.spec = spec
        self.debounceDelay = debounceDelay
        self.baseRegistry = GenuiSubmissionRegistry.analyze(spec)
        self.info = GenuiFieldInfo(spec: spec)
        seedDefaults()
    }

    private func touch() {
        version += 1
    }

    // MARK: Derived state

    /// group → answer label; only registered groups with a choice that is one of their options.
    public var answers: [String: String] {
        var out: [String: String] = [:]
        for (group, choice) in rawAnswers {
            if case .radio(_, _, let options, _, _)? = registry.member(group), options.contains(choice) {
                out[group] = choice
            }
        }
        return out
    }

    /// group → checkbox values; only registered checkbox groups, values that are choices of the group
    /// (an explicit empty array is kept: it tells "the reader cleared this" from "never touched").
    public var multiAnswers: [String: [String]] {
        var out: [String: [String]] = [:]
        for (group, values) in rawMultiAnswers {
            guard case .checkbox(_, let choices)? = registry.member(group) else { continue }
            out[group] = values.filter { value in choices.contains { $0.value == value } }
        }
        return out
    }

    /// The block's fields as the plugin's `fields` memo gives them: declared, never a secret, a date-picker value
    /// that is not a valid date cleared to `""`, a segmented value outside its options back to its default or `""`.
    public var fields: [String: String] {
        var out: [String: String] = [:]
        for (id, raw) in rawFields {
            guard info.declaredSet.contains(id), !info.secret.contains(id) else { continue }
            if let rule = info.datePickers[id], raw != "",
               !GenuiDatePicker.isValidValue(raw, mode: rule.mode, min: rule.min, max: rule.max) {
                out[id] = ""
                continue
            }
            if let options = info.fieldOptions[id], !options.contains(raw) {
                out[id] = info.segmentedDefaults[id] ?? ""
                continue
            }
            out[id] = raw
        }
        return out
    }

    /// Numeric fields whose text is non-blank and not a decimal number: left out of submit, warned in place.
    public var invalidNumericFields: Set<String> {
        var out = Set<String>()
        for (id, value) in fields where info.numeric.contains(id) {
            if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               GenuiSafeMath.parseDecimal(value) == nil {
                out.insert(id)
            }
        }
        return out
    }

    /// The computed fields evaluated from the current state.
    public var computedEvaluation: GenuiComputedEvaluation {
        if let cached = computedCache, cached.version == version { return cached.evaluation }
        guard !spec.computed.isEmpty else { return GenuiComputedEvaluation() }
        var input = fields
        for id in info.numeric where info.declaredSet.contains(id) && !info.secret.contains(id) {
            let text = input[id] ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                input[id] = ""
            } else if GenuiSafeMath.parseDecimal(text) == nil {
                if let last = numericValues[id] { input[id] = GenuiActText.normalizedNumber(last) }
            }
        }
        let evaluation = GenuiComputedEvaluator.evaluate(spec: spec, fields: input)
        computedCache = (version, evaluation)
        return evaluation
    }

    /// The block with `{{id}}` templates and `{$computed: id}` references resolved from the current fields.
    public var resolvedSpec: GenuiSpec {
        guard !spec.computed.isEmpty, let rawNodes = spec.rawNodes else { return spec }
        if let cached = resolvedCache, cached.version == version { return cached.spec }
        let evaluation = computedEvaluation
        let (items, title) = GenuiComputedResolver.resolve(items: rawNodes, title: spec.title, result: evaluation)
        var root: [String: GenuiValue] = ["items": .array(items)]
        if let title { root["title"] = .string(title) }
        var reader = GenuiReader()
        var resolved = spec
        if case .success(let decoded) = reader.spec(.object(root)) {
            resolved.items = decoded.items
            resolved.title = title
        }
        resolvedCache = (version, resolved)
        return resolved
    }

    // MARK: Defaults

    private func seedDefaults() {
        GenuiComputedEvaluator.forEachNode(in: spec.items) { node in
            switch node.body {
            case .input(let input):
                guard let id = input.id, !input.isPassword else { return }
                let initial = input.isColor ? Self.normalizedColor(input.value) : (input.value ?? "")
                if !initial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { seedField(id, initial) }
            case .textarea(let textarea):
                guard let id = textarea.id, let value = textarea.value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                seedField(id, value)
            case .editor(let editor):
                if !editor.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { seedField(editor.id, editor.value) }
            case .select(let select):
                guard let id = select.id, let selected = select.selected, select.options.indices.contains(selected) else { return }
                seedField(id, select.options[selected])
            case .segmentedControl(let control):
                guard let id = control.id, let value = control.value, control.options.contains(value) else { return }
                seedField(id, value)
            case .slider(let slider):
                guard let id = slider.id else { return }
                seedField(id, GenuiActText.normalizedNumber(slider.value))
            case .datePicker(let picker):
                guard let id = picker.id, let value = picker.value, !value.isEmpty,
                      GenuiDatePicker.isValidValue(value, mode: picker.mode ?? .single, min: picker.min, max: picker.max) else { return }
                rawFields[id] = value
                let parts = value.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
                dateDrafts[id] = picker.isRange
                    ? GenuiDateDraft(start: parts.first ?? "", end: parts.count > 1 ? parts[1] : "")
                    : GenuiDateDraft(start: value, end: "")
                touch()
            case .checkbox(let checkbox):
                guard let group = checkbox.group, checkbox.checked else { return }
                setMultiAnswer(group: group, value: checkbox.value, checked: true)
            case .radio(let radio):
                guard let group = radio.group, let selected = radio.selected, radio.options.indices.contains(selected) else { return }
                if rawAnswers[group] == nil { rawAnswers[group] = radio.options[selected]; touch() }
            default:
                break
            }
        }
    }

    /// A default registers like a typed value, without re-checking the walk during init.
    private func seedField(_ id: String, _ value: String) {
        setField(id: id, value: value)
    }

    static func normalizedColor(_ value: String?) -> String {
        let candidate = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.utf16.count == 7, candidate.hasPrefix("#"),
           candidate.dropFirst().allSatisfy({ $0.isHexDigit }) {
            return candidate.lowercased()
        }
        if candidate.utf16.count == 4, candidate.hasPrefix("#"),
           candidate.dropFirst().allSatisfy({ $0.isHexDigit }) {
            return candidate.lowercased()
        }
        return "#000000"
    }

    // MARK: State mutations

    public func setAnswer(group: String, choice: String) {
        if rawAnswers[group] == choice { return }
        rawAnswers[group] = choice
        touch()
    }

    /// Grouped checkbox selection: keep an explicit empty array when the reader clears the last option.
    public func setMultiAnswer(group: String, value: String, checked: Bool) {
        let current = rawMultiAnswers[group] ?? []
        let next = checked
            ? (current.contains(value) ? current : current + [value])
            : current.filter { $0 != value }
        let hadGroup = rawMultiAnswers.keys.contains(group)
        if hadGroup && next.count == current.count && next == current { return }
        rawMultiAnswers[group] = next
        touch()
    }

    /// Store a field's text. Secrets are never stored; clearing stores `""` rather than removing the entry, so a
    /// model default does not come back.
    public func setField(id: String, value: String) {
        guard info.declaredSet.contains(id), !info.secret.contains(id) else { return }
        let clipped = String(value.prefix(GenuiLimits.editorChars))
        if rawFields[id] == clipped { return }
        rawFields[id] = clipped
        if info.numeric.contains(id) {
            let trimmed = clipped.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                numericValues.removeValue(forKey: id)
            } else if let number = GenuiSafeMath.parseDecimal(clipped) {
                numericValues[id] = number
            }
            // An invalid text keeps the last valid number for computed fields, as on the web.
        } else {
            numericValues.removeValue(forKey: id)
        }
        touch()
    }

    public func setLocked(_ value: Bool) {
        if locked == value { return }
        locked = value
        touch()
    }

    /// "Start over" after a local grade: answers gone, unlocked, a new round (local picks reset).
    public func clear() {
        rawAnswers = [:]
        rawMultiAnswers = [:]
        locked = false
        round += 1
        localRadios = [:]
        localChoices = [:]
        choicesSent = []
        touch()
    }

    public func fieldText(_ id: String?) -> String? {
        guard let id else { return nil }
        return rawFields[id]
    }

    // MARK: Choices

    public func choicesSelection(path: String, node: GenuiChoices) -> [String] {
        if let group = node.group { return answers[group].map { [$0] } ?? [] }
        return localChoices[path] ?? []
    }

    public func toggleChoice(path: String, node: GenuiChoices, label: String) {
        guard let item = node.items.first(where: { $0.label == label }), !item.disabled else { return }
        if node.isPaper, let group = node.group {
            guard !locked else { return }
            setAnswer(group: group, choice: label)
            return
        }
        choicesSent.remove(path)
        var current = localChoices[path] ?? []
        if current.contains(label) {
            current.removeAll { $0 == label }
        } else {
            if node.isSingle {
                current = [label]
            } else if current.count < node.resolvedMax {
                current.append(label)
            } else {
                return
            }
        }
        localChoices[path] = current
        touch()
    }

    public func isChoicesSent(path: String) -> Bool {
        choicesSent.contains(path)
    }

    public func submitChoices(path: String, node: GenuiChoices, handler: GenuiActionHandler?) async -> GenuiActionOutcome? {
        guard !node.isPaper, !node.invalidAction, let name = node.action, let handler else { return nil }
        let selected = choicesSelection(path: path, node: node)
        guard !selected.isEmpty else { return nil }
        let action = GenuiAction(
            name: name,
            payload: GenuiPayloadBuilder.choices(question: node.prompt ?? node.title ?? "", selected: selected, mode: node.isSingle ? "single" : "multi"),
            origin: origin(path)
        )
        let outcome = await perform(action, handler: handler)
        if outcome == .sent {
            choicesSent.insert(path)
            touch()
        }
        return outcome
    }

    // MARK: Checkbox / radio local state

    public func isChecked(path: String, node: GenuiCheckbox) -> Bool {
        if let group = node.group { return (multiAnswers[group] ?? []).contains(node.value) }
        return localChecks[path] ?? node.checked
    }

    public func toggleCheckbox(path: String, node: GenuiCheckbox, checked: Bool) {
        if let group = node.group {
            guard !locked else { return }
            setMultiAnswer(group: group, value: node.value, checked: checked)
        } else {
            localChecks[path] = checked
            touch()
        }
    }

    public func radioIndex(path: String, node: GenuiRadio) -> Int? {
        if let group = node.group {
            guard let answer = answers[group] else { return nil }
            return node.options.firstIndex(of: answer)
        }
        return localRadios[path] ?? node.selected
    }

    public func selectRadio(path: String, node: GenuiRadio, index: Int) {
        guard node.options.indices.contains(index) else { return }
        if let group = node.group {
            guard !locked else { return }
            setAnswer(group: group, choice: node.options[index])
        } else {
            localRadios[path] = index
            touch()
        }
    }

    // MARK: Slider

    public func sliderValue(path: String, node: GenuiSlider) -> Double {
        if let id = node.id, let text = fields[id], let value = GenuiSafeMath.parseDecimal(text) {
            return min(node.max, max(node.min, value))
        }
        if let local = localSliders[path] { return min(node.max, max(node.min, local)) }
        return min(node.max, max(node.min, node.value))
    }

    public func sliderChanged(path: String, node: GenuiSlider, value: Double) {
        let clamped = min(node.max, max(node.min, value))
        if let id = node.id {
            setField(id: id, value: GenuiActText.normalizedNumber(clamped))
        } else {
            localSliders[path] = clamped
            touch()
        }
    }

    /// The finger lifted: send the slider's action through the 300 ms trailing debounce, keyed by action + id so
    /// two sliders sharing a name never displace each other.
    public func sliderReleased(path: String, node: GenuiSlider, handler: GenuiActionHandler?) {
        guard let name = node.action, !node.invalidAction, let handler else { return }
        let value = sliderValue(path: path, node: node)
        let action = GenuiAction(
            name: name,
            payload: GenuiPayloadBuilder.slider(value: value, id: node.id),
            origin: origin(path)
        )
        scheduleDebounced(action, key: "\(name)\u{0}\(node.id ?? "")", handler: handler)
    }

    private struct PendingDebouncedAction {
        var sequence: Int
        var action: GenuiAction
        var handler: GenuiActionHandler
        var due: ContinuousClock.Instant
    }

    /// Schedule a trailing-debounced action under `key`, replacing any pending one for the same key. One driver
    /// wakes for the earliest deadline and flushes due entries in due / scheduling order, so two entries that fall
    /// due together (two sliders sharing an action) keep the order they were last released in instead of racing
    /// independent timers.
    public func scheduleDebounced(_ action: GenuiAction, key: String, handler: GenuiActionHandler?) {
        guard let handler else { return }
        debounceSequence += 1
        pendingDebounced[key] = PendingDebouncedAction(
            sequence: debounceSequence,
            action: action,
            handler: handler,
            due: ContinuousClock().now.advanced(by: debounceDelay)
        )
        if debounceDriver == nil {
            debounceGeneration += 1
            let generation = debounceGeneration
            debounceDriver = Task { [weak self] in
                await self?.runDebounceDriver(generation: generation)
            }
        }
    }

    private func orderedPendingDebounced() -> [(key: String, value: PendingDebouncedAction)] {
        pendingDebounced.sorted { left, right in
            if left.value.due != right.value.due { return left.value.due < right.value.due }
            return left.value.sequence < right.value.sequence
        }
    }

    private func runDebounceDriver(generation: Int) async {
        while !Task.isCancelled {
            let pending = orderedPendingDebounced()
            guard let next = pending.first else { break }
            let now = ContinuousClock().now
            if next.value.due > now {
                do {
                    try await Task.sleep(until: next.value.due, clock: ContinuousClock())
                } catch {
                    break
                }
                continue
            }
            let due = pending.filter { $0.value.due <= now }
            if due.isEmpty { continue }
            for entry in due {
                guard pendingDebounced[entry.key]?.sequence == entry.value.sequence else { continue }
                pendingDebounced.removeValue(forKey: entry.key)
                _ = await perform(entry.value.action, handler: entry.value.handler)
            }
        }
        if debounceGeneration == generation, pendingDebounced.isEmpty {
            debounceDriver = nil
        }
    }

    public func cancelPendingActions() {
        debounceGeneration += 1
        debounceDriver?.cancel()
        debounceDriver = nil
        pendingDebounced.removeAll()
    }

    /// Fire every pending debounced action now, in due / scheduling order. Tests drive the clock with this instead
    /// of sleeping; production lets the driver's timer run.
    func flushPendingDebouncedActions() async {
        debounceGeneration += 1
        debounceDriver?.cancel()
        debounceDriver = nil
        let entries = orderedPendingDebounced()
        pendingDebounced.removeAll()
        for entry in entries {
            _ = await perform(entry.value.action, handler: entry.value.handler)
        }
    }

    // MARK: Date picker

    private func dateKey(_ node: GenuiDatePicker, path: String) -> String {
        node.id ?? "path:\(path)"
    }

    public func dateDraft(path: String, node: GenuiDatePicker) -> GenuiDateDraft {
        if let draft = dateDrafts[dateKey(node, path: path)] { return draft }
        if let id = node.id, let stored = fields[id], !stored.isEmpty {
            let parts = stored.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            return node.isRange
                ? GenuiDateDraft(start: parts.first ?? "", end: parts.count > 1 ? parts[1] : "")
                : GenuiDateDraft(start: stored, end: "")
        }
        return GenuiDateDraft()
    }

    /// Write a picked start/end. A valid complete value joins `fields`; an incomplete or invalid range clears it.
    public func setDate(path: String, node: GenuiDatePicker, start: String, end: String = "") {
        let key = dateKey(node, path: path)
        dateDrafts[key] = node.isRange ? GenuiDateDraft(start: start, end: end) : GenuiDateDraft(start: start, end: "")
        guard let id = node.id else {
            touch()
            return
        }
        let value: String
        if node.isRange {
            if start.isEmpty || end.isEmpty || start > end {
                value = ""
            } else {
                value = "\(start)/\(end)"
            }
        } else {
            value = start
        }
        let valid = value.isEmpty || GenuiDatePicker.isValidValue(value, mode: node.isRange ? .range : .single, min: node.min, max: node.max)
        rawFields[id] = (valid && !value.isEmpty) ? value : ""
        touch()
    }

    public func dateError(path: String, node: GenuiDatePicker) -> GenuiDateError? {
        let draft = dateDraft(path: path, node: node)
        if node.isRange {
            let start = draft.start, end = draft.end
            if !start.isEmpty, !end.isEmpty, start > end { return .invalidRange }
            let invalid = [start, end].contains { value in
                !value.isEmpty && !GenuiDatePicker.isValidValue(value, mode: .single, min: node.min, max: node.max)
            }
            return invalid ? .invalidDate : nil
        }
        if !draft.start.isEmpty, !GenuiDatePicker.isValidValue(draft.start, mode: .single, min: node.min, max: node.max) {
            return .invalidDate
        }
        return nil
    }

    // MARK: Submit

    struct SubmitModel {
        var hidden: Set<String>
        var recorded: [String: String]
        var multiRecorded: [String: [String]]
        var validFields: [String: String]
        var filledFields: [String: String]
        var scope: [GenuiSubmissionRegistry.Member]
        var answered: Int
        var total: Int
        var localGradeEligible: Bool
        var hasOutOfScopePayload: Bool
        var hasUnknownMember: Bool
        var unknownGroups: [String]
    }

    private func isAnswered(_ member: GenuiSubmissionRegistry.Member, model: SubmitModel) -> Bool {
        switch member {
        case .radio(let key, _, _, _, _):
            return model.recorded[key] != nil
        case .checkbox(let key, let choices):
            guard let values = model.multiRecorded[key] else { return false }
            return values.contains { value in choices.contains { $0.value == value } }
        case .field(let key, let fieldType, let secret, let rule):
            if secret { return false }
            guard let value = model.validFields[key], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            if fieldType == "date-picker", let rule {
                return GenuiDatePicker.isValidValue(value, mode: rule.mode, min: rule.min, max: rule.max)
            }
            return true
        }
    }

    private func resolveModel(_ node: GenuiSubmit) -> SubmitModel {
        let hidden = hiddenKeys
        let recorded = answers.filter { !hidden.contains($0.key) }
        let multiRecorded = multiAnswers.filter { !hidden.contains($0.key) }
        let fields = self.fields.filter { !hidden.contains($0.key) }
        let invalid = invalidNumericFields
        let validFields = fields.filter { !invalid.contains($0.key) }
        let filledFields = validFields.filter { key, value in
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || info.secret.contains(key) { return false }
            guard case .field(_, let fieldType, _, let rule)? = registry.member(key), fieldType == "date-picker" else { return true }
            guard let rule else { return true }
            return GenuiDatePicker.isValidValue(value, mode: rule.mode, min: rule.min, max: rule.max)
        }
        var model = SubmitModel(
            hidden: hidden,
            recorded: recorded,
            multiRecorded: multiRecorded,
            validFields: validFields,
            filledFields: filledFields,
            scope: [],
            answered: 0,
            total: 0,
            localGradeEligible: false,
            hasOutOfScopePayload: false,
            hasUnknownMember: false,
            unknownGroups: []
        )
        let expected = node.groups?.filter { !hidden.contains($0) }
        let unknownGroups = expected?.filter { registry.member($0) == nil } ?? []
        let hasUnknownMember = !unknownGroups.isEmpty
        let scope: [GenuiSubmissionRegistry.Member]
        if let groups = expected {
            scope = groups.compactMap { registry.member($0) }
        } else {
            scope = registry.members.filter { !hidden.contains($0.key) && isAnswered($0, model: model) }
        }
        let answered = scope.filter { isAnswered($0, model: model) }.count
        let total = expected?.count ?? scope.count
        let scopeKeys = Set(scope.map(\.key))
        var hasOutOfScope = recorded.keys.contains { !scopeKeys.contains($0) }
            || multiRecorded.keys.contains { !scopeKeys.contains($0) }
        if !hasOutOfScope {
            for (key, value) in validFields {
                if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || info.secret.contains(key) || scopeKeys.contains(key) { continue }
                if let member = registry.member(key), case .field(_, let fieldType, _, let rule) = member,
                   fieldType == "date-picker", let rule {
                    if GenuiDatePicker.isValidValue(value, mode: rule.mode, min: rule.min, max: rule.max) {
                        hasOutOfScope = true
                        break
                    }
                    continue
                }
                hasOutOfScope = true
                break
            }
        }
        let localGradeEligible = !hasUnknownMember && !scope.isEmpty
            && scope.allSatisfy { $0.isRadio }
            && scope.contains { member in
                if case .radio(_, _, _, let answer, _) = member { return answer != nil }
                return false
            }
        model.scope = scope
        model.answered = answered
        model.total = total
        model.localGradeEligible = localGradeEligible
        model.hasOutOfScopePayload = hasOutOfScope
        model.hasUnknownMember = hasUnknownMember
        model.unknownGroups = unknownGroups
        return model
    }

    public func submitResolution(for node: GenuiSubmit, handlerAvailable: Bool = true) -> GenuiSubmitResolution {
        let model = resolveModel(node)
        let canSendAction = node.action != nil && !node.invalidAction && handlerAvailable
        let shouldGradeLocally = model.localGradeEligible && (!model.hasOutOfScopePayload || !canSendAction)
        let ready = model.answered > 0 && model.answered >= model.total && (shouldGradeLocally || canSendAction)
        var resolution = GenuiSubmitResolution()
        resolution.ready = ready
        resolution.shouldGradeLocally = shouldGradeLocally
        resolution.canSendAction = canSendAction
        resolution.answered = model.answered
        resolution.total = model.total
        resolution.localGradeEligible = model.localGradeEligible
        resolution.hasOutOfScopePayload = model.hasOutOfScopePayload
        resolution.hasUnknownMember = model.hasUnknownMember
        resolution.unknownGroups = model.unknownGroups
        resolution.hidden = model.hidden
        resolution.scope = model.scope
        return resolution
    }

    /// The payload a submit sends: answers (radio/choices labels, checkbox label arrays) in spec order, then
    /// fields (filled, valid, never a secret) in spec order, then `total` and `answered`.
    public func submitPayload(for node: GenuiSubmit) -> GenuiActionPayload {
        let model = resolveModel(node)
        var answerFields: [GenuiActionPayload.Field] = []
        for member in registry.members {
            switch member {
            case .radio(let key, _, _, _, _):
                if model.hidden.contains(key) { continue }
                if let label = model.recorded[key] {
                    answerFields.append(.init(key, .string(label)))
                }
            case .checkbox(let key, let choices):
                if model.hidden.contains(key) { continue }
                if let values = model.multiRecorded[key] {
                    let labels = values.compactMap { value in choices.first { $0.value == value }?.label }
                    answerFields.append(.init(key, .array(labels.map(GenuiActionValue.string))))
                }
            case .field:
                continue
            }
        }
        var fieldFields: [GenuiActionPayload.Field] = []
        for id in info.declared where !info.secret.contains(id) {
            guard let value = model.filledFields[id], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            fieldFields.append(.init(id, .string(value)))
        }
        return GenuiPayloadBuilder.submit(answers: answerFields, fields: fieldFields, total: model.total, answered: model.answered)
    }

    public func submitForm(path: String, node: GenuiSubmit, handler: GenuiActionHandler?) async -> GenuiActionOutcome? {
        guard !isSending else { return nil }
        let model = resolveModel(node)
        let canSendAction = node.action != nil && !node.invalidAction && handler != nil
        let shouldGradeLocally = model.localGradeEligible && (!model.hasOutOfScopePayload || !canSendAction)
        let ready = model.answered > 0 && model.answered >= model.total && (shouldGradeLocally || canSendAction)
        guard ready else { return nil }
        if shouldGradeLocally {
            if !locked {
                locked = true
                touch()
            }
            return nil
        }
        guard let name = node.action, let handler else { return nil }
        let action = GenuiAction(name: name, payload: submitPayload(for: node), origin: origin(path))
        return await perform(action, handler: handler)
    }

    public func gradingResult(for node: GenuiSubmit) -> GenuiGradingResult? {
        guard locked else { return nil }
        let model = resolveModel(node)
        var items: [GenuiGradingItem] = []
        var graded = 0
        var score = 0
        for member in model.scope {
            guard case .radio(let key, let label, let options, let answer, let explanation) = member else { continue }
            guard let entry = model.recorded[key] else { continue }
            let correct = Self.correctLabel(answer: answer, options: options)
            if let correct {
                graded += 1
                if entry == correct { score += 1 }
            }
            items.append(GenuiGradingItem(
                key: key,
                label: label,
                yourAnswer: entry,
                correctAnswer: correct,
                explanation: explanation,
                isCorrect: correct.map { entry == $0 }
            ))
        }
        return GenuiGradingResult(score: score, graded: graded, scopeCount: model.scope.count, items: items)
    }

    static func correctLabel(answer: GenuiValue?, options: [String]) -> String? {
        switch answer {
        case .number(let number)?:
            guard number.isFinite, number >= 0, number == number.rounded(.towardZero) else { return nil }
            let index = Int(number)
            return options.indices.contains(index) ? options[index] : nil
        case .string(let text)?:
            return text
        default:
            return nil
        }
    }

    public func resetSubmit(path: String, node: GenuiSubmit, handler: GenuiActionHandler?) async -> GenuiActionOutcome? {
        let hidden = hiddenKeys
        let recorded = answers.filter { !hidden.contains($0.key) }
        let groups: [String]
        if let expected = node.groups?.filter({ !hidden.contains($0) }) {
            groups = expected
        } else {
            groups = registry.members.compactMap { member in
                switch member {
                case .radio(let key, _, _, _, _), .checkbox(let key, _):
                    return recorded[key] != nil ? key : nil
                case .field:
                    return nil
                }
            }
        }
        clear()
        guard let reset = node.resetAction, let handler, !isSending else { return nil }
        let action = GenuiAction(name: reset, payload: GenuiPayloadBuilder.submitReset(groups: groups), origin: origin(path))
        return await perform(action, handler: handler)
    }

    // MARK: Actions

    func origin(_ path: String) -> GenuiActionOrigin {
        GenuiActionOrigin(blockKey: key, nodePath: path)
    }

    /// Send one action through the host. While it is in flight the block's action controls are disabled and a
    /// second press makes no action; a failure stays on the controller for Retry with the same id.
    public func perform(_ action: GenuiAction, handler: GenuiActionHandler?) async -> GenuiActionOutcome? {
        guard let handler, !isSending else { return nil }
        isSending = true
        let outcome = await handler(action)
        isSending = false
        switch outcome {
        case .sent:
            failure = nil
            failedAction = nil
        case .failed(let text):
            failure = text
            failedAction = action
        }
        return outcome
    }

    public func retry(handler: GenuiActionHandler?) async -> GenuiActionOutcome? {
        guard let failedAction, !isSending else { return nil }
        return await perform(failedAction, handler: handler)
    }

    public func clearFailure() {
        failure = nil
        failedAction = nil
    }

    public func pressButton(_ node: GenuiButton, path: String, handler: GenuiActionHandler?) async -> GenuiActionOutcome? {
        guard !node.invalidAction, let name = node.action, let handler else { return nil }
        let action = GenuiAction(
            name: name,
            payload: GenuiPayloadBuilder.button(label: node.label),
            origin: origin(path)
        )
        return await perform(action, handler: handler)
    }
}
