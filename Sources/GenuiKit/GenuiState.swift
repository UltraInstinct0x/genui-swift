import Foundation
import Observation

// MARK: - Block keys

/// The key a block's interaction state lives under: `itemId/fenceIndex:djb2(raw)`, the plugin's content fingerprint.
/// Two render passes of the same body share a key (state survives a scroll or a redraw); edited content gets a new
/// key and a clean state.
public enum GenuiBlockKey {
    /// The plugin's deterministic djb2 fingerprint over the raw body's UTF-16 units, in base 36.
    public static func fingerprint(_ raw: String) -> String {
        var hash: UInt32 = 5381
        for unit in raw.utf16 {
            hash = (hash &<< 5) &+ hash &+ UInt32(unit)
        }
        return String(hash, radix: 36)
    }

    /// `itemId/fenceIndex:fingerprint` (the design's `blockId + ":" + djb2(raw)`).
    public static func make(itemID: String, fenceIndex: Int, raw: String) -> String {
        "\(itemID)/\(fenceIndex):\(fingerprint(raw))"
    }
}

// MARK: - Submission registry

/// The fields and answer groups a sibling `submit` collects, read from the block's tree
/// (`analyzeSubmissionRegistry` in the plugin's `submission-registry.ts`).
public struct GenuiSubmissionRegistry: Sendable, Equatable {
    public struct DatePickerRule: Sendable, Equatable {
        public var mode: GenuiDatePicker.Mode
        public var min: String?
        public var max: String?
    }

    public struct Choice: Sendable, Equatable {
        public var value: String
        public var label: String
    }

    public enum Member: Sendable, Equatable {
        case radio(key: String, label: String, options: [String], answer: GenuiValue?, explanation: String?)
        case checkbox(key: String, choices: [Choice])
        case field(key: String, fieldType: String, secret: Bool, datePicker: DatePickerRule?)

        public var key: String {
            switch self {
            case .radio(let key, _, _, _, _), .checkbox(let key, _), .field(let key, _, _, _): return key
            }
        }

        var isRadio: Bool {
            if case .radio = self { return true }
            return false
        }

        var isCheckbox: Bool {
            if case .checkbox = self { return true }
            return false
        }
    }

    public var members: [Member] = []
    public var diagnostics: [String] = []
    /// The path each member key was first found at, for diagnostics.
    public var paths: [String: String] = [:]

    public func member(_ key: String) -> Member? {
        members.first { $0.key == key }
    }

    public var keys: [String] { members.map(\.key) }

