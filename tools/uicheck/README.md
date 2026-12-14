# uicheck

Compares two drawings of the same Iske case:

- Iske's DOM wrapper in a browser (the reference look), and
- Reel's `ui` package (Iske drawn with Clay, SDL software renderer).

Both use the same fonts (`assets/fonts`), 412 x 915 dp, 2 px per dp.
For each text, it lists a difference of more than 1 dp in place or width, or any difference in size, weight or colour.
It also makes a side-by-side picture (DOM left, Clay right).

## Use (development machine only)

Needs: an Iske checkout (with `impl/js`, `wrappers/js/dom`, `test/cases`), node with Playwright, python3 with PIL, SDL3 in `/opt/sdl3`,
and the full Material Symbols Outlined font (the file `tools/fonts_build.py` reads): the DOM wrapper writes icons as names, and only the full font has the ligatures for them.

```sh
export ICONS_FONT=/path/to/MaterialSymbolsOutlined.ttf
sh tools/uicheck/check.sh ../iske controls        # light
sh tools/uicheck/check.sh ../iske controls dark   # dark
```

Output: `/tmp/uicheck/<case>-side.png`, `<case>-dom.jsonl`, `<case>-clay.jsonl`.
Delete `/tmp/uicheck/uishot` after a change to `ui/` or `iske/` (the script builds it again).

`cases/` adds cases that Iske's `test/cases` does not have: `page0` (a page with the busy bar and list styles), `popsheet`, `popdrawer`, `popdialog` (pop-ups open).

## Known differences (2026-12-14)

| What | DOM | Clay | Why |
|---|---|---|---|
| Word widths | up to 6 dp wider | | The DOM adds M3 letter spacing (0.1 to 0.5); SDL_ttf has no letter spacing. |
| ⤢ in a field, tab ✕ and add, fold header tools | 16 dp to the left | M3 place | The DOM's segmented-list side margin (`.seg>.screen`) also hits these icon buttons. |
| Tab ✕ | 48 dp wide | 24 dp icon | Same DOM rule. |
| Chip check | a text glyph (about 13 dp) | 18 dp M3 check icon | M3 FilterChip. |
| Slider | the browser's own range input | M3 slider (track 16, handle 4) | |
| ⤢ in a dialog | 0 wide (collapsed) | 48 dp icon button | DOM padding rule. |
| Focused field | no text caret in the text | `|` caret after the text | Drawing method only. |
