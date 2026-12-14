# Reel: design proposal (stage 0 to 4, short) - v3.1, 2026-12-14

Status: PROPOSAL. No code written. Nothing built or run.
Standard: ASD-STE100 text, max 30 lines per function, flat data, pure core.
Changes in v2: true cross-platform, video AND playable export, subtitles, wrappers for every library, only the Iske subset Reel needs.
Changes in v3.1: UX is a first-class stage (section 9a); screenplay import later (section 12).
Changes in v3: audio in v1; Cut and Clip model (children move with their cut); a click goes to the next clip; branching and options only held open; video export = any efficient format.

## 1. Intent
Reel = a tool to make **playable animatics**.
You stack image layers. You move one camera (pan, zoom, rotate) over time with keys and easing. You swap the image of any layer at any time. You add subtitles and audio. You split the animatic into **cuts** and group cuts into **clips**. In the playable, **a click goes to the next clip**, like a visual novel.
You export a **video**, and a **playable** version that runs with clicks.
Targets, equal from day one: **Windows, Linux, Android**. (macOS: question D.) One core, one codebase. Touch and mouse are both first-class. Every action works with touch, and with mouse; keyboard shortcuts are extras on PC and never the only way.

## 2. Use cases
- U1 Add, remove, reorder, hide a layer (image from file).
- U2 Move, scale, rotate one layer (static placement).
- U3 Move the camera at the playhead (touch: pinch, drag, twist. Mouse: drag, wheel, handles. Or numbers). Each edit writes a key in the current cut.
- U4 Set the easing of a key segment (M3 presets; custom curve later).
- U5 Swap a layer's image at the playhead (a swap is a key on that layer's image lane).
- U6 Add a cut at the playhead (split), delete a cut, change its length.
- U7 Move a cut, or a clip. All its pictures, subtitles and sounds move with it.
- U8 Make a clip longer or shorter with the end handle: drag it to any other cut. (Section 3.)
- U9 Add, edit, move, resize, delete a subtitle.
- U10 Add a sound (voice, music, effect) to a cut; move, trim, set volume.
- U11 Play, pause, scrub, loop.
- U12 Preview in **click mode**: plays like the final playable.
- U13 Save and load a project (one folder: project file + images + sounds).
- U14 Export video. U15 Export playable (section 6).
- U16 (later) Import a screenplay: Reel finds the dialogue and makes subtitles and cuts from it (section 12).

## 3. Model (flat records, refer by id, one owner each)
Time is integer frames at the project fps. A child's time is **relative to its cut** (`rel`). So a moved cut needs no edit of its children.

| Record | Fields |
|---|---|
| Project | format, fps, width, height, sub_style |
| Image | id, path, w, h |
| Layer | id, name, z, x, y, scale, rot, depth, opacity, visible (the stack; placement is the same in all cuts) |
| **Cut** | id, length, wait (true = playback stops after this cut until a click). The cuts are an ordered list. |
| Key (child) | id, cut, target (camera or layer id), prop, rel, value, ease |
| Swap (child) | id, cut, layer, rel, image |
| Subtitle (child) | id, cut, rel_in, rel_out, text |
| Sound (child) | id, cut (none = a music bed of the whole animatic, then `rel` is from frame 0), file, rel, length, gain |

**Clip is not stored.** A clip = a run of cuts that ends at the first cut with `wait = true`. (One source of truth. A stored clip list could disagree with the cuts.)
- Default: every cut has `wait = true`. So by default one clip = one cut.
- The clip's **end handle** (drag on the timeline) snaps to cut boundaries. Dragging it right to cut N sets `wait = false` on the cuts in between and `wait = true` on cut N. Dragging it left does the reverse. So a clip can grow to any other cut, and shrink back.
- Move a clip = move its cuts as one block. Move a cut = its children follow, by design.

