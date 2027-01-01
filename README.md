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

`GenuiActionHandler` / `.genuiAction(_:)` is the hook a host passes for the interaction components (still to come);
the display components never call it.

## Components

**Native (31)**

| Family | Components |
|---|---|
| Layout | `text` `row` `col` `grid` `card` `divider` `spacer` `arrow` `hero` |
| Display | `stat` `badge` `progress` `list` `table` `keyvalue` `avatar` `timeline` `file-tree` `steps` `breadcrumb` `diff` `json` `code` `callout` `icon` |
| Figures & charts | `blocks` `chart` `plot` |
| Cards & previews | `entity-card` `x-post` `linkedin-post` |

`blocks` draws cell rows, lanes and matrices with the plugin's readable-ink luminance rule. `chart` draws bars
(vertical, horizontal, grouped, stacked), lines and donuts with nice 1/2/5 ticks, the spec's palette and
per-point/per-series colours. `plot` evaluates the plugin's safe math grammar in Swift (no `eval`, whitelisted functions,
parameters at their declared values) and samples the curves.

`entity-card`, `x-post` and `linkedin-post` are static cards: no image is ever fetched, so an image URL becomes a
neutral placeholder tile and a person becomes a monogram. Post text is verbatim (no Markdown), with URLs, mentions and
hashtags coloured; X's counter approximates twitter-text's weights (URL 23, CJK/emoji 2) and LinkedIn's fold is the
plugin's estimate. The LinkedIn post folds and opens locally; entity-card `actions` are kept in the model for the
interaction wave and are not drawn yet.

**Named placeholder (31)**: `carousel`, `image`, `image-group`, `compare`, `audio`, `video`, `echart`, `map`,
`mermaid`, `diagram`, `svg`, `scene3d`, `quiz` — its answering is interaction (and may carry an action), so it stays
named for wave 4 — and the interaction family (`button`, `choices`, `input`, `textarea`, `editor`, `select`,
`segmented-control`, `date-picker`, `slider`, `checkbox`, `switch`, `radio`, `submit`, `tabs`, `accordion`, `popover`,
`copy`, `link`).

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
1 000 `"type"` markers), the same `when` / `enableWhen` conditions, media-URL policy and colour validation. Table objects read their keys by the plugin's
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
