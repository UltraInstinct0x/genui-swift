# GenuiKit

**Generative UI for SwiftUI** — a native port of [genui](https://pi.dev), Pi Roam's `dsh-ui` components: an answer's
fenced `dsh-ui` block is read with the same schema, field aliases and limits as the plugin, and drawn with SwiftUI's own
views instead of a web view.

```swift
import SwiftUI
import GenuiKit

GenuiView(raw: fenceBody)                        // a dsh-ui fence body, as the answer wrote it
GenuiView(specJSON: #"{"items":[…]}"#)           // a whole block as JSON
GenuiView(spec: spec, theme: myTheme)            // a block already read
```

The package is pure SwiftUI (iOS 17+, macOS 14+), no dependencies. A component this library has no view for yet is
named where it would have been drawn; a block that cannot be read says why and keeps its code.

## Theme

Everything a block paints with comes from `GenuiTheme`: a host passes its own colours and face.

```swift
let theme = GenuiTheme(
    accent: Color(red: 79 / 255, green: 142 / 255, blue: 179 / 255),
    success: Color(red: 72 / 255, green: 163 / 255, blue: 132 / 255),
    warning: .orange,
    danger: .red,
    surface: Color(.secondarySystemBackground),
    wash: Color(.tertiarySystemFill),
    border: Color(.separator).opacity(0.6),
    cornerRadius: 12,
    fonts: .named("Atkinson Hyperlegible Next")   // or .system
)
GenuiView(raw: body, theme: theme)
```

`GenuiActionHandler` / `.genuiAction(_:)` is where a block's controls send a press: the handler turns the
`GenuiAction` (press id, action name, ordered payload, origin) into the person's message and says whether it was
sent or failed. `GenuiActText.text(for:)` builds the exact `[genui-action] …` message the web plugin sends.

```swift
GenuiView(raw: body, theme: theme, itemID: message.id, fenceIndex: index) { action in
    // action.id is the message's requestId (a retry reuses it); action.name is validated [A-Za-z0-9_.-]{1,64}
    do {
        try await sender.send(GenuiActText.text(for: action), requestId: action.id)
        return .sent
    } catch {
        return .failed(error.localizedDescription)
    }
}
```

A block keeps its fields, answers, computed values and submit lock in a `GenuiInteractionController` inside a
`GenuiInteractionStore` (`.genuiState(store)` / `.genuiInteractionStore(store)`), keyed by
`itemId/fenceIndex:djb2(raw)` — pass `itemID` and `fenceIndex` to `GenuiView` (or `blockKey` to
`GenuiBlockView`) so two blocks never share state and a redraw keeps what the person typed. Link destinations go
through `.genuiOpenLink(_:)` (external links default to the system browser, file links stay inert without a host).
A controller can also be driven without a view: `setField`, `setAnswer`, `toggleChoice`, `submitPayload`,
`submitResolution`, `submitForm`, `gradingResult`, `resetSubmit`, `pressButton`, `sliderChanged`/`sliderReleased`.

## Components

**Native (48)**

| Family | Components |
|---|---|
| Layout | `text` `row` `col` `grid` `card` `divider` `spacer` `arrow` `hero` |
| Display | `stat` `badge` `progress` `list` `table` `keyvalue` `avatar` `timeline` `file-tree` `steps` `breadcrumb` `diff` `json` `code` `callout` `icon` |
| Figures & charts | `blocks` `chart` `plot` |
| Cards & previews | `entity-card` `x-post` `linkedin-post` |
| Local interactions | `tabs` `accordion` `popover` `copy` `link` |
| Forms & actions | `button` `choices` `input` `textarea` `editor` `select` `segmented-control` `date-picker` `slider` `checkbox` `radio` `submit` |

`blocks` draws cell rows, lanes and matrices with the plugin's readable-ink luminance rule. `chart` draws bars
(vertical, horizontal, grouped, stacked), lines and donuts with nice 1/2/5 ticks, the spec's palette and
per-point/per-series colours. `plot` evaluates the plugin's safe math grammar in Swift (no `eval`, whitelisted functions,
parameters at their declared values) and samples the curves.

`entity-card`, `x-post` and `linkedin-post` are static cards: no image is ever fetched, so an image URL becomes a
neutral placeholder tile and a person becomes a monogram. Post text is verbatim (no Markdown), with URLs, mentions and
hashtags coloured; X's counter approximates twitter-text's weights (URL 23, CJK/emoji 2) and LinkedIn's fold is the
plugin's estimate. The LinkedIn post folds and opens locally; entity-card `actions` are kept in the model for the
interaction wave and are not drawn yet.

**Named placeholder (14)**: `carousel`, `image`, `image-group`, `compare`, `audio`, `video`, `echart`, `map`,
`mermaid`, `diagram`, `svg`, `scene3d`, `quiz` — its answering is interaction (and may carry an action), so it stays
named for wave 4 — and `switch`, which waits for the interaction family's last phase (its action plus the field-level
`action`s: `input`, `textarea`, `select`, `segmented-control`, `checkbox`/`radio` without a group, and persistence).

## Interactions

