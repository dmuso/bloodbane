# Bloodbane

An immediate-mode UI toolkit for games written in [Blood](https://blood-lang.org/).

Bloodbane is a small, renderer-agnostic library that gives Blood game engines a
consistent set of controls: panels, labels, buttons, toggles, single-line text
fields, progress bars and smooth transitions driven by caller-supplied elapsed
time. It has no dependencies beyond Blood's `std`, no wall clock, and no hidden
globals, so the same input sequence always produces the same state and the same
pixels.

## Engine demos

<!-- BEGIN:DEMOS -->
### Bloody

![Bloody demo: Bloodbane controls in the Bloody engine](docs/media/bloody-demo.gif)

Bloodbane controls rendered through Bloody's 2D `Draw2D` renderer.

### OrcBlood

![OrcBlood demo: Bloodbane controls in the OrcBlood engine](docs/media/orcblood-demo.gif)

Bloodbane controls rendered through OrcBlood's headless runner.

### Bloodshot

![Bloodshot demo: Bloodbane controls in the Bloodshot engine](docs/media/bloodshot-demo.gif)

Bloodbane controls rendered through Bloodshot's 2D stage.
<!-- END:DEMOS -->

All three engines render the same `demos/shared` timeline: panel, labels
with left/center/right alignment and fitted truncation, primary/secondary
buttons, disabled button, active toggle, focus ring, fields with placeholder,
typing, caret blink, blur and drag selection, progress bar, pulse animation and
theme tokens. The runners also assert the scripted end state (`save=1`,
`cancel=1`, `disabled=0`, `sound=on`, `name=Bloodbane`, `filter=panel`,
selection/blur/placeholder/caret seen, progress 100%, `checks=passed`).

## Project goals

- **One UI API across Blood engines.** Bloodbane core owns widget state,
  layout-independent hit testing, focus/caret/selection behaviour, styling
  tokens and animation; each engine supplies a thin `Painter`/`TextLayout`
  adapter. Durable demos and end-to-end captures exist for the targeted engines
  (Bloody, OrcBlood and Bloodshot).
- **Immediate-mode, two-phase per frame.** `*_update` consumes pointer input
  and advances hover/press/caret animations from `FrameInput.dt`; `*_paint`
  draws from the recorded state. Update does not need a GPU or draw pass.
- **Deterministic and allocation-conscious.** No wall clock, no per-frame state
  rebuild, stable string keys, caller-owned `State`. Everything can be tested
  through a recording painter.
- **One source of styling.** `Theme` holds palette tokens and
  `Theme.button(kind)` / `Theme.field()` / `Theme.progress_style()` factories.
  Primary buttons, active toggles and focused fields share the accent fill.
- **Executable documentation.** `demos/shared` exercises every component
  on a scripted 72-frame timeline. Each engine renders the same timeline in
  `make e2e`; the captured GIFs at the top are generated from those runs and the
  README demo section is refreshed automatically by the pipeline.

## Quick start

Bloodbane is a root Blood package named `bloodbane` (`caps: []`, `deps: []`).
Consume it from another workspace as a member, `.Path`, or pinned `.Git`
dependency. A minimal screen:

```blood
let state = bloodbane.State.new()
let theme = bloodbane.Theme.dark()
let button_style = bloodbane.Theme.button(theme, bloodbane.ButtonKind.Primary)
let field_style = bloodbane.Theme.field(theme)

// Once per frame, before any widget update.
bloodbane.begin_frame(mut state, ui_input)  // advances caret blink; blurs fields on pointer press

// Update: pointer hit-testing and animation, no drawing required.
let save_clicked = bloodbane.button_update(
    mut state, ui_input, "save", save_rect,
    bloodbane.ControlState { enabled: true, activate: enter_pressed },
)
let field_pressed = bloodbane.field_update(
    mut state, text_metrics, ui_input, "name", name_rect, name, field_style, true,
)
if field_pressed {
    // Client owns key-to-character mapping; edits go through Bloodbane so caret/selection stay consistent.
    name = bloodbane.field_insert_text(mut state, "name", name, typed_char, 48u64)
}
if backspace_pressed {
    name = bloodbane.field_backspace(mut state, "name", name)
}

// Paint: same frame, into any engine adapter implementing bloodbane.Painter.
bloodbane.panel(mut painter, screen_rect, 0.0f32, theme.background)
bloodbane.label(mut painter, 32.0f32, 24.0f32, 22.0f32, "Example", theme.text)
bloodbane.button_paint(
    mut painter, state, "save", save_rect, "Save",
    button_style,
    bloodbane.ControlState { focused: false, active: false },
)
bloodbane.field_paint(mut painter, state, "name", name_rect, name, "(empty)", field_style)
```

See `demos/shared/demo.blood` for a complete screen using every component.

## Components and API

- **State and input.** `bloodbane.State.new()` creates per-screen state;
  `bloodbane.begin_frame(mut state, input)` runs once per frame. `FrameInput`
  carries pointer position/down/pressed/released and `dt`. Rows are created once
  per string key and reused; keep keys stable across frames. `button_update`
  clicks on release inside after a press inside; `ControlState.activate`
  activates directly (keyboard activation gated by the caller). Disabled
  controls never activate.
- **Buttons and toggles.** `button_update` / `button_paint`; hover fills mix 7%
  toward the text colour, pressed fills 14%, disabled controls draw at 45%
  alpha and `ControlState.focused` draws a `FOCUS_RING` outline. A toggle is a
  `button_paint` with `ControlState.active: true` (uses `on_bg`/theme accent).
- **Text fields.** `field_update(mut state, metrics, input, key, rect, text,
  style, enabled)` focuses a pressed field, places the caret at the nearest
  codepoint boundary, and drag-selects from the press anchor (clamped to the
  field ends even outside the rect). `field_paint` derives focus, selection
  highlight and blinking caret from `State`; focused fields use the accent fill.
  Query with `State.is_field_focused`, `State.field_caret`,
  `State.field_selection`, `State.field_dragging`; move focus with
  `focus_field`, `focus_field_at`, `clear_field_focus`. Edit text with
  `field_insert_text` (replaces selection or inserts at caret, clamps `max_len`
  in codepoints) and `field_backspace` (deletes selection or preceding
  codepoint). Both reset the caret blink and collapse selection. Indices are
  Unicode codepoint indices (`bloodbane.text_len`). Caret blink half-period is
  `CURSOR_BLINK_HALF_SECONDS` (0.53 s), stepped from `input.dt`; caret width is
  `CURSOR_WIDTH` (2.0).
- **Labels and panels.** `panel(painter, rect, radius, color)`, `label(x, y,
  size, text, color)` (top-left), `label_aligned(x, y, size, align, text,
  color)` with `ALIGN_LEFT` / `ALIGN_CENTER` / `ALIGN_RIGHT`, and
  `label_fitted(x, y, size, text, color, max_width)` (truncates with `…`).
- **Progress and animation.** `progress_bar(painter, rect, value, style)`
  clamps the fill to `0..=1` (non-finite is 0) using
  `Theme.progress_style(theme)`. `Anim` is a smoothstep transition with
  `Anim.at(value)`, `retarget(target, duration)` and `step(dt)`.
- **Styling.** `bloodbane.Theme.dark()` provides `background`, `panel`,
  `overlay_panel`, `control`, `field`, `text`, `muted`, `accent`, `focus_ring`,
  `selection`, `progress_track`, `progress_fill`, `radius`, `font_size`,
  `field_pad_x`. `Theme.button_with(theme, kind, font_size, radius)` and
  `Theme.field_with(theme, font_size, radius)` build component styles; do not
  hard-code style colours per screen. Control geometry (vertical label
  centring, field padding, focus ring, opacity, tints) belongs to Bloodbane and
  uses `Painter.text_center_offset` for the font line box.
- **Painter and text metrics.** Adapters implement two small interfaces:
  `bloodbane.Painter` with `rect` and left-aligned `text` drawing primitives,
  and `bloodbane.TextLayout` with the two font primitives `text_width` and
  `text_center_offset`. Bloodbane owns all higher-level text layout built on
  those primitives: alignment (`label_aligned`), truncation (`truncate`),
  caret x/index (`caret_x`, `caret_index_at`), selection hit-testing, control
  label centring and fitted labels. `TextLayout.caret_x`, `caret_index_at` and
  `truncate` are default methods and should not be overridden by adapters.
  `field_update` takes any `TextLayout`, so pointer hit-testing needs no
  drawing surface. `bloodbane.Color` is straight-alpha with `rgb`, `rgba`,
  `clear`, `with_alpha`, `scale_alpha`, `mix`. `bloodbane.Rect` has `new` and
  `contains`.

## Working in this repository

Demo code is self-contained under `demos/`: `demos/shared` is the engine-neutral
screen and scripted timeline; each `demos/<engine>/` holds that engine's adapter
and runner. Bloody's packages are members of the root workspace; OrcBlood and
Bloodshot sources are staged into gitignored `vendor/<engine>/` because those
engines own their project layout and build commands.

```
.
├── package.blood             # bloodbane library manifest (root package, deps: [])
├── src/                      # library sources (rect, input, anim, state, text, color, painter, style)
├── src/widgets/              # button, field, label, panel, progress_bar, rows
├── tests/                    # library unit tests
├── demos/
│   ├── shared/               # engine-neutral scripted demo UI + unit tests
│   ├── bloody/
│   │   ├── adapter/          # Bloody adapter (Draw2D + FontAtlas)
│   │   └── runner/           # Bloody headless frame-capture runner
│   ├── orcblood/
│   │   ├── game/             # OrcBlood game runner
│   │   └── adapter/          # kit.Words adapter
│   └── bloodshot/
│       ├── package.blood     # staging boundary marker
│       ├── adapter.blood     # Bloodshot Stage adapter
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
| `bloody` (default/`client`) | `nix develop .#bloody` | Blood 0.0.29, wgpu-native, libpng, pinned Bloody | library, Bloody adapter/demo, unit tests, lint |
| `orc` | `nix develop .#orc` | Node 22 (Nix) + pinned OrcBlood CLI/engine; `orc doctor --install` fetches OrcBlood's pinned Blood 0.0.26 toolchain and headless Chrome | OrcBlood demo staging and capture |
| `bloodshot` | `nix develop .#bloodshot` | Blood 0.0.29 + pinned Bloodshot source | Bloodshot demo build and capture |

Bloodbane core, the shared demo, Bloody and Bloodshot build with Blood
**0.0.29** first. OrcBlood is pinned by its own `orc` CLI to Blood **0.0.26**;
the same Bloodbane library and demo sources compile there unchanged. Engine
repos are flake inputs and are staged into gitignored `vendor/` by setup
scripts — never edit `vendor/` by hand. Bloodshot setup stages its pinned
package snapshot and build uses the Nix shell's Blood 0.0.29 compiler; the
OrcBlood setup script ensures `orc doctor --install` has provisioned its
engine-pinned toolchain under `~/.local/share/orc-blood` (override with
`ORC_HOME`).

### Verification commands

```sh
make test       # Bloodbane + demos/shared unit tests (blood test)
make check      # blood check + blood lint on library, demo, adapters
make lint       # blood lint over src/, tests/ and demo packages
make e2e        # capture all engine demos, validate frames, encode GIFs, update README
```

Individual engine captures: `make e2e-bloody`, `make e2e-orcblood`,
`make e2e-bloodshot`. Generated frames, videos, logs and staged engines stay
under gitignored `target/` and `vendor/`. The `docs/media/*-demo.gif` files and
the demo block in this README are pipeline outputs; `make e2e` refreshes
the README automatically between the `BEGIN:DEMOS` / `END:DEMOS` markers.

## Using Bloodbane in an engine or game

1. Add the package as a workspace member or dependency:
   `Dep { name: "bloodbane" }` (workspace member), `Dep { name: "bloodbane",
   source: .Path { path: "../bloodbane" } }`, or a pinned `.Git` dependency.
2. Implement `bloodbane.TextLayout` for the font stack: only `text_width` and
   `text_center_offset` are required; `caret_x`, `caret_index_at` and
   `truncate` are Bloodbane defaults built from them.
3. Implement `bloodbane.Painter` for the draw stack: only `rect` and
   left-aligned `text` draw calls. Keep renderer types and font measurement in
   the adapter package; alignment, truncation, centring, caret placement and
   selection geometry stay in Bloodbane.
4. Keep authoritative game state out of UI code. Build per-frame
   `bloodbane.FrameInput` from your engine's pointer/elapsed time, call
   `begin_frame`, then `*_update`, then `*_paint` with matching stable keys.
   Map keys to text in the game and edit through `field_insert_text` /
   `field_backspace`.
5. Build styles from `bloodbane.Theme`; pass outer rects, font sizes of your
   layout and palette overrides through a single shared theme value.

Reference adapters:

- Bloody: `demos/bloody/adapter/painter.blood` (over `render.Draw2D` and
  `render.FontAtlas`; `demos/bloody/runner/main.blood` shows headless
  frame capture).
- OrcBlood: `demos/orcblood/adapter/painter.blood` (records into `kit.Words`;
  `demos/orcblood/game/game.blood` steps the demo timeline every 5 ticks).
- Bloodshot: `demos/bloodshot/adapter.blood` (records paint ops and replays
  them through `bloodshot.draw_panel` / `bloodshot.draw_text`;
  `demos/bloodshot/bloodbane_demo.blood` is the film).

### Agent workflow

- Read this README and `demos/shared/demo.blood` before adding a widget.
- Library code stays in `src/` with tests in `tests/` (helpers in `*_tests.blood`
  are preferred); demo timeline and UI composition live in `demos/shared`.
  New widgets must appear in the demo and be exercised by `make test` and
  `make e2e`.
- No wall clock, no hidden globals, no per-frame state rebuild; step animations
  from `FrameInput.dt`. Keep keys stable and match `*_update`/`*_paint` keys.
- Follow Blood 0.0.29 formatting: tabs, `//` comments, one statement per line,
  no semicolons, `namespace bloodbane` in every library file, full-path public
  APIs. Run `make check` and `make test`; run `make e2e` after adapter,
  demo or engine changes so the GIFs and README stay current.
- Do not hand-edit `vendor/`, `target/`, or `docs/media/*.gif`; change source
  and re-run the pipeline.

## Tests

```sh
make test
```

Unit tests cover button click semantics, keyboard activation, disabled
controls, hover/press colour settling, focus rings, fields, caret/selection
editing, truncation, theme factories, contrast, progress bars, colour helpers
(`tests/bloodbane_tests.blood`), and the complete scripted demo timeline,
disabled-control/blur/selection behaviour and paint output
(`demos/shared/demo_tests.blood`). End-to-end tests drive real engine
renderers headlessly and validate both runtime assertions and captured frames
(`make e2e`).
