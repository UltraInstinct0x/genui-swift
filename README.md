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

It ships two products:

- **`GenuiKit`** — full `dsh-ui` blocks (layout, display, charts, cards, forms and local interactions).
- **`GenuiWidget`** — the widget-safe subset for WidgetKit / Home Screen widgets: SwiftUI + Foundation only, no
  UIKit/AppKit/WidgetKit imports, no scroll views, gestures, animations, clipboard or local state.

## GenuiWidget (Home Screen widgets)

`GenuiWidget` is a standalone target and product (`import GenuiWidget`) any SwiftUI app or widget extension can
depend on. It reads the resolved widget JSON the plugin produces (the same shape Pim stores in its App Group
snapshot) into a bounded model and draws it with static `Text`, shapes and `Canvas`.

```swift
import SwiftUI
import WidgetKit
import GenuiWidget

// In the timeline entry view:
GenuiWidgetView(
    spec: spec,
    family: widgetFamily,              // .small / .medium / .large
    images: { id in store.image(named: id) },   // App Group / assets; nil draws the placeholder
    onAction: { action in queue.enqueue(action) }
)
.genuiWidgetTheme(widgetTheme)
.containerBackground(for: .widget) {
    GenuiWidgetBackgroundView(background: spec.background(for: widgetFamily), images: { id in store.image(named: id) })
}
```

The host passes the family and the two hooks:

- `images: (String) -> Image?` resolves `image`/`avatar` sources (ids or paths) and image backgrounds. Missing images
  draw a widget-safe placeholder (a glyph, or the person's initial for a circular avatar with a name).
- `onAction: (GenuiWidgetAction) -> Void` receives presses on `button` and `toggle` nodes. The package does not import
  AppIntents or write files; the host bridges the action to its own App Intent / App Group queue. Without a handler (or
  with a disabled node or missing/invalid action name) the control draws disabled.
- `family:` picks `views[family]` when the spec has it and falls back to the default `view` (or v1 `items`); `compact`
  is true for `.small` unless overridden (bigger sizes step down ~10%, tighter gaps and line limits).
- `GenuiWidgetTheme` mirrors `GenuiTheme` (accent, success, warning, danger, surface, wash, border, tileFill,
  tileBorder, cornerRadius, fonts); set it with `.genuiWidgetTheme(_:)` or the `theme:` initializer.
  `GenuiWidgetFonts.system` / `.named(_:)` or a custom resolver over `GenuiWidgetTextStyle`; `font(size:weight:)` keeps
  the host face at explicit hero/ring sizes.
- Typography is scaled for Home Screen widgets: text `display` 36 heavy (32 compact), `h1` 28 heavy (25), `h2` 23
  semibold (21), `h3` 19 semibold (18), `body` 16, `muted` 14, `caption` 12; stat hero 40 heavy (36 compact), regular
  29 semibold (26), and 26/24 semibold inside a nested tile; stat labels are small-caps (`caption2` semibold,
  secondary). Badges are tone capsules (`opacity 0.32`, semibold, 10/4 padding), bars are 10–18pt tall (default 11)
  with a translucent track, glossy tone fill and caption label/value row, rings centre their text proportionally to
  `size`, and sparklines respect their requested height (18–72, default 44 regular / 32 compact) with a tone stroke, a
  light core and a soft area gradient.
- WidgetKit's 16pt content margins supply the outer padding (the view's own `contentPadding` defaults to `0`); pass
  `contentPadding: 16` if the host draws with `.contentMarginsDisabled()` or outside WidgetKit.

### Widget schema (v1 + v2)

A spec is an object (or a bare `items` array):

| Field | Meaning |
|---|---|
| `title` | Optional widget title (kept in the model). |
| `gap` | Default spacing between top-level nodes (0–96). |
| `background` | Solid colour (`"#101820"`, `"accent"` or `{"type":"color","color":…}`), linear gradient (`{"type":"gradient","angle":90,"stops":[{"color":"#…","location":0},…]}` or `direction:"to right"`), radial glow (`{"type":"radial","center":[0,0.12],"radius":1.05,"stops":[{"color":"#228cf0","location":0},{"color":"clear","location":0.71}]}`; `center` array or `{x,y}`, radius is a fraction of the longest side), layered backgrounds (`{"type":"layers","layers":[bottom,…,top]}` or a bare array, painted in order), or image (`{"type":"image","src":"bg.png","overlay":"#00000080","opacity":0.5,"fit":"fill"}`). Colours accept `#rgb(a)`, `#rrggbb(aa)`, `rgb()`/`rgba()`, `hsl()`/`hsla()` or theme tokens (`primary`, `secondary`, `accent`, `success`, `warning`, `danger`, `info`, `surface`, `wash`, `border`, `clear`). |
| `containerBackground` | `true` asks the host to paint the background with WidgetKit's `.containerBackground(for: .widget)` using `GenuiWidgetBackgroundView`; `GenuiWidgetView` then leaves it transparent. Default `false`: the view paints `background` itself. |
| `view` | Default view for families without their own: `{items, gap?, background?}` or an items array. |
| `views` | `{"small": …, "medium": …, "large": …}` per-family views (same shape as `view`); each may override `items`, `gap` and `background`. |
| `items` | v1 default items (used when `view`/`views` do not supply items). |

