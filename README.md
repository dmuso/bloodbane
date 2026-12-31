# BloodBane

An immediate mode UI for games written in Blood.

`bloodbane` is renderer-agnostic: widgets take logical rects and emit through a
small `bloodbane.Painter` trait, and interaction/animation state lives in a
`bloodbane.State` keyed by stable widget ids. It has no dependencies beyond
`std`.

## Model

- Update and paint are separate calls (both immediate mode per frame):
  `button_update` / `field_update` consume pointer input and advance the
  hover/press animations; `button_paint` / `field_paint` draw from that state.
- A button clicks on release inside after a press inside; `ControlState.activate`
  activates directly (keyboard activation gated by the caller). Fields own focus
  in `State`: call `begin_frame(state, input)` once per frame before widgets; any
  pointer press clears field focus and a press inside a field re-focuses it, so
  clicking anywhere outside loses focus/highlight. Pressing inside a field places
  the caret at the nearest codepoint boundary for the pointer (`TextLayout`);
  dragging extends a selection from the press anchor, clamped to the field ends
  even when the pointer leaves the rect. Focused fields paint the selection
  highlight and a blinking caret at its caret index (solid while dragging;
  `CURSOR_BLINK_HALF_SECONDS`, stepped from `input.dt` in `begin_frame`).
  `focus_field`, `focus_field_at`, `clear_field_focus`, `State.is_field_focused`,
  `State.field_caret`, `State.field_selection` and `State.field_dragging`
  move/query focus and selection. Edit text through `field_insert_text` (replaces
  the selection, or inserts at the caret, clamping `max_len` in codepoints) and
  `field_backspace` (deletes the selection, or the codepoint before the caret);
  both collapse the selection, move the caret and reset the blink. The caller
  still owns key-to-character mapping.
- Hover fills mix 7% toward the text colour, pressed fills 14%, disabled controls
  draw at 45% alpha, and focused controls draw a `FOCUS_RING` outline.
- Styling is centralised in `bloodbane.Theme`: `Theme.dark()` holds palette
  tokens and `Theme.button(kind)` / `Theme.field()` build the component styles.
  `ButtonKind.Primary` buttons, `active` secondary toggles and focused fields
  share the theme's `accent` fill, so emphasis and contrast stay consistent
  across screens. Do not hard-code `ButtonStyle`/
  `FieldStyle` colours per screen.
- Control-internal geometry is Bloodbane's responsibility: button and field labels
  centre vertically on their rect from the painter's line metric
  (`Painter.text_center_offset`), `FieldStyle.pad_x` insets field text from both
  edges and shrinks its truncation width, and focus-ring thickness, disabled
  opacity and hover/press tints are widget defaults. The painter supplies font and
  render metrics; the caller supplies the outer rect, palette colours and font
  size.
- Everything is driven by the caller-supplied `FrameInput.dt`; no wall clock, no
  hidden globals, deterministic tests.
- `bloodbane.State` rows are created per key once and reused; update allocates
  nothing after warmup. Paint allocates only when a painter truncates text.

## API

```blood
// One State per screen, reused across frames.
let state = bloodbane.State.new()

// Update (per frame): advance caret blink and clear field focus on pointer presses.
bloodbane.begin_frame(mut state, ui_input)
let clicked = bloodbane.button_update(
    mut state, ui_input, "save", rect,
    bloodbane.ControlState { enabled: true, activate: enter },
)
let field_style = bloodbane.Theme.field(bloodbane.Theme.dark())
let pressed = bloodbane.field_update(
    mut state, metrics, ui_input, "name", field_rect, value, field_style, true,
)
// On a typed character or Backspace:
value = bloodbane.field_insert_text(mut state, "name", value, ch, 48u64)
value = bloodbane.field_backspace(mut state, "name", value)

// Paint (same frame, into any painter):
bloodbane.panel(mut painter, panel_rect, 8.0f32, bg_color)
bloodbane.label(mut painter, x, y, 13.0f32, "Title", text_color)
bloodbane.button_paint(
    mut painter, state, "save", rect, "Save",
    bloodbane.ButtonStyle { bg: bg, text: text },
    bloodbane.ControlState { focused: false, active: false },
)
bloodbane.field_paint(
    mut painter, state, "name", field_rect, value, "(empty)",
    bloodbane.Theme.field(bloodbane.Theme.dark()),
)
```

`TextLayout` implementations provide `text_width`, `text_center_offset`,
`caret_x` and `caret_index_at`; `field_update` takes any `TextLayout` so pointer
hit-testing needs no drawing surface. `Painter` provides `rect`, `text`,
`truncate` plus the same layout methods for painting (buttons and fields centre
labels on their rect);
`bloodbane.Color` and `bloodbane.Rect` are plain values. `bloodbane.*` also ships
`label_aligned`, `label_fitted`, `progress_bar(painter, rect, value, style)`
(clamped 0..1 fill, `Theme.progress_style()` tokens), toggles (`button_paint`
with `ControlState.active` paints `on_bg`) and `Anim` (smoothstep transition)
for building blocks.

## Tests

```sh
blood check --all-errors
blood test
blood lint .
```

The tests drive update and paint through a recording painter: click/press
semantics, disabled controls, keyboard activation, hover/press colour
settling, focus rings, fields, state reuse, and truncation.