Rules:
- **Self-contained cuts.** Every cut has its own start state: a Swap at `rel 0` for each layer and camera keys at `rel 0`. When you add a cut, it copies the end state of the previous cut. So moving a cut never changes how it looks (question G).
- A cut is a hard cut. No key interpolates across a cut boundary. Pictures and subtitles end at the cut end. A Sound may run past the cut end (a "J-cut" or "L-cut"); the cut still owns it.
- `depth` = parallax factor (1.0 fixed in world, 0.0 glued to screen). Question 2.
- `ease` shapes the segment from a Key to the next Key of the same target and prop: hold, linear, or an M3 curve from Iske `spec/m3-numbers.md` (reuse, no new numbers).
- Image at (cut, rel) = the last Swap of that layer with `rel` <= the position. Cut only in v1.
- **Room for later (no work now):** the file has a `format` number and keeps unknown fields. **Branching:** a Cut may get a `next` field (default: the next cut in the list) and a Choice record. **Options** (player menu: volume, text size, ...; or choice options in a branch) can get a record in Project. Both are additions; no v3 record changes. **Speaker:** Subtitle gets an optional `speaker` field with screenplay import (section 12).

## 4. Pure core (Odin, no SDL, no Iske)
Names in the code follow the naming rule (verbs from the closed list): `frame_build` (was scene_eval), `sounds_find` (was sound_eval), `play_apply` (was play_step), `undo_apply` / `redo_apply`.
- `clips_get(project) -> []Clip`: derives clips from the cuts (start frame, end frame, cut ids).
- `scene_eval(project, frame) -> Frame`: per layer: image, 2D matrix (layer transform, inverse camera with depth), opacity; plus the subtitle visible at that frame.
- `sound_eval(project, frame) -> []Active_Sound`: each sound active at that frame, with its offset in the file.
- `play_step(project, play_state, dt, click) -> play_state`: state = frame, waiting. It stops at the end of a clip. A click goes to the **start of the next clip**, while playing or waiting. After the last clip: finished. The editor preview and the playable use the SAME proc. Edit mode ignores clips.
- `edit_apply(project, op) -> project`: pure edit ops (add key, move cut, set clip end, add sound, ...). Undo/redo = a stack of ops.
- All pure: headless golden tests, no device.

## 5. Edges: every outside library sits behind a wrapper (Gtex 2026-12-14)
The core and the app never import a library. Each library has ONE wrapper package. It offers only the calls Reel needs, in Reel's own types. Library types never leave the wrapper.

| Wrapper (port) | Library | Calls (first list) |
|---|---|---|
| `win` | SDL3 | open window, poll events as Reel events (touch and mouse = one type), file picker, clipboard |
| `gfx` | SDL3 SDL_Renderer | texture from pixels, draw textured quad with matrix and opacity, clip, fill rect, read pixels |
| `text` | SDL3_ttf | measure text, draw text (subtitles and UI) |
| `img` | stb_image (or `core:image`) | decode file to pixels, encode PNG |
| `aud` | SDL3 audio | open a mixer; play a sound at an offset; stop; set gain |
| `snd` | decoder (open point: wav, ogg, mp3) | decode a file to samples |
| `ui` | Clay | begin layout, open/close element, get render commands |
| `vid` | per platform encoder (open point, see 7) | encode frames to mp4 |
| `pack` | zip (open point) | write and read the playable pack |

Wrappers are Odin packages with one API. The platform part sits inside a wrapper (`when ODIN_OS`). Nothing above a wrapper knows the platform.

## 6. Playable export
Recommended: **one player, one pack file.**
- The player = the same Reel binary started in player mode (no editor UI): window, `gfx`, `text`, `play_step`, click or tap = next clip. Same code as the preview, so what you preview is what you ship.
- The pack = one `.reelpack` file (zip): project data + images (downscaled to the project size) + font. No code inside. The player opens any pack on any platform, so you build ONE Android player APK and ONE desktop player, not one APK per animatic.
- Share: send the pack + player. Later options (not v1): single-file executable with the pack appended; web build (Odin can target wasm; not checked for SDL3 here).
- Player UI is minimal: click or tap = next clip, back = previous clip, menu (restart, quit). Subtitle box at the bottom (see UX reference).

