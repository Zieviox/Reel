# Reel UX plan (stage 0) - v1, 2026-12-14

Status: PLAN for approval. No wireframe, no layout, no code yet.
Tags: [S] = source read today (list at the end). [M] = from memory, not checked today. [P] = my proposal; you decide.
Rules this plan follows: your UX rule "Apple-like clarity with Neovim/Linux control: simplify by organizing, NEVER hide control" (2026-10-30); M3 numbers from the Compose token files, not memory; WCAG 2.2; ASD-STE100 text.

---

## 1. What Reel is for (one line)
Make a **playable animatic** fast: pictures, camera moves, swaps, words and sound, cut into clips that the viewer clicks through.

## 2. The five ideas that make it elegant
1. **One place to work.** The **Stage** (what the viewer sees) is on top. The **Timeline** (or the **Board**) is under it. A toolbar for the current selection sits at the bottom. There are no other editor screens; everything else is a sheet over this one.
2. **Edit what you see.** Any change on the Stage happens at the playhead and writes a key at once. A diamond appears in the timeline in the same frame, so you always see what you changed. Undo is one tap. [P, depends on question 5 of the proposal]
3. **Select, then act.** You tap a thing (a layer, the camera, a cut, a key, a subtitle, a sound). The bottom toolbar then shows ONLY the actions for that thing, always in the same order. Nothing moves until it is selected, so scrolling the timeline never moves an item by mistake.
4. **Two views of one story.** **Board** = the cuts as cards in a grid, grouped into clips (story view, like Storyboard Pro's Thumbnails view [S]). **Timeline** = exact time (like every editor [S]). One switch, same data, same selection.
5. **Swap is one tap.** Select a layer and its **image tray** opens: the images this layer already uses come first. Tap one = swap at the playhead. That is the most frequent job in a VN-style animatic (new face, new pose), so it gets the shortest path.

## 3. Words on screen (terms)
Stage, Board, Timeline, Playhead, Cut, Clip, Layer, Image, Swap, Key, Ease, Camera, Subtitle, Sound, Player, Pack.
- A **clip** ends where the viewer must click. On screen this is a **click point** (icon: a hand pointer). Internally: `Cut.wait`.
- Time is shown as `seconds:frames` (for example `12:05`), with a switch to frames only. Digits use tabular figures so the counter does not jump. [P]

## 4. Layouts by window size (M3 window size classes [S])
Width classes: compact < 600 dp, medium 600-839, expanded 840-1199, large 1200-1599, extra-large >= 1600. Height compact < 480 dp. [S: Android WindowSizeClass]

### 4a. Phone portrait (compact width)
```
+------------------------------+
| <  Title      undo redo  > ... |  top app bar
+------------------------------+
|                              |
|          STAGE 16:9          |
|                              |
+------------------------------+
| |<  <  12:05 / 48:00  >  >|  |  transport row
+------------------------------+
| ruler   :    |    :      :   |
| clips  [==clip 1===][=c2=]   |
| cam     <>       |<>         |
| face    [A]  [B] |  [C]      |  timeline lanes
| bg      [D]      |           |  (playhead fixed
| text    [Hello..]|           |   in the centre)
| sound   ~~~~~~~~~|~~~        |
+------------------------------+
| [selection toolbar, 64 dp]   |
+------------------------------+
```
- Sheets (layers list, inspector, image tray, ease picker, export) are **bottom sheets**: extra-large top corners, drag handle 32 x 4 dp [S: SheetBottomTokens]. Each sheet also has a close button (not drag-only).
- Selection toolbar = M3 **docked toolbar**: 64 dp high, 16 dp side space, 4-32 dp between items [S: DockedToolbarTokens].
- Icon buttons: 40 dp container, 24 dp icon, 48 dp touch area [S: IconButtonSmallTokens + Android 48 dp rule].

### 4b. Phone landscape (compact height)
- Stage takes the full height on the left. A vertical **floating toolbar** (64 dp wide, full round [S: FloatingToolbarTokens]) holds the selection actions on the right.
- The timeline is a bottom panel with 3 lanes visible; it slides up to full height with one tap on its header (button, not drag-only).
- This is the best mode for camera moves with two fingers.

### 4c. Tablet and PC (expanded and larger)
```
+------+-------------------------+----------+
|Layers|                         |Inspector |
|      |         STAGE           | x  y  zoom|
|Images|                         | rot depth|
|(tray)|                         | ease     |
+------+-------------------------+----------+
| transport                                  |
| TIMELINE (all lanes, full width)           |
+--------------------------------------------+
```
- Classic editor layout: library left, stage centre, inspector right, timeline bottom [M: FCP, Resolve, Storyboard Pro workspaces S].
- Side panels can collapse to a **rail** of icons (96 dp, narrow 80 dp [S: NavigationRailCollapsedTokens]). A collapsed panel is never gone: its icon stays (your "never hide control" rule).
- Panel sizes are saved per window class.

## 5. The Stage
- **Camera view** (default): shows exactly what the viewer sees.
- **World view** (one switch): zooms out to show all layers, with the camera frame drawn as a rectangle with handles (move, corner = zoom, top knob = rotate). This is the one-finger way to move the camera (WCAG 2.5.1 needs a single-pointer way for every pinch or twist [S]).
- **Target chip** (top left of the Stage): shows what your gestures move: `Camera` or the selected layer's name. With nothing selected, gestures do nothing but select. No hidden mode, and a stray touch never writes a key. [P]
- **Tap to select** a layer: the top-most layer with a visible pixel under the finger. Tap again on the same spot: the layer under it. [P]
- **Key state on every animatable value** (inspector and target chip): filled diamond = key at this frame; hollow = value comes from keys around it; none = not animated. [M: AE, Blender, Toon Boom convention; Toon Boom diamonds S]

## 6. The Timeline
- **Lanes (top to bottom):** ruler with cut lines; clip bar; camera; one lane per layer (image swaps as thumbnails, opacity keys under a fold); subtitles; sounds (waveform). Pictures stay inside their cut; a sound may run past a cut end (J-cut / L-cut [M]).
- **Playhead:** on phones the playhead is **fixed in the centre** and the timeline scrolls under it, so a one-finger drag anywhere = scrub, and you never need to hit a thin line. On PC the playhead moves and you click the ruler to jump (the common desktop way [S: Shotcut forum on centred vs page scroll; users are split, so it is a setting]). [P]
- **Zoom:** pinch, or ctrl + wheel, or `-` `+` `Fit` buttons (single-pointer way [S: WCAG 2.5.1]).
- **Move an item:** select it, then drag. Or use the **nudge** buttons in the toolbar: one frame per tap, hold to repeat (like the FCP for iPad jog wheel [S]). WCAG 2.5.7 needs this non-drag way [S].
- **Snapping** (on by default, switch in toolbar): to cut lines, the playhead, keys, subtitle edges.
- **Clip handle:** the end of each clip bar has a handle (drawn 4 dp, touch area 48 dp). Drag it to any other cut line to grow or shrink the clip. Non-drag way: the click point chip (section 7).
- **Ripple:** making a cut longer pushes later cuts right (Storyboard Pro does this by default [S]). Children move with their cut by design.
- **Android edges:** the system back gesture owns the screen edges; an app can take back at most 200 dp per edge [S]. So the timeline keeps a margin at the left and right edges, and only the clip handles near an edge ask for an exclusion.

## 7. The Board
- Cards in a grid: thumbnail of the first frame, duration, first subtitle line, layer count.
- Cards in the same clip sit on one shared bar. Between two cards: the **click point chip**. Tap it: on = new clip starts here; off = the two cuts join one clip. This is the clearest way to see and change the clicks. [P]
- Reorder: drag a card, or select it and use the move left / move right buttons [S: WCAG 2.5.7 example "move up/down buttons"].
- Phone portrait: 2 columns. PC: as many as fit (min card width 160 dp [P]).

## 8. Keys and ease
- Toolbar for a selected target has: **previous key / key on-off / next key** [M: AE, Blender, Toon Boom].
- Tap the bar between two keys: the **ease picker** sheet. Each option shows its curve as a small drawing.
- Presets [P, needs your OK because it adds numbers]: Hold, Linear, Ease in, Ease out, Ease in-out (W3C CSS easing values [M, check]), plus the M3 curves Iske has (Standard, Emphasized, and their accel/decel parts [S: Iske m3-numbers.md]). Reason: M3 has no symmetric in-out curve, and a camera move between two still shots needs one.
- Default ease for a new key: Ease in-out. [P]
- Custom curve with handles: later.

## 9. Swap (the main job)
- Select a layer: the **image tray** opens (bottom sheet on phone, left panel on PC). Order: images this layer uses (most recent first), then all project images, then `Add image`.
- Tap an image: swap at the playhead. If a swap already sits at that frame, it is replaced (no duplicates).
- On the timeline, tap a swap thumbnail: the tray opens for THAT swap; tap an image to change it.
- **Replace file everywhere:** in the Images list, `Replace file` changes the image in every swap that uses it. This is how a placeholder sketch becomes final art in one step. [P]
- PC extras: drag an image from the tray onto a layer on the Stage; keys 1-9 pick tray slots. [P]

## 10. Words and sound
- `Subtitle +` at the playhead: a sheet with a text field and a speaker field. The subtitle runs from the playhead to the end of the cut (so it is visible at the click). [P]
- Warnings, not blocks: more than 2 lines or more than 42 characters a line; shorter than 5/6 s or longer than 7 s (Netflix timed text rules [S]). Reading speed for import timing: a setting, default 17 characters per second [S, only partly confirmed].
- Subtitle look: one style per project; box behind text; contrast 4.5:1 checked [M: WCAG 1.4.3].
- `Sound +`: pick a file; it lands at the playhead in the current cut. Volume on the toolbar. Waveform in the lane.
- Later: record a scratch voice at the playhead (SDL3 can record audio [M]).

## 11. Player (the playable, and Preview)
- Full screen. **Tap or click anywhere = next clip** (your rule). At a click point, a small "continue" mark pulses at the bottom right, like a visual novel's click-to-continue mark [M: Ren'Py].
- **Back** = previous clip (VN "rollback" [S: Ren'Py quick menu has Back]).
- One menu button only (`...`), top right: Restart, Back, Quit. Visual novel players often have too many quick buttons; one menu button is a known cleaner choice [S: nomnomnami blog]. Room for later: History (log of subtitles, Ren'Py has one [S]), Auto (advance after N seconds), Options.
- Keys on PC: Space, Enter, Right = next; Left, Backspace = back; Esc = menu.
- Preview in the editor uses the same player full screen, with `x` to return to the same frame.

## 12. Projects, saving, export
- **Home**: project cards (first frame, name, length), `New`, `Open pack`, later `Import script`.
- **New project, first step**: `Add images`. If you pick more than one: "As cuts (one per image)" or "As layers (one cut)". "As cuts" gives a timed animatic at once (each cut 2 s [P]; Storyboard Pro times new panels at 1 s each [S]).
- **Autosave** after every edit, and the top bar shows `Saved`. A crash restores the last edit. No Save button to forget. `Save a copy` stays in the menu.
- **Export sheet**: Video or Playable; size and fps default to the project. Progress bar with time left and Cancel; it keeps running if you leave the sheet. When done: Share (Android) or Open folder (PC). Any job over 1 s shows progress; over 10 s shows time left [S: NN/g response time limits].

## 13. Gesture table (every action has a single-pointer, non-drag way)
| Action | Touch | Mouse | Keys (PC extra) | Non-drag way |
|---|---|---|---|---|
| Scrub | drag timeline | drag ruler | Left/Right = 1 frame, Shift = 1 s | step buttons, tap time to type |
| Zoom timeline | pinch | ctrl + wheel | `-` `=` | `-` `+` `Fit` buttons |
| Select | tap | click | Tab cycles | - |
| Move item | select, drag | drag | Alt + Left/Right | nudge buttons |
| Camera | 2-finger drag, pinch, twist | drag, wheel, shift + drag = rotate | - | world view handles, number fields |
| Undo / redo | 2-finger tap / 3-finger tap [S: Procreate Dreams uses 2-finger tap undo] | buttons | ctrl+Z / ctrl+shift+Z | buttons, always visible |
| Play | play button | play button | Space | - |
| Swap | tap tray image | click / drag to stage | 1-9 | tray tap |
| Menu for item | long-press | right-click | Menu key | `...` on toolbar |

## 14. States every screen must show (checked in the wireframe)
Empty project; loading thumbnails; missing image file (checker pattern, file name, `Find` / `Replace` / `Remove`); 100+ cuts (Board and Timeline stay smooth); 30 layers; long subtitle (warning chip); playing; export running; export failed (reason + what to do); low storage.

## 15. Look
- Dark by default, neutral grey surfaces so picture colours read true; accent only for playhead, selection and keys [M: most editors use a dark neutral UI]. Light theme too.
- Iske defaults (M3) for every control. Contrast: text 4.5:1, controls and key diamonds 3:1 [M: WCAG 1.4.3, 1.4.11].
- Motion: M3 durations and curves from Iske [S]. A "reduce motion" setting.
- Text size follows the system setting.

## 16. Speed targets (measured, your rule)
- Touch feedback under 100 ms [S: NN/g 0.1 s].
- Scrub and playback: no dropped frame at the display rate (16.7 ms at 60 Hz, 8.3 ms at 120 Hz).
- Measured on your phone and on a PC before each UI step closes.

## 17. Journeys (tap counts are targets for the wireframe test)
| # | Journey | Path | Taps |
|---|---|---|---|
| J1 | First animatic | New, Add images (pick 8), As cuts, Play | 4 + picker |
| J2 | Swap a face mid-cut | scrub, tap face on Stage, tap new image | 2 |
| J3 | Camera push-in | tap Camera chip, pinch at start, scrub, pinch at end, tap segment, Ease in-out | 4 + 2 gestures |
| J4 | Join two clips | Board, tap click point chip | 1 |
| J5 | Add a line | Subtitle +, type, Done | 2 + typing |
| J6 | Add voice | Sound +, pick file | 1 + picker |
| J7 | Review | Play preview, tap through | 1 |
| J8 | Export | ..., Export, Video or Playable, Start | 4 |
| J9 | Final art everywhere | Images, long-press, Replace file, pick | 3 + picker |

## 18. Later (room left, not now)
Perform mode (move the camera live while it plays and record keys, like Procreate Dreams "performing" [S]; needs key reduction); scratch voice record; custom ease curves; player History, Auto, Options; branching; screenplay import screen (re-import must MERGE, never wipe: Storyboarder users lost shots on re-import [S]); haptic tick on snap.

## 19. Questions (my recommendation first)
U1. Playhead: fixed centre on phones, moving on PC, a setting for both. Yes?
U2. Board view and Timeline view, both in v1. Yes?
U3. Ease presets: the W3C CSS set plus the M3 curves (adds 3-4 numbers to Iske motion). Yes?
U4. New cut length 2 s (a setting). Yes?
U5. Touch: select first, then drag (no drag on unselected items). Yes?
U6. Target chip: gestures move only the selected target; nothing selected = only select. Yes?
U7. Dark neutral look by default. Yes?
U8. Next step: an interactive wireframe (phone portrait, phone landscape, PC; Board, Timeline, tray, ease picker, Player) that you tap through on your phone. Yes?

## Sources (read 2026-12-14)
- Toon Boom Storyboard Pro: animatic, timeline view, camera keys, thumbnails view, workspaces - https://docs.toonboom.com/help/storyboard-pro/Content/SBP/Getting_Started/008_CT_Animatic.html , https://docs.toonboom.com/help/storyboard-pro-7/storyboard/reference/views/thumbnails-view.html , https://docs.toonboom.com/help/storyboard-pro/Content/SBP/User_Guide/010_Animatic/004_H1_Animating_the_Camera_SBP.html
- Procreate Dreams review (tracks, performing, gestures) - https://www.provideocoalition.com/review-procreate-dreams/
- Final Cut Pro for iPad jog wheel - https://support.apple.com/guide/final-cut-pro-ipad/dev06c7d60ae/ipados
- LumaFusion magnetic + track timeline, pinch zoom - https://eshop.macsales.com/blog/82646-how-to-use-lumafusion-mobile-nle/
- Centred vs page playhead scroll (Shotcut) - https://forum.shotcut.org/t/what-is-center-the-playhead/9379 ; CapCut auto-follow (community) - https://www.capeditcut.com/community/capcut-pro/new-timeline-automatic-scrolling-feature/
- Storyboarder Fountain import, re-import problem - https://www.github.com/wonderunit/storyboarder/discussions/2228 , https://www.wonderunit.com/storyboarder
- Ren'Py quick menu and history - https://sources.debian.org/src/renpy/8.3.4%2Bdfsg-6/tutorial/game/tutorial_playing.rpy ; quick menu advice - https://nomnomnami.com/blog/posts/2024-03-02-pare-down-that-quick-menu
- WCAG 2.2 Dragging Movements - https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements ; Pointer Gestures - https://www.w3.org/WAI/WCAG22/Understanding/pointer-gestures ; Target Size - https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html
- Android window size classes - https://developer.android.com/develop/ui/compose/layouts/adaptive/window-size-classes
- Android gesture exclusion 200 dp - https://learn.microsoft.com/dotnet/api/android.views.view.systemgestureexclusionrects (mirrors the Android API)
- M3 Compose tokens (DockedToolbar, FloatingToolbar, SheetBottom, NavigationRailCollapsed, IconButtonSmall, FabBaseline, Slider, Measurement) - https://raw.githubusercontent.com/androidx/androidx/androidx-main/compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/
- Netflix timed text general requirements - https://backlothelp.netflix.com/hc/en-us/articles/215758617
- NN/g response time limits - https://www.nngroup.com/videos/3-response-time-limits-interaction-design/ , https://www.nngroup.com/alertbox/timeframes.html
- Fountain syntax - https://fountain.io/

## 20. Decided (2026-12-14, Gtex)
- Decided: "Live folder with auto add". A project can link a folder; new image and sound files there are added to the library at once; a changed file updates every use.
- Decided: "don't limit the layer count for anything". No fixed limit on layers, cuts, keys, swaps, subtitles or sounds anywhere (data, UI, export). Lists draw only what is on screen.
- Decided: "tuck the UI away at any time while leaving the bar with small keyframes on to play and seek (with a quick auto mode toggle)". One button (and a key on PC) tucks all UI. Left: the Stage, full size, plus one thin bar: play/pause, a seek bar with small key marks and clip marks, and an Auto toggle. Tap the bar's button to bring the UI back. Reading taken for "auto mode": Auto = play straight through click points (visual novel Auto). Other reading (auto-key switch) noted; ask if wrong.
- Accepted with "The rest seem good": overview strip always visible; new cut in one tap keeps all state; music beds belong to the whole animatic; paste image; "Empty" tray item; multi-select remove and "Remove unused".
- Go to build: "You can go ahead and build it". Open questions without an answer use my recommended pick.