Nodes (`type`):

- **v1 subset** — `text`, `row`, `col`, `grid`, `card`, `stat`, `badge`, `callout`, `keyvalue`, `list`, `divider`,
  `spacer` (same fields and aliases as GenuiKit).
- **`image`** — `src`/`id`/`path`/`source`/`image` (required), `alt`, `circle`, `width`, `height`, `fit` (`fill`/`fit`),
  `cornerRadius`. **`avatar`** — `src`/`image`/`id`, `name`/`label`, `size` (default 36): a circular image crop whose
  missing-image placeholder shows the name's initial.
- **`glyph`** (aliases `icon`, `symbol`) — a rounded-square glyph tile: `name`/`symbol`/`icon` (SF Symbol) or
  `emoji`/`text`/`glyph` (emoji string), optional `tone`, `size` (tile edge 20–96, default 56 regular / 44 small; glyph
  point size when `tile` is false), `radius`/`cornerRadius` (default ~29% of the edge), `tile` (default true; `false`
  draws a bare glyph), `label`/`alt`. The tile is a light white wash with a bold tone-coloured glyph (dark ink for
  neutral/warning).
- **`card`** (aliases `tile`, `panel`) — a nested translucent-white tile (theme `tileFill` 12% + `tileBorder`, corner
  ~14, padding 10–12) with optional `title`, `eyebrow`, `tone`. Regular `stat`s inside a card/tile become compact
  horizontal rows (big value + small-caps label, 26/24 semibold).
- **`ring`** (alias `gauge`) — `value`/`total` (or `percent`, or `progress` as a 0–1 fraction), `label`, `tone`, `size`
  (32–180, default 72), `thickness`/`lineWidth` (2–20, default 8), `text` (centre override; default is the percent).
- **`bar`** — `value`/`total` (same aliases), `label`, `tone`, `height` (clamped to 10–18, default 11), `showValue`
  (default: true when a label is given). **`progress`** maps to `ring` when `variant` is `ring`, otherwise `bar`.
- **`spark`** — `values` (or `data`/`points`, 2–30 numbers), `label`, `tone`, `height` (respected 18–72; default 44
  regular / 32 small).
- **`button`** — `label`, `icon` (SF Symbol), `id`, `action`/`name` (validated `[A-Za-z0-9_.-]{1,64}`; falls back to
  `id`), `payload` (object), `tone`, `style` (`filled` default, `outline`, `plain`), `disabled`/`enabled`.
- **`toggle`** (alias `switch`) — `label`, `value`/`on`/`checked` (initial state, default false), `id`, `action`/`name`,
  `payload`, `tone`, `disabled`/`enabled`. Pressing sends the flipped state.

`GenuiWidgetAction` carries `id`, `name`, `payload`, `kind` (`.button`/`.toggle`) and `value` (the toggle's new
state); for toggles the payload also gets `"value": <bool>`. `GenuiWidgetSpec.parse(_:)` / `.parse(json:)` read a
snapshot; `GenuiWidgetReader().spec(_:)` reads an already-decoded `GenuiWidgetValue`.

Limits are the widget's own and smaller than a block's: 40 nodes, depth 4, 200-char strings, 8 list/key-value items,
30 spark points, 6 grid columns, 64 KB raw JSON, 512-char image sources, 8 gradient stops, 16 payload keys. Unknown
or unsupported node types drop silently; malformed nodes drop; the rest draws.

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
`ImageRenderer` so every view lays out and paints without a trap. `GenuiWidgetTests` covers the widget model (decode,
backgrounds, per-family views, images, figures, actions) and draws the widget-safe views the same way
(`GENUI_WIDGET_SNAPSHOT_DIR=/tmp/genui-widget swift test` keeps the macOS PNGs for a look).

## Credits

A Swift port of genui (Generative UI for Pi Roam) — see `NOTICE` for the full credit line and its upstream
dsh-genui (MIT, Copyright (c) 2026 dsh-external).
