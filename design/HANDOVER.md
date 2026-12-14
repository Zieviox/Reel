# Reel handover

2026-12-14. Same text as the Claude Doc "Reel handover" (https://claude.ai/artifact/9Vt3FYLcjDFkPtT6EE1mET).

## Status

Steps 1 to 6 are done and pushed. Step 7 (the editor) is about half done: the editor draws and takes taps, but camera moves, file picking and sheets for sound are not built. Steps 8 (Android) and 9 (export) are not started.

Nothing in Reel has run on a real screen or on Android. Every check ran headless (SDL offscreen driver, software renderer) in the cloud container.

| Step | What | State |
| --- | --- | --- |
| 1 | Core model: cuts, clips, keys, swaps, subtitles, sounds, ease, undo | Done, tested (25 tests) |
| 2 | Store: project save and load, live folder scan, library sync | Done, tested |
| 3 | Platform, text and picture wrappers; player window; 3 subtitle themes | Done; Gtex accepted the themes |
| 4 | Text save file + guide (`docs/text-format.md`) | Done, tested |
| 5 | Iske in Odin (`impl/odin`, on the Iske branch) | Done: 17 of 18 shared cases match the JS output (not `guide`) |
| 6 | Clay wrapper for Iske + Reel's `ui` package | Done: measured against the DOM wrapper, 18 cases + 5 dark |
| 7a | Input to the UI: taps, drags, wheel, typing, screen keyboard, custom element touches | Done, untested by hand |
| 7b | Editor layout in Iske + commands | Done in part (see task T1) |
| 7c | Stage and Timeline drawing | Done in part (see task T5) |
| 7d | Board drawing | Done in part (see task T5) |
| 7e | Gestures: camera, layer move, nudge, clip handle, pinch | Not started (task T3) |
| 7f | Add images and sound, Replace file, missing files | Not started (task T4) |
| 8 | Android build | Not started (task T2) |
| 9 | Export: video + playable pack | Not started (task T8) |

What the editor does now (seen in headless shots only):

- Top bar: title, undo, redo, Preview, menu. Transport: previous clip, previous frame, play or pause, next frame, next clip, Board or Timeline switch.
- Timeline: ruler, clip bar with click points, camera keys, one lane per layer with its swaps, words, sound; the playhead stays in the middle.
- Board: one card per cut (first frame, number, length, a dot when the cut waits for a click).
- Taps: a lane selects the camera or its layer; the clip bar selects a cut; the ruler moves the playhead; a card selects its cut; the Stage selects the top layer under the finger (else the camera).
- Drag on the Timeline scrubs. Wheel scrolls the lanes; ctrl + wheel zooms.
- Toolbar: add cut, Images sheet, Subtitle sheet, key on or off at the playhead, delete cut, clear the selection. A tap on an image swaps the selected layer to it at the playhead; with no layer selected it makes a new layer.
- Preview runs the old player full screen; Esc comes back at the same frame.

Latest headless shots: `/mnt/project-files/reel/shots/editor/` (Timeline, Board, side by side; demo project at 412 x 915 dp).

## Where things are

Two private-branch repos hold all the work. Nothing is merged to `main` in either repo.

| What | Where |
| --- | --- |
| Reel code | `Zieviox/Reel` (private), branch `claude/project-thread-0cgbdz`, last commit `31b91af` |
| Iske Odin + Clay wrapper | `Zieviox/Iske` (public; old URL `Zieviox/iske` redirects), branch `claude/project-thread-0cgbdz`, last commit `d477137` |
| Iske copy inside Reel | `iske/` in Reel, pinned by `iske/PIN` (now `d477137`); update with `tools/iske_pull.sh` |
| Design (stage 0) | Reel `design/`: `0-proposal.md`, `0-ux-plan.md`, `0-ui-ux-reference.md`, `4-text-format.md` |
| Text file guide | Reel `docs/text-format.md` (copy: `/mnt/project-files/reel/text-format-guide.md`) |
| Shots | `/mnt/project-files/reel/shots/` (`subtitles-*`, `ui-check/`, `editor/`) |
| Project memory | `project-reel.md`, `project-reel-ui.md` |
| Thread | Reel thread in this project |

Reel's packages (each library behind one wrapper; only the wrapper imports it):

| Package | Job | Library |
| --- | --- | --- |
| `core/` | Records and pure procs: model, timing, frame, play, edit builders, undo | none |
| `store/` | Text project file, live folder scan, library sync | none |
| `platform/` | Window, events, textures, 2D shapes, text input on or off | SDL3 |
| `text/` | Fonts, measure, draw | SDL3_ttf |
| `img/` | Picture decode, TGA save | `core:image` |
| `ui/` | Iske app + Clay layout + drawing through `platform` and `text`; input; data from the app | Iske, Clay |
| `app/` | The shell: editor (`editor*.odin`, `timeline*.odin`, `board.odin`, `touch.odin`, `custom.odin`) and player (`draw.odin`, `bar.odin`, `input.odin`, `subtitle.odin`) | none |
| `assets/ui/` | `editor.layout` (the editor in Iske), `reel.style` (copy of Iske `spec/default.style`) | |
| `assets/fonts/` | Noto Sans 400, 500, 600; Material Symbols subset (`icons.txt`, `icons.codepoints`) | |
| `tools/` | `demo`, `shot`, `uishot`, `uicheck`, `bench`, `fnlen.py`, `fonts_build.py`, `iske_pull.sh` | |

Iske branch content: `impl/odin/` (about 4.4k lines, own ordered JSON value), `wrappers/odin/clay/` (Clay layout of the Iske view, input, typing), new icon symbols in both `impl/js` and `impl/odin` (listed in `spec/SPEC.md`, section "Eval and potential revision").

## Rules from Gtex

These rules are Gtex's own decisions. The newest decision wins over an older one. Only Gtex's words change a rule.

Code:

- At most 30 lines in each function, honest formatting (no packed lines). Check with `python3 tools/fnlen.py`.
- Data-oriented and functional: flat records, pure procs, side effects at the edges, no OOP.
- Every external library sits behind ONE thin wrapper, Odin `vendor` too. Library types never leave the wrapper. In Reel: SDL3 only in `platform/` and `text/`, `core:image` only in `img/`, Iske and Clay only in `ui/`.
- The core is always Odin. Fix root causes; a guard only when no real fix exists.
- Names: `noun_verb`, verbs from the closed list in the architecture-design skill. No deprecated words anywhere.
- Implement only the Iske parts Reel needs. Iske rules and behaviour live in `impl/odin`; the Clay wrapper only lays out, draws and forwards input. Iske anti-CMake rule: a new Iske feature replaces or generalizes an old one, or gets a written reason in the SPEC.
- The Iske Odin work stays on its branch. It is stress-tested through Reel and offered to Iske `main` LATER. Do not merge it now.

Product (decided 2026-12-14):

- True cross-platform: PC and Android are equal first targets.
- Export a video AND a playable click-through (visual novel style). A tap or click = next clip. Subtitles and audio are in v1.
- A cut owns its children (keys, swaps, subtitles, sounds); their times are relative to the cut start. A clip = a run of cuts that ends at the first cut that waits. Music beds belong to the project (`Sound.cut` = 0).
- The text file is the ONLY save file. JSON export is parked (only `store.project_export_json` exists, no UI).
- Live folder with auto add. No limit on any count (layers, cuts...).
- The UI can tuck away to the Stage and one thin bar (play, seek with key marks, Auto).
- Custom elements are written `~name` in Iske (`~stage`, `~timeline`, `~board`).
- Branching, screenplay import (Fountain first) and JSON export come later.

Work:

- UX is first class. UI values come from standards (M3 tokens, Android 48 dp, WCAG 2.2) and are measured from pixels, never eyeballed. Check past decisions before any UI proposal.
- Write in ASD-STE100 (Simplified Technical English): UI text, docs, posts. Keep replies and docs short.
- Never jump to code while a question is under discussion. Never skip a step Gtex asked for.
- Test only what changed. Gtex builds on the phone (Termux, proot Arch ARM): give terminal steps ONE AT A TIME; binaries cannot run from `/sdcard`, so build with `-out:/root/bin/...`.
- Commit only to `claude/project-thread-0cgbdz` in both repos. Never force-push.

## Build, test and check

All commands run from the Reel folder. The cloud container has Odin `dev-2026-10` in `/opt/odin` and SDL3 3.4.2 + SDL3_ttf 3.2.2 in `/opt/sdl3`. On a desktop with SDL3 installed system-wide, leave out `-extra-linker-flags`.

```sh
L='-extra-linker-flags:-L/opt/sdl3/lib -Wl,-rpath,/opt/sdl3/lib'

# 1. Tests (core, store, text file): 25 pass
odin test tests -vet -strict-style

# 2. 30-line limit
python3 tools/fnlen.py

# 3. Type check each package (odin check does not take linker flags)
for p in core store platform text img ui app; do odin check $p -vet -strict-style -no-entry-point; done

# 4. Build the app
odin build app -out:/tmp/reel "$L" -vet -strict-style

# 5. Demo project, then the editor on a desktop
odin run tools/demo "$L" -- /tmp/reel-demo
/tmp/reel /tmp/reel-demo

# 6. Headless shots of the editor (2 px per dp = a phone)
odin build tools/shot -out:/tmp/reelshot "$L"
SHOT_DP=2 /tmp/reelshot /tmp/reel-demo /tmp/shots 824 1830 edit:30 board:30
```

`tools/shot` frames: a number draws the player; `edit:N` the editor with the Timeline; `board:N` with the Board; `box:N`, `movie:N`, `bar:N` the player with that subtitle look. It writes `shot-<i>.tga`.

Iske side (in the Iske checkout):

```sh
odin test impl/odin/tests -vet -strict-style      # Odin trees vs test/cases/*.tree.json
node test/run.mjs                                 # JS shared cases
odin check wrappers/odin/clay -vet -strict-style -no-entry-point
```

After an Iske change: commit it on the Iske branch, then in Reel run `sh tools/iske_pull.sh claude/project-thread-0cgbdz <path to the Iske checkout>` and commit `iske/` with the new `iske/PIN`.

Look check against the DOM wrapper (cloud only; needs Playwright, PIL and the full Material Symbols font): `ICONS_FONT=<font> sh tools/uicheck/check.sh <Iske checkout> <case> [dark]`. See `tools/uicheck/README.md` for the known differences. Run it after any change to `wrappers/odin/clay` or `ui/draw.odin`.

New icon: add its Material Symbols name to `assets/fonts/icons.txt`, run `python3 tools/fonts_build.py <NotoSans variable> <MaterialSymbolsOutlined full> <codepoints>`, then `git checkout` the three Noto files (the script rewrites them with new timestamps only). A symbol for Iske layouts also goes in `ICONS` in BOTH `impl/js/src/grammar.js` and `impl/odin/grammar.odin`.

## Remaining tasks

Do the tasks in this order. T2 comes early because Gtex tests on the phone, and touch can only be tested there. Each task ends with: tests pass, `fnlen.py` clean, headless shots in `/mnt/project-files/reel/shots/`, a commit on the branch, a short report to Gtex.

| # | Task | Size (estimate) |
| --- | --- | --- |
| T1 | Finish the editor commands and sheets | 1 to 2 sessions |
| T2 | Android build | 1 to 3 sessions |
| T3 | Stage gestures: camera and layers | 1 to 2 sessions |
| T4 | Files: add, replace, missing, remove unused | 1 to 2 sessions |
| T5 | Timeline and Board: finish | 1 to 2 sessions |
| T6 | Audio playback | 1 session |
| T7 | Tuck mode in the editor | half a session |
| T8 | Export: video and playable pack | 2 to 3 sessions, needs a Gtex decision first |
| T9 | Speed: index children by cut | half a session |
| T10 | Later: Iske upstream, DOM wrapper quirks | not now |

### T1. Finish the editor commands and sheets

The layout (`assets/ui/editor.layout`) and the command switch (`app/editor_run.odin`, `command_run` and `tool_run`) exist. Some toolbar actions and sheets do nothing yet.

1. Delete for every selection: add core builders `subtitle_delete`, `sound_delete`, `layer_delete` (a layer takes its swaps and keys with it) in `core/edit_parts.odin`, with tests in `tests/edit_parts_test.odin`. Call them from `delete_run`.
2. Select a subtitle and a sound on the Timeline (tap on its block in `timeline_tap`). The Subtitle sheet then edits the selected subtitle: fill `SUB_TEXT` and `SUB_WHO` from it, and Save writes it back (a new builder `subtitle_set`).
3. Click point for a selected cut: add `Click x :: @CUT_WAIT` or a `@wait_toggle` button to the toolbar row (`hd@SEL_CUT-`); call `core.cut_wait_set`.
4. Layers sheet: show and hide (`Layer.hidden`), rename, move up and down (non-drag way, WCAG 2.5.7). Each is one builder + one command.
5. Keys: Ctrl+Z and Ctrl+Shift+Z for undo and redo in `editor_key_apply` (the platform now sends `ctrl`).
6. Keep the toolbar to M3 docked toolbar values: 64 dp high, icon buttons 48 dp. Check the toolbar with `tools/uicheck` (the DOM drawing of the same layout is the reference).

Done when: every button and sheet line in `editor.layout` runs a command; one shot per selection kind (none, camera, layer, cut, subtitle, sound); new builders tested.

### T2. Android build

Nothing for Android exists yet. Gtex builds on the phone: Android SDK `/root/android/sdk`, Gradle `/root/gradle-9.8.1`, Arch clang (see project memory, "Phone dev setup").

1. Look up the current Odin way to build for Android arm64 (target and subtarget names change between Odin versions) and the SDL3 Android project template (`SDLActivity`). Do not use memory for these.
2. Build SDL3 and SDL3_ttf for `arm64-v8a` with the NDK. Build Clay for Android arm64 with `iske/wrappers/odin/clay/clay/build-clay.sh` and the NDK clang (the `linux-arm64/clay.a` there is for Linux, not Android).
3. Files: `ui.file_read` and the font paths use plain file paths. On Android, fonts and layouts sit in the APK assets. Add a read in `platform/` that uses `SDL_LoadFile` (it reads APK assets) and use it for assets.
4. Project folder: pick where projects live on Android (app folder on shared storage, or a folder Gtex picks). Ask Gtex, recommend one.
5. Gradle project under `android/` that packs `assets/` and the `.so`. A script `tools/android_build.sh` that does all steps.
6. Give Gtex the build as single steps, one at a time.

Done when: the APK installs on Gtex's phone, opens the demo project, taps work, the screen keyboard opens for the Subtitle field, the system back gesture does not fight the Timeline edges.

### T3. Stage gestures: camera and layers

`app/touch.odin` now does taps only on the Stage (select the top layer under the finger, else the camera). Plan: `design/0-ux-plan.md` sections 5 and 13.

1. Target chip at the Stage's top left: shows `Camera` or the selected layer's name. With nothing selected, gestures only select.
2. Camera selected: one-finger drag = pan, two-finger pinch = zoom, twist = roll. Mouse: drag = pan, wheel = zoom, Shift + drag = roll. Each writes keys at the playhead (`core.key_set` for `Cam_X`, `Cam_Y`, `Cam_Zoom`, `Cam_Rot`).
3. Layer selected: drag moves the layer (`Layer.x`, `Layer.y`, not keyed: only opacity has keys in the model). Pinch scales it. Ask Gtex if layer moves must be keyed too; that is a model change.
4. One undo step per gesture: apply ops live without history while the finger is down, then one `edit_apply` at release.
5. Single-pointer way (WCAG 2.5.1): World view switch that zooms out and draws the camera frame with handles (move, corner = zoom, top knob = roll), plus number fields in a sheet.
6. Nudge buttons for a selected key, swap or subtitle in time: one frame per tap, hold repeats.
7. Clip handle on the clip bar: drag the end of a clip to another cut line (`core.clip_end_set`).

Done when: journey J3 (camera push-in) works in 4 taps + 2 gestures in a headless test of the touch procs, and on the phone after T2.

### T4. Files: add, replace, missing, remove unused

The model already treats media as a middleman: swaps and sounds point to a media id; `Media.stamp` = 0 means missing. The layout has `Add images`, `Remove unused`, the Missing sheet and `@relink`, but no command does the file work.

1. File picker in `platform/`: `SDL_ShowOpenFileDialog` (async: the answer comes in a callback; turn it into an event). On Android it gives `content://` addresses: copy the picked file into the project folder, so the store keeps plain relative paths.
2. Add images: pick many; copy into the project folder; the live folder scan adds them. With more than one picked, ask "As cuts" or "As layers" (UX plan section 12; `core.cuts_from_images_create` exists).
3. Sound: pick a file; it lands at the playhead in the current cut (`Sound.cut` = the cut; music beds `cut` = 0).
4. Replace file: on a library row, pick a new file; set `Media.path`; every swap that uses it changes (journey J9).
5. Missing sheet: opens by itself when `MISSING` is not empty after load; Find = pick the file, then relink the other missing files by name in that folder (decided 2026-12-14).
6. Remove unused: media with no swap and no sound.
7. Stage placeholder for a missing image: a checker pattern with the file name.

Done when: journeys J1, J6, J9 work; a project with a moved folder shows the Missing sheet and relinks all files with one pick.

### T5. Timeline and Board: finish

1. Zoom without pinch (WCAG 2.5.1): `-`, `+`, `Fit` buttons; pinch zoom with two fingers.
2. Drag direction lock: a mostly vertical drag scrolls the lanes, a horizontal one scrubs.
3. Lane names: now drawn over the blocks at the left. Measure and propose a fixed name column (cite M3 values), ask Gtex before changing.
4. Tap a swap block: the Images sheet opens for that swap. Tap a key: the ease picker sheet (presets in `core.Ease`; each option shows its curve).
5. Selected cut: outline on the Timeline and the Board.
6. Board: scroll when the cards do not fit; click point chip between cards (tap = toggle `Cut.wait`); move left and move right buttons; a shared bar under the cards of one clip; first subtitle line on each card.
7. Phone layout: Stage and Timeline now split the free height equally (both custom elements grow). Check on the phone; if the Stage must keep 16:9, add a size option to custom elements in Iske (needs a SPEC note and Gtex's OK).

Done when: shots for 1, 30 and 200 cuts; Board and Timeline stay under 16.7 ms a frame on the phone (measure).

### T6. Audio playback

`core.sounds_find(p, t)` gives the sounds that play at t and their offsets. Nothing plays sound yet.

1. A new wrapper package `snd/` (SDL3 audio stream; WAV with `SDL_LoadWAV`; OGG with a decoder behind the same wrapper).
2. Play in the editor and the player: start, stop and seek with the playhead; silent while scrubbing.
3. Waveform in the Sound lane (peaks computed once per file).

Done when: the demo plays its rain sound in sync after a seek, on PC and on the phone.

### T7. Tuck mode in the editor

Gtex rule: the UI can tuck away any time to the Stage and one thin bar (play, seek with key marks, quick Auto). The old player view (`app/draw.odin`, `app/bar.odin`) is that bar. Add `Tuck` to the editor menu; a tap on the bar's edge or Esc brings the editor back.

Done when: tuck and back keep the frame and the selection.

### T8. Export: video and playable pack

Decided: video in any efficient format, click waits ignored; playable = `.reelpack` + one player binary (proposal v2).

1. Ask Gtex first (decision card): video encoder. Options: the platform encoder (Android MediaCodec, PC ffmpeg or OpenH264 behind a wrapper; small files, more work) or a pure-Odin Motion JPEG in AVI (simple, big files). Recommend one with numbers.
2. Export sheet (UX plan section 12): Video or Playable; progress with time left and Cancel; keeps running when the sheet closes; Share (Android) or Open folder (PC) at the end.
3. `.reelpack` = a zip of the text file and the media it uses. The player opens a pack and runs player-only.

Done when: a 30 s demo exports on PC and phone, plays in a stock video player, and the pack opens in the player.

### T9. Speed: index children by cut

Gtex asked for this note: index keys, swaps, subtitles and sounds by cut for 120 Hz (`design/0-proposal.md` section 14). Bench now: `frame_build` 3.7 ms on the phone for 1,000 layers and 300k swaps. Do it when the Timeline or Board measures slow.

### T10. Later (not now)

- Offer `impl/odin` and `wrappers/odin/clay` to Iske `main` after Reel has stress-tested them (Gtex 2026-12-14).
- Report the 5 DOM wrapper quirks to Iske (`tools/uicheck/README.md`, Known differences); PP shows them too.
- Branching, screenplay import (Fountain, then FDX, then plain text rules; no neural nets), JSON export UI.

## Known problems and traps

Each item below cost time once. Read them before you change the code they name.

| Where | Trap | What to do |
| --- | --- | --- |
| Odin | A constant slice (`X :: []string{...}`) passed to a proc that keeps it points to stack memory. | Use a package variable (`X := []string{...}`). This broke the custom elements once (`CUSTOMS`). |
| Odin | `fmt` format strings need `{{` and `}}` for literal braces. | |
| Odin | `odin check` does not take `-extra-linker-flags`. | Use the flag only with `build`, `run`, `test` when they link SDL. |
| Iske grammar | `NAMED_ICONS := [][2]string {` contains `ICONS := [][2]string {` as a substring. | Search with a leading newline (`\nICONS :=`) when a script edits the tables. |
| Iske data | Conditions cannot say "is not x". `hd@X-v` hides when X = v. | The app sends booleans: `SEL_NONE`, `SEL_LAYER`, `SEL_CUT`, `SEL_KEYS`. |
| Iske data | A run's `at` comes as a text like `MEDIA,3`. | `at_index` in `app/custom.odin` reads the number. Rows map back by the same order the app built them in. |
| Iske colours | Only the roles in `ROLES` (`iske/impl/odin/grammar.odin`) exist; an unknown role draws magenta. | No `primary-container` or `tertiary-container`. Use `ui.ui_colour_get` with a listed role. |
| `ui` data | `ui_data_set` swaps between two arenas. Values the person types (`SUB_TEXT`, `SUB_WHO`, `DARK`) must be in `UI_KEEP`, or the next push wipes them. | Add every new `::` binding key to `UI_KEEP`. |
| `ui` draw | A custom draw may change the clip. `ui/draw.odin` puts the UI's clip back after it. | Clip inside `c.clip` (see `custom_draw` in `app/custom.odin`). |
| Clay | The pointer-over list has the top layer only (floating parts capture). Floating `zIndex` is absolute. | Nested floats use the parent layer z + n (`u.z` in the wrapper). |
| Clay | A text element's height is what measure returns. | Measure returns the line height, not the ink height. |
| SDL software renderer (headless only) | Big triangles overflow; rounded rects need upper-then-lower triangle order; RLE crash with static textures. | Split quads, keep the order, use STREAMING textures. The real GPU renderer is not affected. |
| SDL touch | Touch also makes mouse events unless turned off. | `platform_open` sets `HINT_TOUCH_MOUSE_EVENTS` and `HINT_MOUSE_TOUCH_EVENTS` to 0. Keep it. |
| Fonts | SDL_ttf has no letter spacing: words are up to 6 dp narrower than the DOM wrapper's (M3 tracking). | Known difference, not a bug. |
| Fonts | Reel's icon subset has no ligatures. | The app maps names to characters with `icons.codepoints`. The browser check needs the full font (`ICONS_FONT`). |
| Network | The session blocks some hosts (for example `bbc.github.io`, `backlothelp.netflix.com`, `support.apple.com`, `helpx.adobe.com`). | Use another official source or ask Gtex to allow the host. |
| Layout | Stage and Timeline split the free height equally on every window size. | See T5 step 7. The PC layout with side panels (UX plan 4c) is not built. |

Never run on a real screen: the editor, typing, the screen keyboard, the file paths on Android, the speed of the GPU renderer. Say so in every report until it is tested.
