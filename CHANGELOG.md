# Changelog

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
