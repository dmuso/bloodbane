# Bloodbane

A declarative view framework for games written in [Blood](https://blood-lang.org/).

Bloodbane is a small, renderer-agnostic library that gives Blood game engines
one UI API: panels, labels, buttons, toggles, single-line text fields, progress
bars and smooth transitions. Views describe UI from application state and
receive messages; engine adapters own the host loop, input translation and
drawing. Bloodbane has no dependencies beyond Blood's `std`, no wall clock and
no hidden globals, so the same input sequence produces the same messages, the
same rectangles and the same pixels.

Bloodbane targets **Blood 0.0.29** only.

## Engine demos

<!-- BEGIN:DEMOS -->
### Bloody

![Bloody demo: Bloodbane controls in the Bloody engine](docs/media/bloody-demo.gif)

Bloodbane controls rendered through Bloody's 2D `Draw2D` renderer.

### Bloodshot

![Bloodshot demo: Bloodbane controls in the Bloodshot engine](docs/media/bloodshot-demo.gif)

Bloodbane controls rendered through Bloodshot's 2D stage.
<!-- END:DEMOS -->

The gated demos (`make e2e`) render the same `demos/shared` timeline: panel,
labels with left/center/right alignment and fitted truncation, primary and
secondary buttons, a disabled button, an active toggle, focus ring, fields
with placeholder, typing, caret blink, blur and drag selection, progress bar,
pulse animation and theme tokens. Every runner owns its own `Ui<Msg>` and
asserts the scripted end state (`save=1`, `cancel=1`, `disabled=0`, `sound=on`,
`name=Bloodbane`, `filter=panel`, selection/blur/placeholder/caret seen,
progress 100%, `checks=passed`).

OrcBlood consumer source is retained in `demos/orcblood` and
`pkg/adapters/orcblood`, pinned to OrcBlood's Blood 0.0.26 toolchain. It is
non-gating and expected to fail until OrcBlood moves to Blood 0.0.29. The
historical `docs/media/orcblood-demo.gif` is kept as an artifact and is not
refreshed by `make e2e` or emitted into the demo block above.

## Quick start

Bloodbane is a root Blood package named `bloodbane` (`caps: []`, `deps: []`).
Consume it from another workspace as a member, `.Path` or pinned `.Git`
dependency, plus the named adapter package for your engine (for example
`bloodbane_bloody`).

All UI is declared in a `view` function that takes the current app state and
a `bloodbane.Ui<M>` builder, and all state changes flow back through messages
handled by an `update` function. The state parameter is named `game` (not
`app`) so it does not shadow the `app` namespace and make `app.Msg` resolve as
a field on the state. A minimal app:

```blood
namespace app

enum app.Msg {
	Save
	Cancel
	NameEdited(str)
}

struct app.App {
	name: str = ""
	status: str = "Ready."
}

fn app.view(game: app.App, mut ui: bloodbane.Ui<app.Msg>) {
	ui.column(gap: 12.0f32, padding: bloodbane.Insets.all(24.0f32)) { mut ui =>
		ui.label("Example", size: 22.0f32)
		ui.field("(empty)", game.name) { move ev => app.Msg.NameEdited(ev.text.clone()) }
		ui.row(gap: 8.0f32) { mut ui =>
			ui.button("Cancel", app.Msg.Cancel)
			ui.button("Save", app.Msg.Save)
		}
	}
}

fn app.update(mut game: app.App, move msg: app.Msg) {
	match msg {
		app.Msg.Save => {
			game.status = "Saved"
		},
		app.Msg.Cancel => {
			game.name = ""
			game.status = "Cancelled"
		},
		app.Msg.NameEdited(text) => {
			game.name = text
			game.status = "Editing"
		},
	}
}
```

Create the retained `Ui<Msg>` once per screen (or per screen instance), then
advance and paint it each frame:

```blood
let theme = bloodbane.Theme.dark()
let ui: bloodbane.Ui<app.Msg> = bloodbane.Ui.new(theme, 640.0f32, 360.0f32)
let game = app.App {}

// Each frame, from the engine's update/step phase:
ui.advance(input, metrics, mut game, app.view, app.update)

// Later in the frame, from the engine's draw phase:
let painter = bloodbane_bloody.painter(draw, font)
ui.paint(mut painter)

// Optional: resize the viewport, and read counters from the last advance.
ui.resize(800.0f32, 450.0f32)
let stats = ui.stats()
```

`Ui<M>` is created with `let` (not `let mut`); the lifecycle methods are
`bloodbane.Ui.new(theme, width, height)`, `ui.advance(input, metrics, mut game, view, update)`,
`ui.paint(mut painter)`, `ui.resize(width, height)` and `ui.stats()`.
`advance` uses the metrics passed there for layout and for preparing cached
paint fitting and caret/selection geometry; `paint` draws from those caches and
still reads the painter's `text_center_offset`. Keep the `advance` metrics and
the painter's metrics consistent, and bump `UiInput.metrics_epoch` when fonts
or scale change. `demos/shared/demo.blood` contains a complete screen using
every component.

### How a frame works

- **`view` is pure and runs once per frame.** `ui.advance` calls `view` a
  single time per frame, building the node tree from the app state passed in.
  `view` never mutates app state; interactions emit messages through the
  closures supplied to `ui.button`, `ui.toggle` and `ui.field`.
- **Messages are delivered FIFO.** After the view pass and layout, queued
  messages are delivered to `update` in emission order (tree order within a
  frame). State changed by `update` is visible to the next frame's `view` and
  paint.
- **One-frame lag for app-state visuals.** Pointer input is hit-tested against
  the previously painted tree, so clicking hits what the user saw last frame;
  a node created this frame receives no current-frame pointer event, and events
  for removed nodes are dropped. Hover/press animation, focus, caret,
  selection and drag feedback, and text edits within the visited field are
  painted from the tree built this frame, so they appear immediately. Labels,
  counters and other visuals derived from app state updated by `update` appear
  on the next frame, and field focus/caret/selection snapshots reported via
  `FieldEvent` lag one frame (see [Fields and `FieldEvent`](#fields-and-fieldevent)).
- **Paint draws from caches prepared in `advance`.** After the view pass and
  layout, `advance` prepares per-node truncated display text and field
  caret/selection geometry using the metrics passed there. `ui.paint` is
  read-only: it walks the retained tree, draws cached fit strings and cached
  caret/selection geometry, and still reads the painter's `text_center_offset`
  for button and field vertical centring. It performs no layout, text fitting,
  cloning, truncation or `text_width`/caret remeasurement.
- **No state, keys or rectangles for ordinary widgets.** Identity is the
  widget's structural position in the view (parent path plus ordinal), and
  Bloodbane retains interaction and layout state across rebuilds.
- **Tags for lists and reordering.** When a list can insert, remove or reorder
  items, wrap each item in `ui.tag(id)` or `ui.tag_str(key)` so retained state
  (focus, caret, selection, pressed state, layout cache) follows the tag rather
  than the position. Tag scopes emit no layout node: the tag consumes one
  identity ordinal in its parent and its children remain layout children of
  that parent. String keys are hashed with FNV-1a internally. Reconciliation
  matches old children through a per-parent sibling cursor, so static-order
  builds stay O(1) per child; when a positional or tagged reorder breaks the
  cursor, a lazily built sorted per-parent index resolves that parent's matches
  in O(N log N) with O(log N) lookups and per-path group cursors. Duplicate
  tags remain deterministic and match the first unmatched old sibling with that
  path; keep tags unique for stable identity.

## API reference

### Builder methods

All methods live on `bloodbane.Ui<M>` and append to the current scope; the
handle passed to container bodies is the same `Ui<M>`. Options are trailing
options-struct parameters, so labeled calls fill fields of that struct
(`ui.column(gap: 12.0, padding: ...)`, `ui.label("x", size: 22.0)`,
`ui.button("Save", Msg.Save, kind: bloodbane.ButtonKind.Primary)`). Scalar
arguments (`text`, `value`, `on_click`, `on_event`) are positional.

| Method | Shape | Behaviour |
| --- | --- | --- |
| `ui.column` | `(opts: bloodbane.ColumnOpts = {}) { mut ui => ... }` | Vertical flex container. |
| `ui.row` | `(opts: bloodbane.RowOpts = {}) { mut ui => ... }` | Horizontal flex container. |
| `ui.panel` | `(opts: bloodbane.PanelOpts = {}) { mut ui => ... }` | Painted column container (`theme.panel`, `theme.radius` by default). |
| `ui.label` | `(text: str, opts: bloodbane.LabelOpts = {})` | Single-line label; truncates with an ellipsis when wider than its laid-out rect and honours `TextAlign`. |
| `ui.button` | `(label: str, on_click: M, opts: bloodbane.ButtonOpts = {})` | Pushes `on_click` when clicked by pointer release inside after a press inside, or by `enter`/`space` while focused. Disabled buttons never activate or focus. |
| `ui.toggle` | `(label: str, on: bool, on_click: M, opts: bloodbane.ButtonOpts = {})` | Button whose active fill follows `on`; pushes `on_click` on activation. |
| `ui.field` | `(placeholder: str, value: str) { move ev => ... }` | Single-line text field with default options; handler receives a `FieldEvent` and returns `M`. |
| `ui.field_with` | `(placeholder: str, value: str, opts: bloodbane.FieldOpts) { move ev => ... }` | Field with explicit options, e.g. `ui.field_with("(empty)", app.name, max_len: 24, font_size: 14.0) { ev => ... }`. |
| `ui.progress_bar` | `(value: f32, opts: bloodbane.ProgressOpts = {})` | Clamped fill (`0..=1`; non-finite is `0`) using theme progress tokens. |
| `ui.tag` | `(id: u64) { mut ui => ... }` | Identity scope for reorderable lists; no layout node. |
| `ui.tag_str` | `(key: str) { mut ui => ... }` | String-keyed identity scope (FNV-1a); no layout node. |

Options-struct fields default to sensible values. Every struct declares its
own layout fields so labeled arguments work per method:

- **Containers (`ColumnOpts`, `RowOpts`, `PanelOpts`):** `gap: f32 = 0`,
  `padding: Insets = {}`, `width`/`height`/`basis: Dimension = .Auto`,
  `grow: f32 = 0`, `shrink: f32 = 1`, `margin: Insets = {}`,
  `justify: Justify = .Start`, `align: Align = .Stretch`,
  `align_content: Align = .Stretch`, `wrap: Wrap = .NoWrap`,
  `min_width`/`max_width`/`min_height`/`max_height: Option<f32> = .None`,
  `align_self: Option<Align> = .None`. `PanelOpts` adds
  `color: Option<Color> = .None` (`theme.panel`) and
  `radius: Option<f32> = .None` (`theme.radius`).
- **`LabelOpts`:** `size: f32 = 0` (`theme.font_size`),
  `color: Option<Color> = .None` (`theme.text`),
  `align: TextAlign = .Start`, plus the leaf layout fields `width`/`height`/
  `basis`, `grow`, `shrink`, `margin`, min/max sizes and `align_self`.
- **`ButtonOpts`:** `kind: ButtonKind = .Secondary`, `font_size: f32 = 0`
  (`theme.font_size`), `radius: Option<f32> = .None`, `enabled: bool = true`,
  plus the leaf layout fields.
- **`FieldOpts`:** `max_len: u64 = 0` (unlimited), `font_size: f32 = 0`,
  `radius: Option<f32> = .None`, `enabled: bool = true`, plus the leaf layout
  fields.
- **`ProgressOpts`:** `track: Option<Color> = .None` (`theme.progress_track`),
  `fill: Option<Color> = .None` (`theme.progress_fill`),
  `radius: Option<f32> = .None`, plus the leaf layout fields.

### Value types and enums

- **`Insets`** — `left`, `top`, `right`, `bottom: f32 = 0`; constructors
  `Insets.all(value)`, `Insets.xy(x, y)`, `Insets.ltrb(left, top, right, bottom)`.
- **`Dimension`** — `.Auto` (intrinsic size), `.Fixed(v)` (logical units),
  `.Percent(p)` (percent of the container's inner size).
- **`Align`** — `.Start`, `.Center`, `.End`, `.Stretch`.
- **`Justify`** — `.Start`, `.Center`, `.End`, `.SpaceBetween`,
  `.SpaceAround`, `.SpaceEvenly`.
- **`Wrap`** — `.NoWrap`, `.Wrap`.
- **`TextAlign`** — `.Start`, `.Center`, `.End`.
- **`ButtonKind`** — `.Primary` (accent fill) or `.Secondary` (`theme.control`
  fill; active toggles use the accent fill).

### Sizing and layout

Layout is CSS-style flexbox over the declarative tree. Sizes are border-box;
the implicit root uses the `Ui` bounds as its border box and ignores its own
width/height/margin/basis. `Percent(p)` resolves against the container's inner
size. Containers support row/column flow, wrapping, `gap`, `padding`, `margin`,
`grow`, `shrink`, min/max constraints, `justify`, `align`, `align_content` and
`align_self`.

Intrinsic sizes while a dimension is `Auto`:

- **Label** — measured text width and line height (`text_center_offset * 2`);
  an empty auto-sized label keeps line height with zero width.
- **Button / toggle** — label width plus `2 * theme.field_pad_x`, height at
  least `24.0` or the line height.
- **Field** — widest of value and placeholder plus `2 * theme.field_pad_x`,
  height at least `24.0` or the line height.
- **Progress bar** — no intrinsic size (measures zero); give it a fixed
  `width`/`height` in its options or size it through its container.

Wrapping containers (`wrap: .Wrap`) compute intrinsic cross size by breaking
children into lines and summing each line's cross maximum plus line gaps. Line
breaking uses the resolved-main rules: the container's effective `basis` when
non-`.Auto` (applied along the parent's main axis), otherwise its
`width`/`height`. Fixed values are clamped; percent values resolve against a
definite ancestor or root bounds; an auto-stretched main size resolves to the
parent's cross size; with no definite main size, the sum of child main sizes is
used. Children's main sizes use fixed, percent, basis and intrinsic rules.

Wrapping containers settle intrinsic cross size against the inner main size
actually assigned by arrangement. When the arranged main differs from the size
used during measurement — for example `Percent` inside a content-sized parent,
auto-stretch inside a wrap parent, or flex `grow`/`shrink` redistribution —
layout remeasures just that wrap with the arranged main size and re-runs
measure/arrange for affected ancestors, bounded to a fixed number of settle
rounds. Wraps whose arranged main matches their measurement, and unrelated wrap
branches, are not remeasured.

A widget whose width and height are both fixed ignores its text for layout:
changing a fixed-size field's value or a fixed-size button's label keeps the
rect and performs no layout work. Fixed-size widgets still refresh cached paint
fitting when their text or font size changes or `metrics_epoch` is bumped,
without running layout. Fixed dimension inputs also sanitize negative/NaN
values to finite geometry.

### `UiInput`

`bloodbane.UiInput` is the per-frame input value passed to `ui.advance`.
Pointer coordinates are logical units in the `Ui` bounds (origin top-left).
`bloodbane.UiInput.empty()` returns the all-default value: no keys, text,
buttons or `dt`, with pointer coordinates `(0, 0)`. The pointer at `(0, 0)` is
still hit-tested for hover, so an empty input can hover a control at the
origin; callers that want idle frames without hover should pass the real
pointer position or park `pointer_x`/`pointer_y` off-screen (beyond the root
bounds, or non-finite, which hits nothing) instead of relying on `empty()`
alone.

| Field | Meaning |
| --- | --- |
| `pointer_x`, `pointer_y: f32` | Pointer position; non-finite positions hit nothing. Hit testing is cached when the pointer and retained geometry are unchanged. |
| `pointer_down: bool` | Pointer button currently held. |
| `pointer_pressed: bool` | Edge event for the frame the press began. |
| `pointer_released: bool` | Edge event for the frame the release occurred. |
| `dt: f32` | Elapsed seconds driving hover/press animations and caret blink; non-finite or non-positive values are ignored (caret dt clamps to `1.0`). App animations are stepped by the caller. |
| `typed: str` | Characters typed or pasted this frame, applied in codepoint order to the focused field in one batched visit. |
| `backspace: u32` | Deletion count applied after `typed` in the same batched edit. |
| `enter`, `space: bool` | Edge events that activate a focused, enabled button or toggle once per frame. |
| `tab`, `backtab: bool` | Edge events that move focus to the next/previous enabled focusable widget in pre-order, wrapping at the ends. |
| `escape: bool` | Edge event that clears focus. |
| `metrics_epoch: u64` | Changing it invalidates metric-dependent layout (text intrinsics) and cached paint fitting (truncation, caret and selection geometry); bump it when fonts, scale or text metrics change. Keep the metrics passed to `advance` and the painter metrics consistent. |

All boolean key flags are edge events for one frame: set them `true` only on
the frame the transition happens. Pointer clicks activate buttons on release
inside after a press inside; a press and release inside in the same frame also
clicks. A pointer press clears focus before choosing the pressed target; a
click on a field focuses it and places the caret at the nearest codepoint
boundary. Focus traversal visits enabled buttons, toggles and fields in
pre-order; `tab`/`backtab` mark focus as keyboard-driven (buttons and toggles
draw a focus ring), while pointer focus does not. Escape clears focus and
collapses field selection.

### Fields and `FieldEvent`

A field's handler closure runs during the visit while the closure is live; no
closure or message is stored on the node. `bloodbane.FieldEvent` carries:

- `text: str` — the field's text.
- `caret: u64`, `anchor: u64` — Unicode codepoint indices; selection spans
  `anchor..caret`.
- `dragging: bool` — pointer drag selection in progress.
- `focused: bool` — field currently holds focus.

A visit may invoke the handler **twice**: first for a pending report from the
previous frame's post-view interaction (focus, caret, anchor or dragging
change, including blur), with the current snapshot before this frame's text
edits; then, if text changed this frame, once with the edited text and caret.
Each invocation returns one message pushed in FIFO order.

- **Text edits are same frame and batched.** All `typed` codepoints (including
  pasted or multibyte text) are applied in order, then `backspace` deletions,
  against one loaded value in a single visit; the result is encoded once and a
  visit emits at most one edited-text `FieldEvent`, only if the value changed.
  Accepted edits collapse the selection and reset the caret blink. Insertions
  rejected by `max_len` are a no-op: no event is emitted and the text,
  selection, caret, anchor, blink phase and dragging state stay unchanged. A
  typed paste with no backspace on a collapsed field already at `max_len` is
  rejected before loading the codepoint edit scratch, so it allocates nothing
  even on the first edit attempt. Unfocused or disabled fields ignore `typed`
  and `backspace`.
- **Selection/caret/focus snapshots lag one frame.** Click/drag/focus/blur
  state changes are scheduled after the view pass and reported on the next
  frame's visit. Pointer click places the caret; dragging selects either
  direction clamped to the field's inner rect; release keeps the selection.
- **Controlled value.** The field paints the value string built into the node,
  but the app owns the value: `update` must apply `ev.text` to app state. If
  `update` ignores or rejects `ev.text`, the next frame's `view` passes the old
  value back and the field reverts.
- **Caret and selection visuals.** The caret blinks with a 0.53 s half-period
  driven by `UiInput.dt` (reset on focus, click and accepted edits; solid while
  dragging). Selection uses `theme.selection`; focused fields use the accent
  fill. Horizontal text fitting, caret x and selection x geometry are cached
  during `advance` and painted read-only.

### `UiStats`

`ui.stats()` returns `bloodbane.UiStats` (`Copy`, `Eq`, `Show`) counters
recorded by the last `advance`, reset at the start of each `advance`; paint
does not change them. `nodes`, `nodes_reused`, `nodes_created`,
`layout_passes`, `nodes_measured`, `nodes_arranged` and `text_measures` are
`u64`; `hit_visits` and `messages` are `u32` per-frame counts:

- `nodes` — nodes built this frame; `nodes_reused` and `nodes_created`
  partition them across reconciliation.
- `layout_passes` — `0` or `1`: whether arrangement ran. A clean frame skips
  the layout traversal entirely, so `layout_passes`, `nodes_measured`,
  `nodes_arranged` and `text_measures` all stay `0`.
- `nodes_measured`, `nodes_arranged` — nodes whose intrinsic size or
  parent-relative rect was recomputed.
- `text_measures` — `TextLayout.text_width` calls made during layout;
  paint-fitting cache preparation measurements are not counted.
- `hit_visits` — interactive nodes visited when the pre-view pointer hit test
  actually runs; `0` when the retained tree has no interactive nodes, or when
  the hit test is skipped because the cached unchanged-pointer hit target is
  reused (also `0` on the first frame, before any retained tree exists). A
  pointer move or press/release edge re-runs the hit test immediately; a layout
  run invalidates the cached target so the next advance re-runs it.
- `messages` — messages emitted this frame.

### Theme, Colour, Animation, Painter and TextLayout

`bloodbane.Theme.dark()` returns the default palette. Theme tokens:
`background`, `panel`, `overlay_panel`, `control`, `field`, `text`, `muted`,
`accent`, `focus_ring`, `selection`, `progress_track`, `progress_fill`,
`radius`, `font_size`, `field_pad_x`. Override theme fields via a `Theme`
value; widgets resolve colours, font sizes, radii and padding from the theme
when nodes are built. A `Ui` stores the theme passed to `Ui.new` for its
lifetime; build a new `Ui` to change the theme.

- **`Color`** — straight-alpha `r`, `g`, `b`, `a` with `Color.rgb`,
  `Color.rgba`, `Color.clear`, `Color.with_alpha`, `Color.scale_alpha` and
  `Color.mix` (clamped, non-finite sanitized).
- **`Anim`** — smoothstep transition with `Anim.at(value)`,
  `a.retarget(target, duration)` and `a.step(dt)`. Bloodbane's hover (0.10 s)
  and press (0.06 s) animations are built in; app animations such as progress
  or pulse are stepped by the caller.
- **`Painter`** — engine drawing surface: `rect(mut p, x, y, w, h, radius, color)`
  and `text(mut p, x, y, size, text, color)`, where `text` is left-aligned with
  `(x, y)` at the top-left of the line box. All values are logical units.
  `Ui.paint` draws pre-fitted text and cached caret/selection geometry; it
  never clones, truncates or measures text, but still calls
  `painter.text_center_offset` for button and field vertical centring.
- **`TextLayout`** — font metrics: `text_width(p, text, size)` and
  `text_center_offset(p, size)`. `text_width`, `caret_x`, `caret_index_at` and
  `truncate` are used during `advance` for layout and paint-cache preparation;
  `Ui.paint` reads `text_center_offset` from the painter at draw time.
  Bloodbane owns alignment, truncation, caret x/index, selection hit-testing
  and widget label centring on top of these primitives; the default `caret_x`,
  `caret_index_at` and `truncate` methods should not be overridden by adapters.
  Keep the metrics passed to `advance` and the painter's metrics consistent,
  and bump `metrics_epoch` when fonts, scale or metrics change.

## Performance and incremental layout

Bloodbane is designed for per-frame view declaration with retained state and
dirty-only layout:

- **Retained interaction state, strings and recycled arenas.** `Ui<M>`
  retains the last painted node tree, reconciled by identity path on each
  rebuild. Payload text is moved from matched old nodes when unchanged,
  truncated display strings and paint caches are retained, and node arenas,
  builder frame stack, match scratch and lazy reorder index, message queue,
  layout scratch, field edit scratch and paint-fit cache storage keep their
  capacity across frames. No closures or messages are stored on nodes:
  button/field handlers are invoked during the visit while their arguments are
  live.
- **View and paint still walk the tree.** `view` still declares nodes each
  frame, and `ui.paint` still walks the retained tree and draws every widget
  pre-order. What is skipped is layout work when layout inputs did not change;
  layout is dirty-driven, so a clean frame skips the layout traversal entirely
  (`layout_passes == 0`) and a small change touches only the affected path and
  its ancestors. `ui.paint` performs no layout, fitting, cloning, truncation,
  `text_width` or caret remeasurement: it draws cached fit strings and cached
  field caret/selection geometry.
- **Incremental, dirty-only layout.** A node is dirtied when it is new, its
  layout style changes, its measured text/size inputs change, or its children
  count, order or ordinals change (including tagged reorder). Measurement runs
  only on dirty branches; arrangement runs only where rects may change.
  Hover/press animation, caret blink, colour-only changes, identical rebuilds
  and fixed-size text edits (field value, button label) perform zero layout:
  `layout_passes`, `nodes_measured`, `nodes_arranged` and `text_measures` stay
  `0`. A root resize marks the root for arrangement without remeasuring text,
  and refreshes wrapping containers whose effective main-size context changed.
  Content-dependent wrap main contexts are settled after arrangement: only
  wraps whose arranged inner main differs from their measured main size are
  remeasured, in bounded settle rounds, and untouched wraps/unrelated branches
  stay clean. Settle measurement, arrangement and text work is counted in
  `nodes_measured`, `nodes_arranged` and `text_measures`; `layout_passes`
  remains `0` or `1`.
- **Cached intrinsic measurements.** Each node caches its measured intrinsic
  size (`intrinsic_w`/`intrinsic_h`); clean text nodes are not remeasured and
  incur no `text_width` calls during layout. Empty auto-sized labels keep line
  height (zero width), and auto-dimension buttons, toggles and fields measure
  their label, value or placeholder. Fixed-size widgets ignore their text for
  layout, so their intrinsic cache cannot go stale on text edits.
- **Parent-relative cached rects and cached hit target.** Nodes store only
  parent-relative rects; hit testing and paint accumulate origins down the
  tree. No absolute rects are stored. The pre-view hit target is cached and
  reused while the pointer position and retained geometry are unchanged, so
  unchanged-pointer frames skip the hit walk; a pointer move, a press/release
  edge or a layout run re-walks.
- **Sibling reconciliation cursor and lazy reorder index.** Static-order builds
  match old children through a per-parent cursor in O(1) per child. When a
  positional or tagged reorder breaks the cursor, a lazily built sorted
  per-parent index resolves that parent's matches in O(N log N) with O(log N)
  lookups and per-path group cursors; duplicate paths still match the first
  unmatched old sibling deterministically.
- **`metrics_epoch` invalidation.** When `UiInput.metrics_epoch` changes, every
  auto-dimension label (including empty labels), button, toggle and field is
  invalidated and remeasured on the next layout, even with no text; fixed-size
  widgets stay layout-clean. Cached paint fitting and caret/selection geometry
  are invalidated for all text widgets, including fixed-size nodes whose layout
  is skipped, and only stale caches are rebuilt.
- **Paint fitting and caret caches prepared in `advance`.** After layout,
  `advance` prepares per-node truncated display strings and field
  caret/selection geometry using the metrics passed there. A node keeps its
  cache until its text, font size, rect width, padding, caret/anchor or metrics
  epoch changes; only stale nodes recompute fitting or caret geometry.
  `ui.paint` is read-only and draws from these caches, but button and field
  vertical centring still reads `text_center_offset` from the painter at draw
  time. Keep the `advance` metrics and the painter metrics consistent and bump
  `metrics_epoch` on font or scale changes. Paint-cache preparation
  measurements are not counted in `UiStats.text_measures`, which stays
  layout-only.
- **Zero steady-state heap allocation in the frame path (invariant).** With a
  warmed-up `Ui`, unchanged layout inputs, no accepted text edits and no
  pending `FieldEvent` state report or event emission, the frame path (`view`,
  `ui.advance` and `ui.paint`) performs no heap allocations and no buffer copies
  — including labels, buttons and fields backed by heap-allocated (>23-byte) app
  strings and truncated label/field rendering. Payload strings, fit strings and
  caret/selection caches are retained across steady frames; paint performs no
  per-frame text clone, truncation, `text_width` or caret remeasurement. Field
  editing reuses retained scratch buffers: a rejected max-length paste on a
  full collapsed field skips loading the codepoint scratch and allocates
  nothing, including the first edit attempt on an idle-warmed `Ui`. Pending
  focus/caret/selection/blur/click `FieldEvent` state reports and actual
  accepted edits that change the value clone the field value once to emit an
  owned `FieldEvent`, so frames that emit field events are the allocation
  boundary and lie outside this budget; rejected `max_len` insertions emit no
  event and stay inside it.
  Node arenas, builder frame stack, match scratch/index, message queue, layout
  scratch and field edit scratch keep capacity. `@budget` helpers enforce
  zero-allocation clean-frame and clean-layout budgets in the runtime and
  layout suites, covering heap-backed truncated widgets, focused
  idle/blink/hover/press frames and rejected `max_len` pastes (including the
  first edit attempt on an idle-warmed `Ui`, after settling pending reports).
- **Counters for proof.** `UiStats` records node reuse/creation, layout work
  (`layout_passes`, `nodes_measured`, `nodes_arranged`, `text_measures`),
  pre-view hit-test node visits (`hit_visits`) and emitted messages
  (`messages`); tests assert these counters to verify skipped layout, limited
  dirty paths, node reuse and hit-walk reuse.

## Demos and engines

`demos/shared/demo.blood` is the engine-neutral demo and public demo API:

- `bloodbane_demo.Msg`, `bloodbane_demo.Demo`, `bloodbane_demo.demo_new()`,
  `bloodbane_demo.demo_view`, `bloodbane_demo.demo_update`,
  `bloodbane_demo.demo_step(mut demo, mut ui, metrics, frame)`,
  `bloodbane_demo.demo_verify` and `bloodbane_demo.demo_summary`, plus the
  timeline frame constants.

`demo_view` is a pure declarative view; `demo_update` applies messages;
`demo_step` builds the scripted `UiInput` for a frame, calls
`ui.advance(input, metrics, mut demo, demo_view, demo_update)`, and steps the
app-owned progress and pulse animations. Runners own `Demo` and
`Ui<bloodbane_demo.Msg>` and call `ui.paint` with their adapter painter.

The scripted 72-frame (12 fps) timeline lays out in a 640x360 logical viewport
and captures at 1280x720. It exercises every control and keeps its end-state
assertions (`save=1`, `cancel=1`, `disabled=0`,
`sound=on`, `name=Bloodbane`, `filter=panel`, selection/blur/placeholder/caret
seen, progress 100%, `checks=passed`). Widget geometry is laid out
declaratively, so scripted pointer coordinates and capture framing may reflow;
the scripted checks are unchanged.

- **Bloody** (`demos/bloody/runner`) — headless frame-capture runner built with
  Bloody's `Draw2D` and `FontAtlas`; measures through
  `bloodbane_bloody.metrics` and paints through `bloodbane_bloody.painter`.
  `make e2e-bloody` builds, captures, validates frames and encodes
  `docs/media/bloody-demo.gif`.
- **Bloodshot** (`demos/bloodshot/bloodbane_demo.blood`) — a Bloodshot film
  whose `DemoRig.draw` deterministically rebuilds a fresh `Demo` and
  `Ui<Msg>`, steps frames `0..sample.frame` through `demo_step`, paints a
  `bloodbane_bloodshot` recorder and replays it with
  `bloodbane_bloodshot.paint_into`; the scene build also asserts
  `demo_verify` over the full timeline. `make e2e-bloodshot` captures,
  validates frames and encodes `docs/media/bloodshot-demo.gif`.
- **OrcBlood** (`demos/orcblood/game`) — retained consumer source migrated to
  the declarative API: `Play` holds `Demo` and `Ui<Msg>`, advances in `step`
  every five ticks and paints in `draw` through `bloodbane_orcblood`. It runs
  on OrcBlood's pinned Blood 0.0.26 toolchain, so `make e2e-orcblood` is
  non-gating and expected to fail until OrcBlood moves to Blood 0.0.29;
  `ORC_REQUIRE=1` turns it into a hard failure. The historical
  `docs/media/orcblood-demo.gif` is not refreshed by `make e2e`.

## Using Bloodbane with an engine

Adapter packages (`pkg/adapters/`) are thin: they implement `Painter` and
`TextLayout` for an engine and nothing else. They own no UI runtime or state.

- **Bloody** — `bloodbane_bloody.metrics(font)` for `ui.advance`, and
  `bloodbane_bloody.painter(draw, font)` for `ui.paint(mut painter)`. Both
  derive from the same font so advance and paint metrics stay consistent. After
  painting, flush with `render.Draw2D.flush_into(mut painter.draw, mut rw)`.
- **Bloodshot** — `bloodbane_bloodshot.recorder()` implements both interfaces;
  pass it to `ui.advance` for metrics, call `ui.paint(mut rec)`, then replay
  with `bloodbane_bloodshot.paint_into(rec, mut view, mut stage)`.
- **OrcBlood** (retained, Blood 0.0.26) — pick a unit with
  `bloodbane_orcblood.unit_for(width, height)`, then
  `bloodbane_orcblood.metrics(unit)` and
  `bloodbane_orcblood.painter(words, unit)`; after painting, read
  `painter.words`.
- **Custom engines** — implement `bloodbane.Painter` (`rect`, `text`) and
  `bloodbane.TextLayout` (`text_width`, `text_center_offset`). `advance` uses
  the supplied metrics for layout and paint-cache fitting; `paint` reads
  `text_center_offset` from the painter at draw time. Use the default
  `caret_x`, `caret_index_at` and `truncate` methods as-is. Keep the metrics
  passed to `advance` and the painter's metrics consistent, and bump
  `metrics_epoch` when fonts or scale change. Bloodbane keeps all layout,
  focus, editing, selection geometry and widget rendering in core.

Runner contract:

1. Own one app state value and one retained `bloodbane.Ui<Msg>` per screen;
   create it once with `bloodbane.Ui.new(theme, width, height)` and call
   `ui.resize` when the viewport changes.
2. Translate host input into a `bloodbane.UiInput` each frame (pointer in
   logical units, edge-event flags, typed/pasted characters, backspace count,
   elapsed `dt`, metrics epoch) and call `ui.advance(input, metrics, mut app,
   view, update)` once in the update/step phase. The metrics passed here are
   used for layout and for preparing cached paint fitting; bump
   `metrics_epoch` when they change.
3. In the draw phase, construct the adapter painter for the frame (with metrics
   consistent with those passed to `advance`) and call `ui.paint(mut painter)`.
   For split step/draw engines (OrcBlood, and deterministic scratch replay such
   as Bloodshot's film), advance in step and paint in draw; when replaying
   arbitrary frames without host state, rebuild the `Ui` and app
   deterministically from frame 0 to the sampled frame.
4. Read `ui.stats()` after `advance` for diagnostics and tests. Keep
   authoritative game state in the app, not in UI nodes, and step app-owned
   animations (such as `Anim` progress and pulse) alongside the frame advance.

Because input, time and metrics are all supplied by the caller, replaying the
same input sequence with consistent advance and paint metrics yields identical
messages, rectangles and paint output.

## Working in this repository

Engine adapters are first-class named packages under `pkg/adapters/`:
`bloodbane_bloody`, `bloodbane_orcblood` and `bloodbane_bloodshot`. The
declarative runtime lives in `pkg/view/`. Demo code is self-contained under
`demos/`: `demos/shared` is the engine-neutral screen and scripted timeline;
each `demos/<engine>/` holds only that engine's runner and consumes the demo
package and adapter. Bloody's packages are members of the root workspace;
OrcBlood and Bloodshot sources are staged into gitignored `vendor/<engine>/`
because those engines own their project layout and build commands.

```
.
├── package.blood             # bloodbane library manifest (root package, deps: [])
├── pkg/                      # primitives (color, anim, painter, text, rect, style, layout)
├── pkg/view/                 # declarative runtime: options, nodes, runtime, layout, paint, field edit
├── pkg/adapters/
│   ├── bloody/               # bloodbane_bloody package (Draw2D + FontAtlas)
│   ├── orcblood/             # bloodbane_orcblood package (kit.Words; retained Blood 0.0.26 consumer)
│   └── bloodshot/            # bloodbane_bloodshot package (Stage recorder + replay)
├── tests/                    # library tests: primitives, view runtime/paint and incremental layout/oracle counters
├── demos/
│   ├── shared/               # engine-neutral declarative demo view/update and timeline tests
│   ├── bloody/
│   │   └── runner/           # Bloody headless frame-capture runner
│   ├── orcblood/
│   │   └── game/             # OrcBlood game runner (retained)
│   └── bloodshot/
│       ├── package.blood     # bloodbane_bloodshot_demo film manifest
│       └── bloodbane_demo.blood # Bloodshot film runner
├── scripts/
│   ├── setup-<engine>.sh     # stage each engine's pinned inputs into vendor/
│   ├── e2e-<engine>.sh       # build/capture/verify one engine and encode its GIF
│   └── lib/                  # shared frame check, GIF encoder, README updater
├── docs/media/               # generated animated GIFs committed for README display
├── flake.nix / flake.lock    # pinned Blood 0.0.29, Bloody, OrcBlood, Bloodshot, wgpu-native
├── workspace.blood           # member list + toolchain pin
└── Makefile                  # test / check / lint / e2e entry points
```

### Nix toolchain and engine versions

Nix is the only supported way to run the Blood compiler and tests. Pin changes
go in `flake.nix` (then `nix flake lock`); package lock changes go in
`package.lock` (`make fetch` after changing Blood dependencies).

| Shell | Command | Blood / environment | Used for |
| --- | --- | --- | --- |
| `bloody` (default/`client`) | `nix develop .#bloody` | Blood 0.0.29, wgpu-native, libpng, pinned Bloody | library, view runtime, Bloody adapter/demo, unit tests, lint |
| `orc` (retained) | `nix develop .#orc` | Node 22 (Nix) + pinned OrcBlood CLI/engine; `orc doctor --install` fetches OrcBlood's pinned Blood 0.0.26 toolchain and headless Chrome | retained OrcBlood demo staging/capture (non-gating, expected-failing) |
| `bloodshot` | `nix develop .#bloodshot` | Blood 0.0.29 + pinned Bloodshot source | Bloodshot demo build and capture |

Bloodbane core, its view runtime, Bloody and Bloodshot build with Blood
**0.0.29**. OrcBlood is pinned by its own `orc` CLI to Blood **0.0.26**; the
OrcBlood consumer source is retained to show the migration target and is
non-gating until that engine moves to 0.0.29. Engine repos are flake inputs
and are staged into gitignored `vendor/` by setup scripts — never edit
`vendor/` by hand. Bloodshot setup stages its pinned package snapshot and its
build uses the Nix shell's Blood 0.0.29 compiler; the OrcBlood setup script
ensures `orc doctor --install` has provisioned its engine-pinned toolchain
under `~/.local/share/orc-blood` (override with `ORC_HOME`).

### Verification commands

```sh
make test           # Bloodbane + demos/shared unit tests (Blood 0.0.29)
make check          # typecheck bloodbane, Bloody adapter, shared demo and Bloody runner; lint those plus tests
make lint           # blood lint over pkg/, tests/, Bloody adapter, shared demo and Bloody runner
make e2e            # capture gated demos (Bloody, Bloodshot), validate frames, encode GIFs, refresh README demo block
make e2e-all        # make e2e plus non-gating OrcBlood
make e2e-bloody     # Bloody capture + docs/media/bloody-demo.gif
make e2e-bloodshot  # Bloodshot capture + docs/media/bloodshot-demo.gif
make e2e-orcblood   # retained OrcBlood capture; reports expected failure unless ORC_REQUIRE=1
```

`make check` typechecks the `bloodbane` library, the Bloody adapter
(`pkg/adapters/bloody`), the shared demo (`demos/shared`) and the Bloody runner
(`demos/bloody/runner`), then lints `pkg/*.blood`, `pkg/view`, `tests`,
`pkg/adapters/bloody`, `demos/shared` and `demos/bloody/runner`. The Bloodshot
adapter and demo are compiled by the Bloodshot e2e staging and build
(`make e2e-bloodshot`), not by `make check`; OrcBlood remains non-gating.
`make e2e` covers the gated engines (Bloody and Bloodshot) and refreshes only
their demo block entries. `make e2e-orcblood` is non-gating: it reports the
expected failure of the retained Blood 0.0.26 consumer without failing
`e2e`/`e2e-all`; set `ORC_REQUIRE=1` to make the target fail on regression.
Generated frames, videos, logs and staged engines stay under gitignored
`target/` and `vendor/`. The `docs/media/*-demo.gif` files and the demo block
in this README are pipeline outputs; `make e2e` refreshes the block between the
`BEGIN:DEMOS` / `END:DEMOS` markers automatically.

### Tests

`make test` runs the Bloodbane package tests and the shared demo tests:

- `tests/bloodbane_tests.blood` — low-level primitives: `Color` helpers,
  `Anim` retarget/step easing and invalid-input handling, `TextLayout` default
  codepoint helpers (`caret_x`, `caret_index_at`, `truncate`), and `Theme.dark`
  tokens with contrast checks.
- `tests/view_runtime_tests.blood` — view runtime and paint: click/keyboard
  activation, disabled controls, focus traversal and rings, field
  focus/caret/drag/typing/backspace/`max_len` (rejected insertions and batched
  paste/multibyte edits), blink, `FieldEvent` lag and same-frame text edits,
  message FIFO order and deterministic replay, path/tag identity, pruning and
  large reorder matching, node reuse and cached hit-visit counters, clean-frame
  layout skipping, cached truncation/caret refresh on text/size/epoch changes,
  zero-allocation frame budgets (including heap-backed and truncated widgets,
  focused idle/blink/hover/press frames and rejected `max_len` pastes including
  the first edit attempt on an idle-warmed `Ui`), and widget/panel/progress
  paint geometry, colours, alignment and truncation.
- `tests/layout_tests.blood` — flex layout and intrinsic sizing (including
  wrapped row and column cross sizes, basis and context settle behaviour, and
  empty auto-label line height) against a full-recompute oracle, heap-backed
  text measurement, dirty-path/counter assertions (clean-frame traversal skip,
  zero layout on animation-only, identical rebuild and fixed-size text-edit
  frames), root resize, `metrics_epoch`/empty-auto-label/theme font-size
  invalidation, tag reorder identity, duplicate-tag determinism, NaN/negative
  sanitization, differential style/structure/resize matrices and the
  zero-allocation clean-layout budget.
- `demos/shared/demo_tests.blood` — the complete scripted demo timeline,
  disabled-control/blur/selection behaviour and paint output.

End-to-end targets (`make e2e`) drive the real engine renderers headlessly,
validate runtime assertions and captured frames, and encode GIFs. OrcBlood's
consumer remains expected-failing and non-gating.

### Agent workflow

- Read this README, `demos/shared/demo.blood` and `pkg/view/` before adding a
  widget or changing runtime behaviour.
- Library code stays in `pkg/` (declarative runtime and options under
  `pkg/view/`) with tests in `tests/`; demo view, timeline and scripted checks
  live in `demos/shared`. New widgets must appear in the demo and be exercised
  by `make test` and, for gated engines, `make e2e`.
- No wall clock, no hidden globals, no stored closures or messages on nodes;
  views are pure, time comes from `UiInput.dt`, and app animations are stepped
  by the caller. Keep app state in the app; use `ui.tag`/`ui.tag_str` only
  where positional identity is not stable (lists/reordering).
- Follow Blood 0.0.29 style: tabs, `//` comments, one statement per line, no
  semicolons, `namespace bloodbane` in every library file, full-path public
  APIs. Run `make check` and `make test`; run `make e2e` after adapter, demo or
  engine changes so the GIFs and README stay current.
- Do not hand-edit `vendor/`, `target/` or `docs/media/*.gif`; change source
  and re-run the pipeline.
