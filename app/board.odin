package app

import "core:fmt"
import pf "../platform"
import tx "../text"
import ui "../ui"

// The Board (design/0-ux-plan.md section 7): the cuts as cards, as many
// columns as fit (at least 160 dp wide), the first frame of each cut, its
// length, and its number. A card that waits for a click has a dot.

CARD_MIN_DP :: 160
CARD_GAP_DP :: 8

board_draw :: proc(a: ^App, box: pf.Rect) {
	_, _, dp := pf.size_get(&a.plat)
	pf.rect_fill(&a.plat, box, ui.ui_colour_get(&a.ed.ui, "surface"))
	gap := CARD_GAP_DP * dp
	cols := max(int((box.w - gap) / (CARD_MIN_DP * dp + gap)), 1)
	w := (box.w - gap * f32(cols + 1)) / f32(cols)
	h := w * 9 / 16 + 24 * dp
	start := 0
	for c, i in a.project.cuts {
		x := box.x + gap + f32(i % cols) * (w + gap)
		y := box.y + gap + f32(i / cols) * (h + gap)
		if y < box.y + box.h {
			card_draw(a, {x, y, w, h}, ui.rect_cut(box, {x, y, w, h}), i, start, dp)
		}
		start += c.length
	}
}

card_draw :: proc(a: ^App, r, clip: pf.Rect, index, start: int, dp: f32) {
	u := &a.ed.ui
	c := a.project.cuts[index]
	lit := a.ed.sel == {.Cut, c.id}
	pf.clip_set(&a.plat, clip)
	pf.rect_fill(&a.plat, r, ui.ui_colour_get(u, "secondary-container" if lit else "surface-container-highest"))
	pic := pf.Rect{r.x, r.y, r.w, r.h - 24 * dp}
	pf.rect_fill(&a.plat, pic, BACK)
	frame_draw(a, pic, f64(start))
	pf.clip_set(&a.plat, clip)
	text := fmt.tprintf("%d  ·  %s", index + 1, time_format(c.length, a.project.fps))
	tx.text_draw(&a.text, .Medium, int(12 * dp), text, r.x + 8 * dp, pic.y + pic.h + 4 * dp, ui.ui_colour_get(u, "on-surface"))
	if c.wait {
		circle_fill(a, r.x + r.w - 12 * dp, pic.y + pic.h + 12 * dp, 4 * dp, ui.ui_colour_get(u, "primary"))
	}
}
