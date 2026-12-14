# Reel

Make playable animatics: image layers, a keyframed camera (pan, zoom, rotate, ease),
image swaps at any time, subtitles and sound, cut into clips that the viewer clicks through.
Export a video or a playable. Targets: Windows, Linux, Android (equal).

Stack: Odin core, SDL3, Iske (UI description language), Clay. Every library sits behind one wrapper.

Design: `design/` (proposal, UX plan). Status: **steps 1-2 of the build: core, save/load, live folder**. No window yet.

## Layout

| Folder | What |
|---|---|
| `core/` | Records and pure procs. No I/O, no libraries. |
| `store/` | File edge: project save/load (JSON, safe rename), live folder scan. |
| `tests/` | Headless tests for `core/` and `store/`. |
| `tools/bench/` | Speed check of `frame_build` on a big project. |
| `tools/fnlen.py` | Checks the 30-line limit per proc. |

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

## Project files

A project is a folder with `project.reel` (JSON, readable, git-friendly). `Project.folder` is the live folder:
`store.folder_scan` lists its images and sounds; `core.library_sync_build` adds new images and updates changed ones.
A file that went away keeps its record (the UI shows it as missing). A file from a newer Reel is refused, not damaged.