    /// Walk the block in order and build the member table, with the plugin's diagnostics.
    public static func analyze(_ spec: GenuiSpec, allowExternalGroups: Bool = false) -> GenuiSubmissionRegistry {
        var registry = GenuiSubmissionRegistry()
        var submits: [(groups: [String], path: String)] = []

        func add(_ member: Member, keyPath: String) {
            if let index = registry.members.firstIndex(where: { $0.key == member.key }) {
                let existing = registry.members[index]
                if case .checkbox(_, var choices) = existing, case .checkbox(_, let incoming) = member {
                    for choice in incoming {
                        if let position = choices.firstIndex(where: { $0.value == choice.value }) {
                            choices[position] = choice
                        } else {
                            choices.append(choice)
                        }
                    }
                    registry.members[index] = .checkbox(key: existing.key, choices: choices)
                } else {
                    let firstPath = registry.paths[member.key] ?? ""
                    registry.diagnostics.append("\(keyPath) conflicts with \(firstPath): submission key '\(member.key)' is already used")
                }
                return
            }
            registry.members.append(member)
            registry.paths[member.key] = keyPath
        }

        func walk(_ items: [GenuiNode], path: String) {
            for (index, node) in items.enumerated() {
                let nodePath = "\(path)[\(index)]"
                switch node.body {
                case .submit(let submit):
                    if let groups = submit.groups { submits.append((groups, nodePath)) }
                case .radio(let radio):
                    if let group = radio.group {
                        add(.radio(key: group, label: radio.label ?? group, options: Array(radio.options.prefix(GenuiLimits.maxOptions)), answer: radio.answer, explanation: radio.explanation), keyPath: "\(nodePath).group")
                    }
                case .choices(let choices):
                    if let group = choices.group {
                        add(.radio(key: group, label: choices.title ?? choices.prompt ?? group, options: choices.items.map(\.label).prefix(GenuiLimits.maxOptions).map { $0 }, answer: choices.answer, explanation: choices.explanation), keyPath: "\(nodePath).group")
                    }
                case .checkbox(let checkbox):
                    if let group = checkbox.group {
                        add(.checkbox(key: group, choices: [Choice(value: checkbox.value, label: checkbox.label)]), keyPath: "\(nodePath).group")
                    }
                case .input(let input):
                    guard let id = input.id else { break }
                    add(.field(key: id, fieldType: "input", secret: input.isPassword, datePicker: nil), keyPath: "\(nodePath).id")
                case .textarea(let textarea):
                    guard let id = textarea.id else { break }
                    add(.field(key: id, fieldType: "textarea", secret: false, datePicker: nil), keyPath: "\(nodePath).id")
                case .editor(let editor):
                    add(.field(key: editor.id, fieldType: "editor", secret: false, datePicker: nil), keyPath: "\(nodePath).id")
                case .select(let select):
                    guard let id = select.id else { break }
                    add(.field(key: id, fieldType: "select", secret: false, datePicker: nil), keyPath: "\(nodePath).id")
                case .slider(let slider):
                    guard let id = slider.id else { break }
                    add(.field(key: id, fieldType: "slider", secret: false, datePicker: nil), keyPath: "\(nodePath).id")
                case .datePicker(let picker):
                    guard let id = picker.id else { break }
                    add(.field(key: id, fieldType: "date-picker", secret: false, datePicker: DatePickerRule(mode: picker.mode ?? .single, min: picker.min, max: picker.max)), keyPath: "\(nodePath).id")
                case .segmentedControl(let control):
                    guard let id = control.id else { break }
                    add(.field(key: id, fieldType: "segmented-control", secret: false, datePicker: nil), keyPath: "\(nodePath).id")
                default:
                    break
                }
                // Nested children (containers and the local types that hold nodes).
                switch node.body {
                case .row(let row): walk(row.items, path: "\(nodePath).items")
                case .col(let col): walk(col.items, path: "\(nodePath).items")
                case .grid(let grid): walk(grid.items, path: "\(nodePath).items")
                case .card(let card): walk(card.items, path: "\(nodePath).items")
                case .list(let list):
                    for (childIndex, item) in list.items.enumerated() {
                        if case .node(let child) = item { walk([child], path: "\(nodePath).items[\(childIndex)]") }
                    }
                case .tabs(let tabs):
                    for (tabIndex, tab) in tabs.tabs.enumerated() { walk(tab.items, path: "\(nodePath).tabs[\(tabIndex)].items") }
                case .accordion(let accordion):
                    for (itemIndex, item) in accordion.items.enumerated() { walk(item.items, path: "\(nodePath).items[\(itemIndex)].items") }
                case .table(let table):
                    for (rowIndex, details) in table.details.enumerated() {
                        if let details { walk(details, path: "\(nodePath).details[\(rowIndex)]") }
                    }
                default:
                    break
                }
            }
        }

        walk(spec.items, path: "items")

        for submit in submits {
            var seen = Set<String>()
            let path = submit.path
            for (index, key) in submit.groups.enumerated() {
                let at = "\(path).groups[\(index)]"
                if seen.contains(key) { registry.diagnostics.append("\(at): duplicate submission member '\(key)'") }
                seen.insert(key)
                if let member = registry.member(key) {
                    if case .field(_, _, let secret, _) = member, secret {
                        registry.diagnostics.append("\(at): submit.groups cannot require secret field '\(key)'")
                    }
                } else if !allowExternalGroups {
                    registry.diagnostics.append("\(at): submit.groups references unknown submission member '\(key)'")
                }
            }
        }
        return registry
    }
}

// MARK: - Field analysis

/// What the block's fields are, read once from its tree: declared ids, numeric/secret fields, option sets and
/// date-picker rules. Mirrors the plugin's `fieldKinds` memo in `GenuiBlock.tsx`.
struct GenuiFieldInfo: Sendable {
    struct DateRule: Sendable, Equatable {
        var mode: GenuiDatePicker.Mode
        var min: String?
        var max: String?
    }

    var declared: [String] = []
    var declaredSet: Set<String> = []
    var numeric: Set<String> = []
    var secret: Set<String> = []
    var fieldOptions: [String: Set<String>] = [:]
    var segmentedDefaults: [String: String] = [:]
    var datePickers: [String: DateRule] = [:]

    init(spec: GenuiSpec) {
        func declare(_ id: String) {
            if !declaredSet.contains(id) {
                declared.append(id)
                declaredSet.insert(id)
            }
        }
        GenuiComputedEvaluator.forEachNode(in: spec.items) { node in
            switch node.body {
            case .input(let input):
                guard let id = input.id else { return }
                declare(id)
                if input.isNumeric { numeric.insert(id) }
                if input.isPassword { secret.insert(id) }
            case .textarea(let textarea):
                guard let id = textarea.id else { return }
                declare(id)
            case .editor(let editor):
                declare(editor.id)
            case .select(let select):
                guard let id = select.id else { return }
                declare(id)
            case .slider(let slider):
                guard let id = slider.id else { return }
                declare(id)
            case .datePicker(let picker):
                guard let id = picker.id else { return }
                declare(id)
                datePickers[id] = DateRule(mode: picker.mode ?? .single, min: picker.min, max: picker.max)
            case .segmentedControl(let control):
                guard let id = control.id else { return }
                declare(id)
                fieldOptions[id] = Set(control.options)
                if let value = control.value, control.options.contains(value) { segmentedDefaults[id] = value }
            default:
                return
            }
        }
    }
}

// MARK: - Store

/// The interaction state of every block on a screen, kept here rather than in a view's `@State` so a lazily
/// laid-out transcript can recycle a block's view without losing what the person typed.
@MainActor
public final class GenuiInteractionStore {
    private var controllers: [String: GenuiInteractionController] = [:]
    private var order: [String] = []
    public let maxBlocks: Int