Local (no message): `tabs` (active tab, children keep their own controls), `accordion` (first section open),
`popover` (tap/hover, close), `copy` (clipboard, `expandable` preview with the plugin's line rules) and `link` — an
`http(s)`/`mailto` link opens through the host hook or the system browser, a workspace path (`#L12` line or
`#L12-L14` range) goes to the host hook and stays inert without one, anything else (`javascript:`, `data:`, a
protocol-relative URL, a control character, a bad range) is inert text.

Forms and actions, matching the web payloads and `actText` lines:

- `button` sends `{label}`; disabled without a valid action (and with no handler).
- `choices` keeps its picks locally (single or `multi` with `max`, disabled items ignored) and its submit sends
  `{question, selected, mode}`; a `group` makes it a paper question whose answer a sibling `submit` collects; a submit
  without an action is disabled and says it stays local.
- `input`, `textarea`, `editor`, `select`, `segmented-control`, `date-picker`, `slider` are fields: a default registers
  on mount, clearing stores `""` (so a model default does not come back), invalid numeric/date/option values are
  dropped from submit, and a password input is drawn as a short disabled note and never stored, computed or sent.
- `slider` sends `{value, id?}` when the finger lifts, through a 300 ms trailing debounce keyed by action + id, so
  two sliders sharing a name never displace each other.
- `checkbox` (grouped → local multi-answer, kept as the stable raw label; ungrouped → local toggle), `radio` (grouped →
  answer label; ungrouped → local pick). Their own `action`s are wired in phase 3; `GenuiPayloadBuilder` already
  builds their payloads with Pim's extra `label` line.
- `submit` grades radio-only papers locally (with `answer` index/label and `explanation`, then `Start over` which can
  send `resetAction` as `{groups}`) or sends one `{answers, fields?, total, answered}` action; `when`-hidden
  fields/groups leave both the payload and the required set; an unknown group (a type the app cannot draw yet) keeps
  the button disabled with a note instead of looking dead.
- Action names are validated at decode: trimmed, 1–64 characters of `[A-Za-z0-9_.-]`; anything else is no action and
  the control says why. While one action is in flight the block's action controls are disabled, a second press makes
  no action, and a failure shows beside the block with Retry sending the same press id.

Computed fields: `computed` definitions are evaluated with a Swift port of the plugin's safe math (no `eval`; decimal
literals, `+ - * / % ^`, the whitelisted functions, `pi`/`e`/`tau`, up to 50 fields), formatted with Foundation's
number formatter (`decimal`/`currency`/`percent`, locale, fraction digits) and resolved into `{{id}}` template fields
and `{$computed: id}` cells (computed table cells keep their value for sums/sorting and their formatted text).

## Reading a block

`GenuiFence.parse(_:settled:)` (`Result`-like `Parsed`: `.spec`, `.empty`, `.writing`, `.invalid(reason)`) mirrors the
plugin's repair (`fence-repair.ts`): a body is decoded as written, and a body that isn't valid JSON yet gets the
plugin's tier-1 repairs (full-width punctuation, a stray quote inside a string, a trailing comma); a settled answer
(`settled: true`) also gets tier-2 completion (a missing closing quote or brackets) and refuses text after the JSON
root. A still-growing body (`settled: false`, the default) stays `.writing` instead of inventing an ending.
`GenuiView(raw:)` defaults to settled and takes `settled: false` for a block still being written.

The reader follows the same field aliases (`text`→`content`, `columns`→`cols`, `items`→`diffs`, `steps`/`items` for
steps, `icon`→`name`, `label` for a file-tree row's `name`, …), the same limits (`GenuiLimits`: 200 nodes, depth 8,
2000-char strings, 12 grid columns, 50×12 tables, 60 spark points, 12 000-char code, 32-deep JSON, 6-deep file
trees, 24 steps, timeline items, diffs, 12 breadcrumb items, 14×16 blocks rows/cells, 60 chart points in 8 series with 12 palette entries, 8 plot series of 6 params, 24 entity facts, 25 X posts with 4 images, 10 000/6 000-char post text); a raw body is refused before decoding above 256 KB or
1 000 `"type"` markers), the same `when` / `enableWhen` conditions, media-URL policy and colour validation. Wave 4
adds the interaction limits (`maxOptions` 50, `choices` 8, 12 tabs, 24 accordion items, 12 000-char editor, 30 copy preview lines, 50 computed fields) and the plugin's field aliases (`items`→`options`,
`content`→`items` for tabs, `content`/`code`/`value`→`text` for copy). Table objects read their keys by the plugin's
priority (`key`, `dataIndex`, `title`, `label`, `name`), cells keep their column position (null, computed and
object cells included), and colours accept `#RGB(A)`, `#RRGGBB(AA)`, `rgb()`/`rgba()` and `hsl()`/`hsla()`. Unknown
types stay as a named placeholder; nodes missing what their type needs are dropped; empty containers are kept, as the
plugin's repair keeps them, and a block with no drawable component left falls back to its code with a note.

## Tests

```sh
swift test
```

Fixtures are the plugin's own component examples (`components.ts`), each read from JSON and drawn once through
`ImageRenderer` so every view lays out and paints without a trap.

## Credits

A Swift port of genui (Generative UI for Pi Roam) — see `NOTICE` for the full credit line and its upstream
dsh-genui (MIT, Copyright (c) 2026 dsh-external).
