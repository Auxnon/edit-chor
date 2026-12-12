# edit-chor

The source editor for [Petrichor64](https://github.com/Auxnon/petrichor64): the
**Ctrl+E** overlay. Over any running app that hasn't set `attr{lock=true}`, it
swings a pane in from the left, dims the app behind it, and lets you edit the
app's scripts while it runs. Saving reloads only the functions you changed, so
the app keeps its state.

On a big window the pane takes the left half, and the app turns aside to fill
the right half rather than hide behind the page. The letters are sized for
reading, so a bigger window shows more of the file, not bigger text, and the
scene renders at the window's own resolution while the editor is up, so they
stay sharp. Moving through the lines kicks the pane's tilt by a hair.

The pane is two planes a hair apart: an opaque page behind, the letters alone
in front. It swings in a little too far, settles turned slightly away on the
right and keeps breathing there. Popups ride a third plane, the bubble, which
springs out in front of the letters and rocks on two axes, so the perspective
never draws it quite the same twice. The pointer still lands exactly where
you click, on the pane and on the bubble.

The face in the title bar says how things stand: `(^_^)` all saved, `(o_o)`
unsaved changes, `(>_<)` a problem in the file, `(-.-)z` the app is paused.

## Keys

| | |
|---|---|
| Ctrl+S | save, and reload as little as the change allows |
| F2 (or Ctrl+B) | the file list: up/down, enter or click to open |
| F3 | switch between plain keys and vim keys |
| F4 | move mode: drag the app's entities (below) |
| F6 | next colour theme: petrichor, storm, moss, dawn, night |
| F8 | pause or resume the app |
| Shift+Enter | in a texture or model name: open it in the image or model editor |
| Ctrl+E | put away, and bring back as it was (`:q` closes) |

**Plain keys:** arrows, home/end, page up/down, Ctrl+left/right by word,
Ctrl+Z / Ctrl+Y undo and redo, Ctrl+D deletes the line, Ctrl+up / Ctrl+down
add to or subtract from the number at the cursor.

**Vim keys:** `h j k l`, `w b e`, `0 ^ $`, `gg G`, counts; `i a I A o O`;
`x`, `r`, `J`; `d c y` with `w e b $ 0` or doubled (`dd cc yy`), `D C`; `p P`;
`u` and Ctrl+R; `/text`, `n`, `N`; `:w`, `:q`, `:wq`, `:12`. Ctrl+A / Ctrl+X
add to or subtract from the number at or after the cursor, in its last decimal
place (`0.05` becomes `0.06`), and flip `true` / `false`.

## What it knows about your code

- **Highlighting** comes from the engine's language analysis (the same one the
  language server uses), and problems show in the gutter and the status line
  without running anything.
- **Asset names.** A string passed to a command that looks something up
  (`make`, `tile`, `hit.ray`, `smpl`, ...) is coloured by what it names in the
  running app: green a texture, violet a model, orange a sound. One that names
  nothing is underlined red. Typing in such a string opens a list of matching
  names just above it, with the string marked: Enter takes one, Up / Down
  (or Ctrl+N / Ctrl+P, or the pointer) move through it, and Escape or moving
  the cursor out of the string closes it. Only typing opens it: the cursor
  passing through a string doesn't.
  `tex('name')` and `mod('name')` get the same list, of textures and models.
  With the cursor in a name, Shift+Enter hands over to the image editor
  (a texture) or the model editor (a model, opened on the app's nearest
  entity showing it). There, `E` (image editor) or `j` (model editor) comes
  back here, where you left off; for something you clicked in the scene
  instead, it opens the line that made it.
- **Colours.** A colour string (`sky:fill('35A')`) wears its colour on its
  quotes. Put the cursor in it, or the pointer on it, for a colour wheel: click
  the disc for hue and saturation, the bar for brightness, and the string is
  rewritten in the form it had.

## Saving

Ctrl+S writes the file and tells you what the engine did with it:

- `swapped loop, draw_hud`: the edit stayed inside those functions, so only
  they were redefined. Globals, entities and the camera are untouched, and
  `main()` does not run again.
- `app reloaded: top-level code changed`: something outside a function
  changed, so the app restarted.
- `saved, not applied: line 12: ...`: it doesn't compile yet. The file is
  written and the app keeps running what it had.

## Move mode

F4 swings the pane away. Click an entity and three arrows appear on it: drag
one to slide it along that axis (Shift snaps to quarters), or nudge with the
arrow keys and page up/down. Enter opens the line that made it.

A move is written back into the source when the position is a constant: one
`make("asset", x, y, z)` in the app's scripts has that asset and plain numbers
equal to where the entity stood. Otherwise (a position worked out by code, an
entity code has moved since, two identical calls) the entity still moves live,
and the status line says its source was left alone.

## How it gets into chor

Petrichor's `studio` feature (on by default) fetches the latest `main` of this
repo when the engine is built and compiles `scripts/*.lua` into `chor`. An
overlay gets the privileged `app.*` table, so its code always comes from the
engine binary, never from the app being edited.

## Working on it

Run it from disk over a game, no rebuild needed:

```sh
chor path/to/game --overlay ~/projects/edit-chor
```

To build `chor` with your local checkout instead of the latest on GitHub:

```sh
EDIT_CHOR_DIR=~/projects/edit-chor cargo build --release
```

`scripts/main.lua` is the entry point; the header comment of each script says
what it owns. See AGENTS.md before changing anything.