    public init(maxBlocks: Int = 200) {
        self.maxBlocks = maxBlocks
    }

    /// The block's controller, created on first sight under `key` (itemId + fence index + content hash).
    public func controller(forKey key: String, spec: GenuiSpec) -> GenuiInteractionController {
        if let existing = controllers[key] {
            if order.first != key {
                order.removeAll { $0 == key }
                order.insert(key, at: 0)
            }
            return existing
        }
        let controller = GenuiInteractionController(key: key, spec: spec)
        controllers[key] = controller
        order.insert(key, at: 0)
        while order.count > maxBlocks, let evicted = order.popLast() {
            controllers.removeValue(forKey: evicted)
        }
        return controller
    }

    public func controller(for key: String) -> GenuiInteractionController? {
        controllers[key]
    }

    public func removeAll() {
        controllers.removeAll()
        order.removeAll()
    }

    public var count: Int { controllers.count }
}

// MARK: - Conditions (collectHiddenKeys)

extension GenuiInteractionController {
    /// The condition state the plugin's `evaluateWhen` reads.
    public var conditionState: [String: GenuiValue] {
        var state: [String: GenuiValue] = [:]
        for (group, choice) in answers { state[group] = .string(choice) }
        for (group, values) in multiAnswers { state[group] = .array(values.map(GenuiValue.string)) }
        for (id, value) in fields { state[id] = .string(value) }
        return state
    }

    /// Whether a node's `when` / `enableWhen` holds right now.
    public func evaluateWhen(_ when: GenuiWhen) -> Bool {
        when.holds(in: conditionState, hidden: hiddenKeys)
    }

    /// Field ids and answer groups under a false `when` anywhere in the tree (the plugin's `collectHiddenKeys`):
    /// they leave the submit payload and the required set. The fixed point handles a condition that hides the
    /// field another condition reads.
    public var hiddenKeys: Set<String> {
        let state = conditionState
        let items = spec.items
        var hidden = Set<String>()
        var seen = Set<[String]>()
        var conservative = Set<String>()
        for _ in 0...GenuiLimits.nodes {
            let signature = hidden.sorted()
            if seen.contains(signature) { return conservative }
            seen.insert(signature)
            let next = Self.collectHiddenPass(items, state: state, conditionHidden: hidden)
            if next == hidden { return next }
            conservative.formUnion(next)
            hidden = next
        }
        return conservative
    }

    private static func collectHiddenPass(_ items: [GenuiNode], state: [String: GenuiValue], conditionHidden: Set<String>) -> Set<String> {
        var found = Set<String>()
        func ownKey(_ node: GenuiNode) -> String? {
            switch node.body {
            case .input(let input): return input.id
            case .textarea(let textarea): return textarea.id
            case .editor(let editor): return editor.id
            case .select(let select): return select.id
            case .slider(let slider): return slider.id
            case .datePicker(let picker): return picker.id
            case .segmentedControl(let control): return control.id
            case .radio(let radio): return radio.group
            case .checkbox(let checkbox): return checkbox.group
            case .choices(let choices): return choices.group
            default: return nil
            }
        }
        func collectKeys(_ node: GenuiNode, into keys: inout Set<String>) {
            if let key = ownKey(node) { keys.insert(key) }
            switch node.body {
            case .row(let row): for child in row.items { collectKeys(child, into: &keys) }
            case .col(let col): for child in col.items { collectKeys(child, into: &keys) }
            case .grid(let grid): for child in grid.items { collectKeys(child, into: &keys) }
            case .card(let card): for child in card.items { collectKeys(child, into: &keys) }
            case .list(let list):
                for item in list.items { if case .node(let child) = item { collectKeys(child, into: &keys) } }
            case .tabs(let tabs): for tab in tabs.tabs { for child in tab.items { collectKeys(child, into: &keys) } }
            case .accordion(let accordion): for item in accordion.items { for child in item.items { collectKeys(child, into: &keys) } }
            case .table(let table):
                for details in table.details { if let details { for child in details { collectKeys(child, into: &keys) } } }
            default: break
            }
            _ = node
        }
        func walk(_ nodes: [GenuiNode]) {
            for node in nodes {
                let visible = node.when.map { $0.holds(in: state, hidden: conditionHidden) } ?? true
                if !visible {
                    if let key = ownKey(node) { found.insert(key) }
                    collectKeys(node, into: &found)
                    continue
                }
                switch node.body {
                case .row(let row): walk(row.items)
                case .col(let col): walk(col.items)
                case .grid(let grid): walk(grid.items)
                case .card(let card): walk(card.items)
                case .list(let list):
                    for item in list.items { if case .node(let child) = item { walk([child]) } }
                case .tabs(let tabs): for tab in tabs.tabs { walk(tab.items) }
                case .accordion(let accordion): for item in accordion.items { walk(item.items) }
                case .table(let table):
                    for details in table.details { if let details { walk(details) } }
                default: break
                }
            }
        }
        walk(items)
        return found
    }
}