## 7. Video export (Gtex 2026-12-14: "anything optimized for now")
v1 picks one efficient format per platform behind the `vid` wrapper. I choose at that step and tell you what and why. Waits are ignored in a video: it plays straight through. Not checked yet: encoder availability per platform and licence terms (so I will not promise a format today).
Render path: `scene_eval` -> `gfx` draws to an offscreen texture -> read pixels -> `vid`. Subtitles burn in with `text`. Audio: the `sound_eval` mix goes to `vid`.

## 8. Iske: only what Reel needs (Gtex 2026-12-14)
Iske today has only `impl/js` and `wrappers/js/{dom,preact}`. Rules stay: behaviour in the agnostic impl, wrappers only draw.
- NOT a full port. I write Reel's screens in Iske first, list every element, modifier and action they use, and port only that subset from `impl/js` into `impl/odin`.
- Proof: the shared `test/cases/*.tree.json` cases that cover the subset must give the same view tree as JS. Other cases stay "not ported" (reported, never hidden).
- `wrappers/odin/clay` draws only that subset, through the `ui`, `gfx` and `text` wrappers.
- Viewport and timeline are custom elements (Iske SPEC section 11). Reel draws them. The player has no Iske screens except its small menu.
- Anti-CMake rule: no new Iske feature in v1 unless it generalizes an existing one, or has a written reason in the SPEC.
- I give a line count after the layouts are written, before any port code.

## 9a. UX first (Gtex 2026-12-14: "UX should be first class")
UX is designed before any UI layout and before any code that draws. It is stage 0 of the design process, and it needs your approval.
What the UX stage produces (in `ux/`):
1. **Journeys** for the first run and for a daily session: "first animatic in 10 minutes", "swap one image in a finished animatic", "fix one subtitle", "export".
2. **Every screen and every state** (empty, loading, error, long text, many layers) on phone portrait, phone landscape, PC window.
3. **An interactive wireframe** (a page you open on your phone), like the one made for PromptPipe. You tap through it before I write layouts.
4. **Numbers, each with a source:** target sizes (48 dp), contrast, text sizes, motion times (Iske has M3 values).
Working rules for the UX (proposal; you can change them):
- **Direct manipulation:** you drag the thing you see. No hidden modes. The current tool and the current cut are always visible.
- **Every edit is undoable.** Undo and redo are always one tap.
- **Fast feedback:** scrubbing shows the frame while the finger moves. Target: no dropped frame at the display rate. I measure it (your rule) on the phone and on a PC.
- **Errors are data with a fix action** ("Image missing. Find it / Remove it"), never only a message.
- **Discoverable:** every gesture has a visible button with the same result. Long-press and right-click show the same menu.
- **Nothing is lost:** autosave after every edit; a crash restores the last edit.
- Text follows ASD-STE100, and labels use the terms in the design's terms file.

## 9. Build order (inside-out; each step ends for your approval)
0. **UX stage** (section 9a; plan: `ux/ux-plan.md`): journeys, screens and states, interactive wireframe. You approve before step 1 draws anything. Core work (step 1) has no UI, so it can start at the same time if you say so.
1. Core: records, `clips_get`, `scene_eval`, `sound_eval`, `play_step`, easing, edit ops, undo. Headless tests.
2. Save/load + `.reelpack` write/read. Test.
3. `win` + `gfx` + `text` + `aud`: window, layers, subtitles, sound, playback, click mode. First look on PC. Measure frame time here AND at the phone's real size before closing.
4. Reel screens in Iske -> subset list -> `impl/odin` for that subset.
5. `wrappers/odin/clay`.
6. Timeline and viewport (touch and mouse).
7. Android: build SDL3, SDL3_ttf, Clay for arm64, bundle, first run on your phone. Player mode on Android.
8. Video export (after the research step in 7).
9. Parity pass: every use case on PC and on Android.
Android is not a late step in risk terms: I do a bare "SDL3 window + one textured quad" check on your phone right after step 3 starts, to find build trouble early.

