# Changelog

## 0.6.0 — GenuiWidget icon tiles, nested tiles, radial glow backgrounds

- **`glyph` node** (aliases `icon`, `symbol`) — first-class rounded-square glyph tile: SF Symbol names or emoji
  strings (`name`/`symbol`/`icon`/`emoji`/`text`/`glyph`), optional `tone`, `size` (20–96; default 56 regular / 44
  small; glyph point size when `tile` is false), `radius`/`cornerRadius` (default ~29% of the edge), `tile` (default
  true) and accessibility `label`/`alt`. Renders a light white-wash tile with a bold tone-coloured glyph (dark ink for
  neutral/warning), or a bare glyph with `tile: false`.
- **Nested tiles** — `card` now draws as a translucent-white tile (`theme.tileFill` 12% + `theme.tileBorder`, corner
  ~14, padding 10–12); `tile`/`panel` are title-less aliases. Regular `stat`s inside a card/tile switch to a compact
  horizontal value + small-caps label row (26/24 semibold), so stacked metrics fit a medium widget. `GenuiWidgetTheme`
  gains `tileFill`/`tileBorder` (default white 12%/18%).
- **Radial glow and layered backgrounds** — `background` supports `{"type":"radial","center","radius","stops"}`
  (centre normalised, negative/over-1 allowed for off-edge glows; radius is a multiple of the longest side, default
  1.05) and `{"type":"layers","layers":[bottom,…,top]}` (or a bare background array, depth 3). `GenuiWidgetBackgroundView`
  paints layered gradients/glows/images in order. Linear gradients keep 8-stop support.
- **Typography** — `display` and `h1` are heavy (800), hero stats 40 heavy / 36 compact, regular 29 / 26 semibold,
  in-tile regular 26 / 24 semibold, labels small-caps semibold.
- **Sparks** — requested heights are respected (clamped 18–72; default 44 regular / 32 small) so medium manifests with
  a 26pt spark under the hero fit; `tone: "neutral"` sparklines draw in primary ink.
- **Compact buttons** — smaller label/padding in `.small` (12pt, 10/5 padding) so the two-line quiz question and three
  options fit the small widget.
- **Tests/fixtures** — `Fixtures/v2-fidelity-06.json` carries the actual five resolver-output specs from
  dev-widget-examples (Bugün/İlerleme/Yol seçimi/Seri/Sayaç, all 15 family layouts); model tests decode them with zero
  dropped nodes and assert glyph/card/radial/spark details; preview tests render all 15 family layouts plus contact
  sheets. Mac `swift test`: 134 GenuiKit + 37 GenuiWidget tests pass, 0 failures.

## 0.5.0 — GenuiWidget visual fidelity (widget-scale typography, figures, badges)

- **Widget typography scale** — text sizes now match Home Screen widget reading rather than body copy: `display` 36
  bold, `h1` 28 heavy, `h2` 23 semibold, `h3` 19 semibold, `body` 16, `muted` 14, `caption` 12 (tracking tuned for
  display/h1; big numbers monospaced-digit); `GenuiWidgetTextStyle` point sizes updated to match (largeTitle 40,
  title 36, title2 28, title3 23, headline 19, body 16, footnote 14, caption 12, caption2 11.5). `.small`/compact
  steps the big sizes down ~10% and tightens gaps.
- **Stats** — hero values 40pt heavy (36 compact, tight tracking, monospaced digit), regular values 29pt semibold (26
  compact), labels small-caps `caption2` semibold secondary, deltas 13pt semibold, stat sparklines 18–24pt; non-greedy
  stat width so `row justify:between` columns sit at the opposite edge.
- **Badges** — filled capsules with tone colour at 0.32 opacity, a hairline tone stroke, 12pt semibold text, inline
  icon, 10/4 padding; accent/info/success/neutral text in primary ink for contrast on tone-coloured backgrounds,
  warning/danger in their tone.
- **Bars** — height clamped to 10–18pt (default 11), 0.16 translucent track with hairline, tone fill with a light top
  gloss, caption label + semibold monospaced-digit value row.
- **Rings** — default 72/8 (size/thickness respected up to 180/20), 0.16 translucent track, tone fill with round cap,
  centre text scaled with the ring (`size × 0.34`, heavy, monospaced digit), caption label below.
- **Sparks** — visible height 44–56pt (32–48 compact; requested height clamped), tone stroke 2.2–2.8 with a light core
  and a vertical gradient area fill; sorted flat-series centring kept.
