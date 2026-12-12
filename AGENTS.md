# AGENTS.md — edit-chor

edit-chor is Petrichor64's source editor, written in Lua as a Petrichor app. It
runs as an **overlay**: Ctrl+E brings it up over a running game. README.md says
what it does for the person using it; this file is for changing it.

The engine is [Petrichor64](https://github.com/Auxnon/petrichor64), locally
`~/projects/petrichor64`. Its AGENTS.md is the reference for writing Lua for
the engine, testing without a human, and the
overlay `app.*` API. Read it first.

The scripts here are in an older, restricted style (every call hoisted out of
argument lists, no anonymous functions, no `table.remove`, string search by
hand in `find_in`). silt needed that when they were written and no longer
does; new code can be ordinary Lua, and old code can be simplified as it's
touched.

## How it ships

- Petrichor's `studio` feature makes its build.rs fetch this repo's `main` and
  compile `scripts/*.lua` into `chor` (petrichor `src/builtin.rs`), as the
  `builtin:edit` overlay. Every file in `scripts/` is included except
  `ignore.lua` (LSP stubs, regenerate with `chor ignore`).
- **`main` is what users get.** Use a branch and `EDIT_CHOR_REF` to try work.
- Engine first: this editor needs `app.swap`, `app.lex`, `app.lint`,
  `app.names`, `app.ents`, `app.put`, `app.tool` and the `cased` flag of `image:text`
  (petrichor guide: `swap.md`, `lex.md`, `lint.md`, `names.md`, `ents.md`,
  `put.md`, `image.md`). A new native lands in petrichor before the script
  that calls it. The scripts check for `app.lex`, `app.lint`, `app.names`,
  `app.swap` and `app.ents` and degrade when one is missing.
- Overlay only: the natives it uses block on the engine's main thread, which
  the web build can't do, so it isn't expected to work in a browser.

## Layout

```
scripts/main.lua    entry: state tables (E B K P HL PU F VI G C), main/loop, key dispatch
scripts/buf.lua     the buffer: lines, cursor, insert/delete, undo, tab mapping
scripts/keys.lua    keyboard repeat, the shift map, the pointer -> canvas pixel
scripts/edit.lua    plain keys, the number/boolean bump, save
scripts/vim.lua     vim keys and the : / command line
scripts/pane.lua    the two planes, the popup's bubble, the camera, the dither scrim, pointer maths
scripts/draw.lua    drawing both canvases: text, gutter, bars, swatches, cursor
scripts/hl.lua      tokens (app.lex), problems (app.lint), what strings name
scripts/hint.lua    the popup, on its own canvas (CP): asset hints and the colour wheel
scripts/files.lua   the file list
scripts/gizmo.lua   move mode: selecting, arrows, dragging
scripts/source.lua  finding an entity's make() call and writing a move into it
```

## Things that cost time once

- **The app's camera isn't known in `main()`.** `app.view()` is all zeros until
  the app has drawn a frame, so the pane opens from `loop()` a few frames in
  (`boot_tick`).
- **Mesh corners snap to 1/16 unit.** A pane a unit across comes out a
  different size than asked for. The planes are built 32 times bigger with
  `e.scale = 1/32`, and `P.hw` / `P.hh` hold the size they really are, because
  `pane_hit` (pointer to canvas pixel) needs the true one.
- **Entities don't blend.** `tint` alpha does nothing, but clear texels are
  skipped, so the dimming is an ordered dither. Its levels are images painted
  onto one texture name (`ec_dim`): setting an entity's `.tex` to another
  texture maps the model's uvs wrongly.
- **An app reload leaves this overlay alone.** `app.swap` answering `root`
  (or `app.reload`) drops only the app's models, repacks only the app's
  textures (an overlay's sit in their own region of the atlas) and keeps the
  camera of an overlay driving the view, so nothing needs rebuilding.
  `pane_restore` is for a refit, which changes the meshes: it builds them
  under new names, since giving an entity the asset name it already has
  keeps its old model. (`app.reload` on an older engine, which wiped every
  model, still calls it.)
- **The font's lowercase is opt-in.** `image:text(s, x, y, colour, true)`;
  without the flag `a`-`z` draw as capitals.
- **Image coordinates:** an integer is a pixel, a float is a fraction of the
  image. Keep them whole (`//`, `flr`).
- **Everything the buffer does goes through `ed_key` / `ed_text`** (main.lua),
  and the pointer through `mouse_click` / `MOUSE_FAKE`, so a test drives the
  same code the keyboard does.

- **The popup isn't on the pane.** It is drawn on `CP` and shown on the
  bubble (`P.pop`), which moves every frame. `PU.x`, `PU.y` are still pane
  pixels (where it would lie flat); a pointer ray is tested against the bubble
  first (`pop_hit`) and answers in that same space. `pop_point` is its
  inverse; check any change to the bubble's motion against `app.pick(true,
  ...)`, which must name the same `ec_pop` texel.
- **Clear pixels are real holes.** `image:rect(..., "0000")` writes alpha 0,
  and the planes skip those texels: the page's round corners are made so.

## Testing

Copy `scripts/` into a scratch overlay folder, add a `zz_test.lua` defining
`TEST_HOOK()` (the loop calls it), and run it over a scratch copy of a game:

```sh
chor path/to/gamecopy --overlay path/to/overlaycopy
```

A test step calls `ed_key("f3", false, false)`, `ed_text(":25")`, sets
`MOUSE_FAKE = { x, y, m1, vx, vy, vz }`, and prints what it asserts on
(`B.lines[n]`, `E.msg`, `PU.kind`, `G.sel`). `pane_point(px, py)` gives the
world point of a canvas pixel, to aim a ray or to `app.project` onto the
screen; `app.pick(true, sx, sy)` is the engine's independent answer to which
canvas pixel is under a screen point. Give the game its own `TEST_HOOK` that
prints its state, to see what a save did to it (a function swap keeps its
counters running; a reload restarts them). Use a fresh copy of the game each
run: saving and move mode write into it.

What a scripted test can't cover: real key focus, key repeat and the real
mouse. Those need a hands-on check.

## Desktop layout (`pane_size`)

A cell is `READ_DP` logical pixels across, so `COLS` is however many fit
(`MIN_COLS`..`MAX_COLS`) and the rows follow at square pixels. A landscape
window at least `SPLIT_DP` wide is split: the pane rests at `P.rest` in the
left half (`P.cx` on screen) and the camera turns left by `P.yaw_off` as the
pane swings in, which slides the app's middle into the right half. The turn
is a real yaw (`cam_turn`), with the scrim carried along so the pane holds
still on screen; `P.f`, `P.r`, `P.u` are recomputed with it, so `pane_hit`
and `pop_frame` follow. It eases with the swing, so move mode (F4) and
sleeping hand the app its own camera back. A refit measures in the turned
frame (`P.yaw`), since that's what the last frame was drawn with.

The scene normally renders far below the window (720 across), and the pane is
in the scene: `pane_open` asks for `attr{resolution = window width}`. From an
overlay the engine holds that only while the overlay is awake, and gives the
app's own back when it sleeps or closes.

`nudge_tick` turns a change of `E.cy` into a kick on a damped spring added to
`P.ang` (`NUDGE` a line, three lines at most per frame).

Themes are `THEMES` in draw.lua: plain tables of every `C` field. F6 steps
through them (`theme_next`).

## Handing over to another tool

Shift+Enter in a string that names a texture or model (`asset_open`, hint.lua)
calls `app.tool('paint' | 'model', name)`: the engine puts this editor to
sleep and wakes or opens that tool with `wake('open', name)`. image-chor opens
the texture flat in its zoomed canvas; model-chor opens the app's entity of
that model nearest its camera.

The way back: the engine tells the tool who sent it (`wake('open', asset,
from)`), and its "to the code" key (`E` in image-chor, `j` or CODE in
model-chor; Esc also, from image-chor's by-name canvas) calls
`app.tool(from)`, which wakes this editor as it was left. For something
picked in the scene instead, the tool calls `app.tool('edit', 'file:line')`
with the entity's `make` line from `app.ents()`, and `wake('open', where)`
here runs `goto_where` (files.lua): the path may be just the file name, and
the line lands mid-pane. Opened fresh, the editor keeps it in
`E.goto_where` until `boot_tick` has the pane up.

## Touch layout

`pane_open` asks `attr()` what kind of screen it is on. On a desktop see
*Desktop layout* above. On a phone or tablet
(`attr().touch`) `pane_fit` picks the columns so a letter is at least
`LETTER_DP` logical pixels wide, fills what the system bars (`attr().inset`)
and the engine's gear (`GEAR_DP`) leave, and lifts the pane by `P.up` so it
sits between them. `COLS` is therefore set at open, not a constant. The layout
is not redone when the phone turns: close and open the editor. To try it on a
desktop, run `CHOR_FORM=phone chor ...` in a phone-shaped window.

## Sleeping, waking and being closed (`scripts/leave.lua`)

Ctrl+E puts the editor to sleep in the engine and wakes it as it was; it no
longer closes it. `:q` and friends still close it (`pane_close`, then
`app.close()`). The engine calls `wake()` when the editor is shown again and
after the app reloads under it; neither rebuilds the pane, which the engine
keeps.
When the app is about to be dropped the engine calls `close()`; with unsaved
changes it returns false and sets `E.leaving`, which draws a question over the
pane and routes every key and click to `leave_key` / `leave_click`: save (then
close), drop (close), or back (`app.stay()`).

The engine asks before the sleep (`doze(now)`): the editor answers false,
sets `E.dozing` and `P.goal = 0`, and `pane_tick` calls `app.doze()` once the
pane has swung away. `wake('wake')` swings it back in from `P.t = 0`
(`wake('reload')` only refreshes the entity names). Keys are ignored while `E.dozing`.

## Refitting to the window (`pane_watch`, `pane_refit`)

`pane_watch` polls `attr()` every ten frames; half a second after the window
last changed size, `pane_refit` kills the four pane entities and runs
`pane_open` again on the view it first opened on (`P.keep_v`). A texture
keeps its first size, so each fit draws under new names (`CANVAS`, `FRONT`
are variables). The scrim's uvs are scaled so a tall window stays inside the
square dither texture.

## The scope flash (`scripts/flash.lua`)

After a save that swapped only function bodies, `flash_scopes(names)` finds
each function's lines (`scope_of`: its header to the first `end` at the same
indent) and `draw_line` tints them and draws a bar at their left edge,
fading in four steps over `FLASH_T` frames. Any edit drops it (`touch`).