## 10. Risks (not checked)
- SDL3 + SDL3_ttf for Android arm64 must build inside your proot Arch (NDK clang is x86-only there; reuse the Arch clang shim from the car demo). Not tried for SDL3.
- Odin `vendor:sdl3` links `system:SDL3`; no Android or per-platform lib is bundled. We ship our own libs per platform.
- Clay has Odin bindings, but no Android lib. It is one header, so we compile it.
- PC builds: Odin cross-compiling to Windows from Linux is not simple. Proposal: GitHub Actions builds Windows and Linux (question E). Not set up.
- SDL_Renderer has no mipmaps: big images drawn small can look rough. Fix if seen.
- Video encoder choice and licences (section 7).

## 11. Not built in v1 (deliberate)
Branching and options (room left, section 3), screenplay import (section 12), save slots in the player, layer groups, masks, effects, text layers, video layers, 3D camera, motion paths with handles, cross-fade swap, web build, per-cut layer placement.

## 12. Screenplay import (LATER; design room only now)
Goal (Gtex): detect dialogue automatically from a screenplay and use it.
Method: **rules, no neural nets** (project rule). Pure proc `script_parse(text) -> []Script_Line`, each line = kind (scene heading, action, character, parenthetical, dialogue, transition), text, and a `sure` flag.
Formats, in this order (proposal, question H):
1. **Fountain** (plain-text screenplay format; open). Its rules are simple: a scene heading starts with INT. or EXT.; a character cue is an all-caps line followed by dialogue; a parenthetical sits in (). [MEMORY: I check the Fountain spec before building.]
2. **Final Draft .fdx** (XML). Paragraphs already carry a type such as Character and Dialogue, so detection is a read. [MEMORY, check]
3. **Plain or pasted text** with the classic layout: all-caps cue (also `(V.O.)`, `(O.S.)`, `(CONT'D)`), dialogue under it. Rule-based. Lines the rules are not sure about get `sure = false` and show for you to confirm. Nothing is guessed silently.
4. PDF: not planned.
Use of the result (one screen, "Import script"): a list of the detected lines with their kind. You tap a line to change its kind. Then: each dialogue line becomes a Subtitle with its speaker. Default: one cut per dialogue line, `wait = true` (one click per line). Cut length = a reading-speed rule (characters per second, a number you can change). Scene headings become named markers. You then dress the cuts with pictures and camera. Later: speaker -> voice sound assignment.
Core stays the same: the import only creates `edit_apply` ops, so it is undoable in one step. No new record except `Subtitle.speaker` and a marker name on Cut.

## 13. Decided (2026-12-14, Gtex)
- Build go: "You can go ahead and build it". Unanswered questions take my recommended pick.
- No limit on layer count, or on any other count.
- Live folder with auto add. Music beds belong to the whole animatic.
- Tuck the UI: Stage + thin play/seek bar with small key marks + Auto toggle (Auto = play through click points).

## 14. Performance notes
- 2026-12-14, measured on Gtex's phone (tools/bench, 1,000 layers, 300 cuts, 300,000 swaps): `frame_build` 3.7 ms per frame (cloud PC 0.9 ms). Fits 60 Hz (16.7 ms); tight at 120 Hz (8.3 ms) once drawing is added.
- TODO (Gtex: "Add a note for it"): index children by cut (keys, swaps, subtitles, sounds), rebuilt after each edit, so a frame reads only its own cut instead of one pass over every swap. Do it when the full app measures over budget, or before 120 Hz.