- **Cards/callouts/lists/key-value** — 10–12pt card/callout padding, 16pt semibold card titles, 14pt body/key-value
  rows with semibold values, 14pt lists, thicker divider hairline.
- **Padding/family** — `GenuiWidgetView` gains `contentPadding` (default `0`: WidgetKit's 16pt content margins are the
  outer padding; hosts using `.contentMarginsDisabled()` can pass 16). `GenuiWidgetFonts` gains `font(size:weight:)`
  so hosts keep their custom face at hero and ring-centre sizes; `.named(_:)` and `.system` implement it.
- **Tests** — `GenuiWidgetV2PreviewTests` renders the chief-widgets v2 manifests (Bugün, İlerleme, Yol seçimi, Seri,
  Sayaç) at real small/medium/large sizes with a mock Pim header and 16pt margins for visual checks; bar-height clamp
  and typography scale tests added. Mac `swift test`: 134 GenuiKit + 31 GenuiWidget tests pass.

## 0.4.0 — GenuiWidget (widget-safe target, v2 widget schema)

- **New target + product `GenuiWidget`** — the widget-safe slice of Genui in its own library (`import GenuiWidget`,
iOS 17+/macOS 14+, SwiftUI + Foundation only, no UIKit/AppKit/WidgetKit/AppIntents): `GenuiWidgetSpec`,
`GenuiWidgetNode`/`GenuiWidgetBody`, `GenuiWidgetReader`, `GenuiWidgetView`, `GenuiWidgetBackgroundView`,
`GenuiWidgetTheme`, `GenuiWidgetAction`. `GenuiKit` is unchanged.
- **Model** — v1 widget subset moved over (`text`, `row`, `col`, `grid`, `card`, `stat`, `badge`, `callout`,
`keyvalue`, `list`, `divider`, `spacer`) plus limits (`GenuiWidgetLimits`: 40 nodes, depth 4, 200-char strings, 8
list/key-value items, 30 spark points, 64 KB raw JSON). `GenuiWidgetSpec.parse(_:)` / `.parse(json:)` decode JSON;
`GenuiWidgetValue` stays `Codable` for App Group snapshots.
- **Backgrounds** — per-spec `background` as a solid colour, linear gradient (stops with locations + CSS-style
`angle` or named `direction`) or a host-resolved image (`src`/`id`, overlay, opacity, fit). Colours accept hex,
`rgb()`/`rgba()`, `hsl()`/`hsla()` or theme tokens (`accent`, `success`, `surface`, `wash`, …). `containerBackground`
tells the host to paint it with WidgetKit's `.containerBackground(for: .widget)` via `GenuiWidgetBackgroundView`;
otherwise `GenuiWidgetView` paints it itself.
- **Per-family views** — `views: { small?, medium?, large? }` with `items`/`gap`/`background` overrides and fallback
`view` (then v1 `items`); `GenuiWidgetView(spec:family:compact:theme:images:onAction:)` takes the family and defaults
`compact` for `.small`.
- **Images** — `image` node resolved by the host's `(String) -> Image?` closure (placeholder when missing), square
corners/`circle` crop/fit/size, and `avatar` as a circular crop whose placeholder shows the name's initial.
- **Figures** — `ring` (progress ring with value/total, label, tone, size, thickness, centre text), `bar` (progress
bar with label, trailing percent, tone, height) and `spark` (Canvas sparkline from 2–30 values); `progress` maps to
`ring`/`bar` by `variant`.
- **Actions** — `button` and `toggle`/`switch` nodes hand a `GenuiWidgetAction` (`id`, validated `name`, bounded
`payload`, `kind`, toggle `value`) to the host's `(GenuiWidgetAction) -> Void` handler; disabled without a handler, a
valid action name or when marked disabled; minimal pressed/disabled states, no animation. The package only calls the
handler — AppIntents / App Group queue stay with the host.
- **Theme** — `GenuiWidgetTheme` (accent/success/warning/danger, surface, wash, border, cornerRadius, fonts) via
`theme:` or `.genuiWidgetTheme(_:)`; `GenuiWidgetFonts.system` / `.named(_:)`.
- **Tests** — 26 new (`GenuiWidgetTests`): 17 model/decode tests for every new type, background form, family
fallback, action/payload validation and reader bounds, plus 9 `ImageRenderer` smokes (macOS/iOS) for v1 subset,
backgrounds, family views, images/placeholders, figures, buttons/toggles and theme, and sparkline flat-series point
bounds. Existing `GenuiKitTests` untouched.
- README updated with GenuiWidget usage and the v1+v2 widget schema.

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
