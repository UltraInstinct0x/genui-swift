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

`GenuiActionHandler` / `.genuiAction(_:)` is the hook a host passes for the interaction components (wave 3); the
display components never call it.

## Components

**Native (25)**

| Family | Components |
|---|---|
| Layout | `text` `row` `col` `grid` `card` `divider` `spacer` `arrow` `hero` |
| Display | `stat` `badge` `progress` `list` `table` `keyvalue` `avatar` `timeline` `file-tree` `steps` `breadcrumb` `diff` `json` `code` `callout` `icon` |

**Named placeholder (37)**: `carousel`, `image`, `image-group`, `compare`, `audio`, `video`, `blocks`, the charts
(`chart`, `echart`, `plot`, `map`), the figures (`mermaid`, `diagram`, `svg`, `scene3d`, `quiz`, `entity-card`,
`x-post`, `linkedin-post`) and the interaction family (`button`, `choices`, `input`, `textarea`, `editor`, `select`,
`segmented-control`, `date-picker`, `slider`, `checkbox`, `switch`, `radio`, `submit`, `tabs`, `accordion`, `popover`,
`copy`, `link`).

## Reading a block

`GenuiFence.parse(_:)` (`Result`-like `Parsed`: `.spec`, `.empty`, `.writing`, `.invalid(reason)`) mirrors the plugin's
repair: the same field aliases (`text`→`content`, `columns`→`cols`, `items`→`diffs`, `steps`/`items` for steps,
`icon`→`name`, `label` for a file-tree row's `name`, …), the same limits (`GenuiLimits`: 200 nodes, depth 8, 2000-char
strings, 12 grid columns, 50×12 tables, 60 spark points, 12 000-char code, 32-deep JSON, 6-deep file trees, 24 steps,
timeline items, diffs, 12 breadcrumb items), the same `when` / `enableWhen` conditions. Unknown types stay as a named
placeholder; nodes missing what their type needs are dropped; empty containers are dropped.

## Tests

```sh
swift test
```

Fixtures are the plugin's own component examples (`components.ts`), each read from JSON and drawn once through
`ImageRenderer` so every view lays out and paints without a trap.

## Credits

A Swift port of genui (Generative UI for Pi Roam) — see `NOTICE` for the full credit line and its upstream
dsh-genui (MIT, Copyright (c) 2026 dsh-external).
