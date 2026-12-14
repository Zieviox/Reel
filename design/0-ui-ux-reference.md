# Reel: UI and UX reference (video editing + keyframes)

Status: research notes, 2026-12-14. Written for Gtex to approve. Not yet a design.
Honest limit: no ISO or W3C standard exists for a video editor layout. The industry standard is the shared convention of the big editors. Below, each rule has a source tag.
Tags: [FETCHED] = I read it in a search result today. [MEMORY] = from my training, NOT checked today. [BLOCKED] = the source host is not allowed in this session, so I could not read it.

## A. Formal standards (chrome: buttons, menus, panels)
| Rule | Value | Source |
|---|---|---|
| Touch target, Android | min 48 x 48 dp | Android accessibility / Material 3 [FETCHED via summary] |
| Pointer target, WCAG 2.2 AA (SC 2.5.8) | min 24 x 24 CSS px, or spacing so a 24 px circle does not touch another target | https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html [FETCHED] |
| Pointer target, WCAG AAA (SC 2.5.5) | 44 x 44 CSS px | same family [FETCHED] |
| Window size classes, adaptive layout | Material 3 / Android large-screen guidance | https://developer.android.com/design/ui/large-screens [page read, but it gave only an index; breakpoint numbers NOT confirmed] |

Reel rule (proposal): every tap target 48 dp. Small keys on the timeline may draw smaller than 48 but their hit area is 48 (hit area is separate from the drawn size).

## B. De-facto editor conventions (timeline, playhead, keys)
Sources: Apple Final Cut Pro, Final Cut Pro for iPad, Motion user guides (support.apple.com) and Adobe After Effects guides.
| Convention | Detail | Source |
|---|---|---|
| Playhead | One vertical line across all lanes. It marks the current frame. You drag it in the ruler, or tap the ruler to jump. | Apple FCP + FCP iPad guides [FETCHED] |
| Ruler | Top strip. Position the playhead, set in/out points, select frame ranges. | Apple Motion guide [FETCHED] |
| Keyframe look | Small diamond in the lane under the animated item. Selected = different colour (Motion: red, white when selected). | Apple Motion guide [FETCHED] |
| Align keys | You can move keys to line up with other keys, markers, edit points. So: snap. | Apple Motion guide [FETCHED] |
| Easing | Start with "Easy Ease" on selected linear keys, then refine in a graph editor (value curve, speed curve, handles). | Adobe tutorial [FETCHED]; the Adobe user guide itself [BLOCKED] |
| Interpolation types: linear, bezier, hold | Hold = step. This matches Reel's swap lane (image changes are hold keys). | [MEMORY] |
| Lanes | One horizontal lane per layer; property lanes open under it. | [MEMORY] |
| Zoom the timeline | Pinch (touch) or modifier+wheel (desktop). | [MEMORY] |
| Play/pause = Space; step one frame = left/right arrow | Desktop shortcuts. Each needs an on-screen button too (touch-first rule). | [MEMORY] |
| Layout of an editor | Preview (viewport) top, timeline bottom, panels (layers/inspector) on the side. | [MEMORY] |

## C. What I could not read (needs your decision)
Hosts `support.apple.com` and `helpx.adobe.com` fail in this session (network allow-list). Not read: iMovie, DaVinci Resolve, Premiere, CapCut, and the Apple Human Interface Guidelines pages. Choose:
1. Allow those two hosts in the environment network settings, and I read the primary pages and cite them.
2. Keep to the tagged list above and mark every [MEMORY] row as unverified until checked.

## C2. Subtitles and click-to-continue (added 2026-12-14)
| Rule | Detail | Source |
|---|---|---|
| Subtitle file format | SubRip (.srt): index, `hh:mm:ss,mmm --> hh:mm:ss,mmm`, text. WebVTT is the web equivalent. | [MEMORY] |
| Text contrast | At least 4.5:1 against its background (WCAG 1.4.3, AA). Use a solid or semi-opaque box behind text, never text on a bare image. | [MEMORY], check before use |
| Line length | Common broadcast guides: max about 42 characters per line, 2 lines. | [MEMORY] |
| VN text box | Box at the bottom; click or tap anywhere continues; some players add a back button and a menu. | [MEMORY] |
| Safe area | Keep text away from the screen edge and notches (Android insets, TV-style safe area). | [MEMORY] |
Reel proposal: one subtitle style per project in v1; box colour and text colour are checked for 4.5:1 and the editor warns when they fail (Iske already warns on failing contrast).

## D. Proposed Reel mapping (to approve, not final)
- Viewport (top) shows the camera frame. Pinch, drag and twist change the camera. Every edit writes a key.
- Timeline (bottom): ruler, playhead, one lane per layer with a swap lane (thumbnails) and an opacity lane; one camera lane with diamonds for x, y, zoom, rotation.
- Key easing: tap a diamond -> sheet with presets (hold, linear, M3 curves). Graph editor with handles = later.
- Snap to playhead and to other keys on by default. Toggle in toolbar.
- Panels: layers list and inspector. On phone they are bottom sheets. On wide windows they are side panes.
- Equal platforms: the same layout adapts by window width (phone portrait, phone landscape, PC window). Mouse gets hover, right-click menus and wheel zoom; touch gets long-press and pinch. Both reach every action.
- Lanes: cuts on the ruler (cut line = vertical tick). Above them the clip bar: one bar per clip with an end handle (48 dp hit area) that snaps to cut lines. Under it: camera lane, one lane per layer (image swaps, opacity), subtitles, audio lanes. Children sit inside their cut and move with it.
- Audio that runs past a cut end is the J-cut / L-cut of film editing [MEMORY].

## E. UX principles for Reel (added 2026-12-14, UX first)
| Principle | Source |
|---|---|
| Response time: under about 0.1 s feels instant; about 1 s keeps the flow; about 10 s loses attention. Show progress for long jobs (export). | Nielsen response-time limits [MEMORY] |
| Frame budget: 16.7 ms at 60 Hz, 8.3 ms at 120 Hz. Scrub must keep to it. | arithmetic; measure on device |
| Undo for every edit, visible state, error prevention and recovery, recognition over recall | Nielsen's 10 usability heuristics [MEMORY] |
| Targets 48 dp, contrast 4.5:1, text scale | Section A and C2 |
| Motion times and curves | Iske `spec/m3-numbers.md` (M3 values) |
| Screenplay formats: Fountain, Final Draft FDX | fountain.io, Final Draft [MEMORY, check] |
