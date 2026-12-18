# Reel handover

2026-12-18. Same text as the Claude Doc "Reel handover" (https://claude.ai/artifact/9Vt3FYLcjDFkPtT6EE1mET).

## Status

Tasks T1 to T7 are done and pushed. T8 is half done: the playable pack works, video export waits for Gtex's encoder choice. The APK builds (`tools/android_build.sh`, guide `docs/android.md`).

Nothing in Reel has run on a real screen or on a phone. Every check ran headless (SDL offscreen driver, software renderer) in the cloud container. The APK was built in the cloud and never installed.

| Step | What | State |
| --- | --- | --- |
| 1 | Core model: cuts, clips, keys, swaps, subtitles, sounds, ease, undo | Done, tested |
| 2 | Store: text project file, live folder scan, library sync, media files | Done, tested |
| 3 | Platform, text, picture and sound wrappers; player; 3 subtitle themes | Done; Gtex accepted the themes |
| 4 | Text save file + guide (`docs/text-format.md`) | Done, tested |
| 5 | Iske in Odin (`impl/odin`, on the Iske branch) | Done: 17 of 18 shared cases match the JS output (not `guide`) |
| 6 | Clay wrapper for Iske + Reel's `ui` package | Done: measured against the DOM wrapper |
| 7 | Editor: commands, sheets, Stage gestures, files, Timeline, Board, audio, tuck | Done (T1, T3 to T7), seen in headless shots only |
| 8 | Android build | Done (T2): APK builds; never run on a phone |
| 9 | Export | Playable pack done; video waits (T8) |

What the editor does now (headless shots only):

- Top bar: title, undo, redo, Board or Timeline, Preview, menu (Tuck, Export, Layers, Add music, Missing files, Fit the timeline, Dark).
- Toolbar per selection: add, Images, Subtitle, Sound, rename, Ease (key), nudge left and right, Click (cut waits), layer up and down, Place (number fields), key at the playhead, delete, clear. Hidden buttons take no room (Iske fix `89e411f`).
- Stage: tap selects; camera: drag pans, pinch zooms, twist rolls, wheel zooms, Shift + drag rolls; layer: the same gestures move, scale and roll it. One undo step per gesture. A chip shows the target.
- Timeline: tap selects a key, a picture block (opens Images for that swap), a subtitle, a sound; drag scrubs or scrolls (direction lock); pinch or `-` `+` zoom; clip handle drags the end of a clip to another cut line; wave in the Sound lane.
- Board: cards scroll; a click point per card (tap = on or off); clip bars; first subtitle line; move cuts left and right.
- Files: pick pictures (more than one: as cuts or as layers), sound, music bed; Replace file; Missing sheet opens by itself and relinks the rest by name; Remove unused (files go to `.removed/`); checker for a missing picture.
- Sound: WAV and OGG through `snd/`, in sync with the playhead, silent while scrubbing.
- Tuck: Menu or T; the bar's back button or Esc comes back with the same frame and selection.
- Export sheet: Playable pack (`.reelpack`, a zip of the text file and `media/`), Open the export folder. `reel <file>.reelpack` opens the player only.

## Where things are

Two private-branch repos hold all the work. Nothing is merged to `main` in either repo.

| What | Where |
| --- | --- |
| Reel code | `Zieviox/Reel` (private), branch `claude/project-thread-0cgbdz`, branch head |
| Iske Odin + Clay wrapper | `Zieviox/Iske` (public; old URL `Zieviox/iske` redirects), branch `claude/project-thread-0cgbdz`, last commit `89e411f` |
| Iske copy inside Reel | `iske/` in Reel, pinned by `iske/PIN` (now `89e411f`); update with `tools/iske_pull.sh` |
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
| `platform/` | Window, events, textures, 2D shapes, text input on or off, file picker, file load (APK assets, `content://`) | SDL3 |
| `snd/` | Audio out, WAV and OGG decode, sample rate convert | SDL3, `vendor:stb/vorbis` |
| `text/` | Fonts, measure, draw | SDL3_ttf |
| `img/` | Picture decode, TGA save | `core:image` |
| `ui/` | Iske app + Clay layout + drawing through `platform` and `text`; input; data from the app | Iske, Clay |
| `app/` | The shell: editor (`editor*.odin`, `timeline*.odin`, `board.odin`, `touch.odin`, `custom.odin`) and player (`draw.odin`, `bar.odin`, `input.odin`, `subtitle.odin`) | none |
| `assets/ui/` | `editor.layout` (the editor in Iske), `reel.style` (copy of Iske `spec/default.style`) | |
| `assets/fonts/` | Noto Sans 400, 500, 600; Material Symbols subset (`icons.txt`, `icons.codepoints`) | |
| `android/` | Gradle project, `ReelActivity` (SDL's `SDLActivity`), `entry/` (Odin entry `reel_main`), `shim.c` | SDL's Java side |
| `tools/` | `android_build.sh`, `demo`, `shot`, `uishot`, `uicheck`, `bench`, `fnlen.py`, `fonts_build.py`, `iske_pull.sh` | |

Iske branch content: `impl/odin/` (about 4.4k lines, own ordered JSON value), `wrappers/odin/clay/` (Clay layout of the Iske view, input, typing), new icon symbols in both `impl/js` and `impl/odin` (listed in `spec/SPEC.md`, section "Eval and potential revision").

## Rules from Gtex

These rules are Gtex's own decisions. The newest decision wins over an older one. Only Gtex's words change a rule.

Code:

- At most 30 lines in each function, honest formatting (no packed lines). Check with `python3 tools/fnlen.py`.
- Data-oriented and functional: flat records, pure procs, side effects at the edges, no OOP.
- Every external library sits behind ONE thin wrapper, Odin `vendor` too. Library types never leave the wrapper. In Reel: SDL3 only in `platform/`, `text/` and `snd/`, `core:image` only in `img/`, Iske and Clay only in `ui/`.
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

# 1. Tests (core, store, text file, pack): 26 pass
odin test tests -vet -strict-style

# 2. 30-line limit
python3 tools/fnlen.py

# 3. Type check each package (odin check does not take linker flags)
for p in core store platform text img snd ui app android/entry; do odin check $p -vet -strict-style -no-entry-point; done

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

Android (cloud: NDK r28c, platform android-37.2, Gradle 9.8.1 downloaded to `/tmp/asdk`; phone: see `docs/android.md`):

```sh
ANDROID_HOME=<sdk> GRADLE=<gradle 9> sh tools/android_build.sh 0.1.0 1
```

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

| # | Task | State |
| --- | --- | --- |
| T1, T3 to T7 | Editor | Done; see the open items below |
| T2 | Android build | Done; Gtex checks it on the phone (`docs/android.md`, "Not tested yet") |
| T8 | Export | Pack done; video waits for Gtex's encoder choice (decision card in the thread) |
| T9 | Speed: index children by cut | Only when the Timeline or Board measures slow |
| T10 | Later | Not now |

Open items (left out or changed while building; ask Gtex where it says so):

- World view with frame handles (T3 step 5) is not built. The Place sheet (number fields for x, y, size, roll) is the single-pointer way for the camera and layers.
- Layer moves are not keyed (the model keys only opacity). Ask Gtex if they must be keyed: that is a model change.
- Lane name column (T5 step 3): not measured, not proposed.
- Ease options show names, no curves (T5 step 4).
- T5 "done when" not measured: shots for 200 cuts, 16.7 ms a frame on the phone. Stage and Timeline height split: check on the phone (T5 step 7).
- Remove unused: undo brings the records back, not the files. The files are in `.removed/` in the project folder.
- Sound decodes each file whole into memory (long music beds use memory). OGG on desktop needs Odin's stb libraries built once.
- Open the export folder uses `SDL_OpenURL`; Share on Android is not built.
- Android: target SDK 34 so Android 15 does not draw Reel under the system bars (Reel does not read `SDL_GetWindowSafeArea` yet); no gesture exclusion for the Timeline edges; there is no project list (Reel opens `/sdcard/Reel/Demo`).

### T8. Video export (remaining part)

Decided: video in any efficient format, click waits ignored. Done: Export sheet, `.reelpack`, player-only open.

1. Gtex picks the encoder (card posted 2026-12-18; recommended FFmpeg, MP4 H.264 + AAC).
2. A wrapper package for the encoder (only it imports the library): open with size, rate and sample rate; add a frame; add audio; close.
3. Export run: draw each frame offscreen at the export size, mix the sounds (`core.sound_spans_build`), feed the wrapper. Progress with time left and Cancel; it keeps running when the sheet closes.

Done when: the demo exports on PC and phone and plays in a stock video player.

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
| Android entry | Odin's SDL3 bindings declare `SDL_main`, so an Odin export with that name does not compile. | Reel's entry is `reel_main`; `ReelActivity.getMainFunction` names it. |
| Android object | Without `-o:speed`, `odin build -build-mode:object` writes one `.o` file per package. | `tools/android_build.sh` builds with `-o:speed` (one object). |
| Android link | `libmain.so` needs Clay's C code and stb_vorbis; `-shared` allows missing names by default. | The script links `clay/linux-arm64/clay.a` (freestanding, works on Android) and `stb_vorbis.c`, with `--no-undefined`. |
| Gradle | Maven Central can answer 429 (too many requests). | Run the build again after a minute. |
| Layout | Stage and Timeline split the free height equally on every window size. | See T5 step 7. The PC layout with side panels (UX plan 4c) is not built. |

Never run on a real screen: the editor, typing, the screen keyboard, the file paths on Android, the speed of the GPU renderer. Say so in every report until it is tested.
