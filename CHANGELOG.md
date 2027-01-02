# Changelog

## 0.3.0 — wave 4 (interactions, phases 0–2)

- **Core** — `GenuiAction` (press `id`, validated `name`, ordered `payload`, `origin`),
  `GenuiActionOutcome` / `GenuiActionHandler` (`async -> .sent | .failed(text)`), `GenuiActText` (a port of the web
  plugin's `actText`, golden vectors from `web/act.ts`), payload builders (including Pim's `label` line for
  checkbox/switch/radio), action-name validation `[A-Za-z0-9_.-]{1,64}`, `GenuiBlockKey` (`itemId/fenceIndex:djb2(raw)`),
  `GenuiInteractionStore` / `GenuiInteractionController` (fields, answers, defaults, submit registry, hidden keys,
  in-flight lock, failure + Retry, local grading), date-picker validation, link classification, and a Swift port of
  the plugin's safe-math/computed fields (evaluation, formatting, `{{id}}` templates, `{$computed: id}` cells).
- **Local types (5)** — `tabs`, `accordion`, `popover`, `copy` (clipboard + preview) and `link` (validated external /
  file targets, host hook `.genuiOpenLink`).
- **Value/submit types (12)** — `button`, `choices`, `input`, `textarea`, `editor`, `select`, `segmented-control`,
  `date-picker`, `slider` (300 ms trailing debounce on release), `checkbox`, `radio`, `submit` (local radio-only
  grading with answer/explanation + Start over, or `{answers, fields?, total, answered}` payload; password inputs are
  never drawn, stored or sent).
- **State** — `GenuiView` takes `itemID` / `fenceIndex` for content-keyed state; `.genuiInteractionStore(_:)` /
  `.genuiState(_:)` shares one store; `when` / `enableWhen` now read block state; computed templates resolve into the
  drawn block.
- Tests: 133 (up from 101) — decode, actText golden vectors, payloads, state, submission registry, local grading,
  computed vectors/templates, slider debounce, link/date validation, and `ImageRenderer` smokes for every interaction
  fixture and state.
- **Not yet (phase 3)** — `switch`, field-level own actions (`input`, `textarea`, `select`, `segmented-control`,
  ungrouped `checkbox`/`radio`), `choices` local-only/action distinctions beyond the current disabled note,
  persistence (LRU 200 + debounce/flush), haptics, `quiz`/`entity-card` actions.

## 0.2.0 — wave 3 (figures, charts and social cards)

Native display components, no web view, no dependencies, no network:

- **`blocks`** — cell rows with lanes (`columns`), gaps (`null`), `fill` / `outline` / `plain` variants, row and cell
  colours, cell tones and sub-captions, with WCAG readable ink for opaque fills.
- **`chart`** — `bars` (vertical, `horizontal`, grouped and `stacked`), `line` and `donut` drawn with SwiftUI shapes
  and text; nice 1/2/5 ticks, sampled x labels, series alignment across categories, per-datum/series colours and the
  spec's `palette`.
- **`plot`** — mathematical functions of x via a Swift port of the plugin's safe expression grammar (whitelisted
  functions and constants, implicit single-letter parameters, no `eval`), `line` / `area` / `scatter`, auto or given
  y-range, grid, ticks, legend and the declared parameter values.
- **`entity-card`** — monogram or image placeholder, description, metadata facts, source label. `actions` are decoded
  and kept in the model for wave 4, not drawn yet.
- **`x-post`** — thread cards with verbatim text and coloured URLs/mentions/hashtags, quoted post, image placeholders
  and X's weighted character counter (approximated).
- **`linkedin-post`** — feed card with the estimated “see more” fold (expands locally), image placeholders, action row
  and fold note.

Also: decode aliases, limits, media-URL and colour validation per the plugin's `guard.ts`; `GenuiLimits` additions;
fixtures and tests for the new types (87 tests, up from 66); README updated.

`quiz` remains a named placeholder: answering is stateful interaction (and may carry an action), left for wave 4.

## 0.1.0 — waves 1 + 2

Layout and display families: `text`, `row`, `col`, `grid`, `card`, `stat`, `list`, `table`, `callout`, `badge`,
`keyvalue`, `divider`, `spacer`, `arrow`, `hero`, `progress`, `avatar`, `timeline`, `steps`, `breadcrumb`, `icon`,
`code`, `json`, `diff`, `file-tree`.
