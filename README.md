# Reel

Make playable animatics: image layers, a keyframed camera (pan, zoom, rotate, ease),
image swaps at any time, subtitles and sound, cut into clips that the viewer clicks through.
Export a video or a playable. Targets: Windows, Linux, Android (equal).

Stack: Odin core, SDL3, Iske (UI description language), Clay. Every library sits behind one wrapper.

Design: `design/` (proposal, UX plan). Status: **step 7 of the build: the editor** (about half done). State, rules and the remaining tasks: [`design/HANDOVER.md`](design/HANDOVER.md).
It has run headless only (SDL offscreen + software renderer), not yet on a real screen or on Android.

## Layout

| Folder | What |
|---|---|
| `core/` | Records and pure procs. No I/O, no libraries. |
| `store/` | File edge: project text file (write, read), safe rename, live folder scan. |
| `platform/` | SDL3 wrapper: window, events, textures, 2D drawing. Only package that imports SDL3. |
| `text/` | SDL3_ttf wrapper: fonts, measure, draw. |
| `img/` | Picture decoder wrapper (`core:image`: PNG, JPEG, BMP, TGA, QOI). |
| `ui/` | Iske + Clay wrapper: reads `.layout`/`.style`, draws the Iske view with Clay through `platform/` and `text/`, sends taps and typing back. Only package that imports Iske or Clay. |
| `iske/` | A pinned copy of Iske's Odin parts (`impl/odin`, `wrappers/odin/clay`); `iske/PIN` = the commit. `tools/iske_pull.sh` updates it. |
| `app/` | The shell: owns state, runs the loop, draws the screen. `main.odin` = desktop entry. |
| `assets/fonts/` | Noto Sans + a Material Symbols subset (licenses inside; `tools/fonts_build.py` makes them). |
| `tests/` | Headless tests for `core/` and `store/`. |
| `docs/` | Guides for people: the text file. |
| `tools/demo/` | Writes a small demo project (3 layers, 3 cuts, swaps, subtitles). |
| `tools/shot/` | Draws given frames headless and saves them as TGA (for checks without a screen). |
| `tools/bench/` | Speed check of `frame_build` on a big project. |
| `tools/fnlen.py` | Checks the 30-line limit per proc. |
| `tools/uishot/` | Draws one Iske case with the `ui` package, headless, and prints each text's place (dp). |
| `tools/uicheck/` | Draws a case with Iske's DOM wrapper (browser) and with `ui`, and lists the texts that differ (see its README). |

## Core in one screen

- Time is integer frames at `Project.fps`. A child (key, swap, subtitle, sound) has `rel`: frames from the start of its **cut**. Moving a cut moves its children.
- A **clip** is not stored: it is a run of cuts that ends at the first cut with `wait = true` (`clips_get`).
- `frame_build(p, t)`: what to draw at time t (camera, each layer's image, placement, opacity; the subtitle).
- `sounds_find(p, t)`: the sounds that play at t and their offsets. A sound with `cut = 0` is a music bed.
- `play_apply(p, state, input)`: playback. A click goes to the next clip; back goes to the previous clip; Auto plays through.
- Edits: builders (`cut_add`, `cut_create`, `key_set`, `swap_set`, `clip_end_set`, ...) return Ops; `edit_apply` applies them and keeps undo (`undo_apply`, `redo_apply`).
- Layer `depth` scales every camera effect: pan by depth, zoom by zoom^depth, roll by rot*depth.
- Strings in records belong to the project's arena (the shell frees it when the project closes).

## Check (desktop or phone)

```sh
odin test tests -vet -strict-style
python3 tools/fnlen.py
odin run tools/bench -o:speed
```

On the phone (proot Arch) binaries cannot run from /sdcard, so add `-out:/root/bin/reel-tests` (tests) or `-out:/root/bin/reel-bench` (bench).

## Run (desktop)

Needs SDL3 and SDL3_ttf (3.2 or newer) installed.

```sh
odin run tools/demo -- /tmp/reel-demo          # write the demo project
odin run app -- /tmp/reel-demo                 # open it
odin run tools/shot -- /tmp/reel-demo /tmp/shots 1280 800 20 100   # headless frames
```

Keys: Space play/pause, Right or Enter next clip, Left previous clip, A Auto, Esc quit.
Tap or click the picture for the next clip; drag on the bar to seek.

## Project files

A project is a folder with `project.reel`: a text file in the style of Iske, easy to read, write by hand, script and diff.
Guide: [`docs/text-format.md`](docs/text-format.md). Rules: `design/4-text-format.md`.
`store.text_build` writes it, `store.text_parse` reads it (two passes; lines it does not know are kept and listed).
Old JSON project files still open. `store.project_export_json` writes JSON (no button yet; parked).

The library (`# Media`) is the middleman: swaps and sounds name a media item, never a file, so one path change replaces a file everywhere.
`Project.folder` is the live folder: `store.folder_scan` lists its pictures and sounds and `core.library_sync_build` adds new ones.
Every library file is checked on each scan; a file that went away keeps its record with stamp 0 (`core.media_missing_list`).
A file from a newer Reel is refused, not damaged.
