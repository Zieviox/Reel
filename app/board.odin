package app

import "core:fmt"
import "../core"
import pf "../platform"
import tx "../text"
import "../ui"

// The Board (design/0-ux-plan.md section 7): the cuts as cards, as many
// columns as fit (at least 160 dp wide): the first frame of each cut, its
// first subtitle line, number and length. The cards of one clip share a
// bar colour; the dot at a card's end is its click point (tap: on/off).

CARD_MIN_DP :: 160
CARD_GAP_DP :: 8
CARD_FOOT_DP :: 28 // the line under the picture (24 + the clip bar)
CLICK_DP :: 48 // the click point's target (Android 48 dp)

Grid :: struct {
	cols:    int,
	w, h:    f32, // a card
	gap:     f32,
	content: f32, // height of all rows
}

grid_get :: proc(a: ^App, width, dp: f32) -> Grid {
	g := Grid{gap = CARD_GAP_DP * dp}
	g.cols = max(int((width - g.gap) / (CARD_MIN_DP * dp + g.gap)), 1)
	g.w = (width - g.gap * f32(g.cols + 1)) / f32(g.cols)
	g.h = g.w * 9 / 16 + CARD_FOOT_DP * dp
	rows := (len(a.project.cuts) + g.cols - 1) / g.cols
	g.content = g.gap + f32(rows) * (g.h + g.gap)
	return g
}

card_rect_get :: proc(g: Grid, box: pf.Rect, i: int, top: f32) -> pf.Rect {
	x := box.x + g.gap + f32(i % g.cols) * (g.w + g.gap)
	y := box.y + g.gap + f32(i / g.cols) * (g.h + g.gap) - top
	return {x, y, g.w, g.h}
}

board_draw :: proc(a: ^App, box: pf.Rect) {
	_, _, dp := pf.size_get(&a.plat)
	pf.rect_fill(&a.plat, box, ui.ui_colour_get(&a.ed.ui, "surface"))
	g := grid_get(a, box.w, dp)
	a.ed.board_top = clamp(a.ed.board_top, 0, max(g.content - box.h, 0))
	clips := core.clips_get(&a.project, context.temp_allocator)
	start, clip := 0, 0
	for c, i in a.project.cuts {
		for clip + 1 < len(clips) && clips[clip + 1].first <= i {
			clip += 1
		}
		r := card_rect_get(g, box, i, a.ed.board_top)
		if r.y + r.h > box.y && r.y < box.y + box.h {
			card_draw(a, r, ui.rect_cut(box, r), {i, start, clip}, dp)
		}
		start += c.length
	}
}

Card :: struct {
	index, start, clip: int,
}

card_draw :: proc(a: ^App, r, clip: pf.Rect, c: Card, dp: f32) {
	u := &a.ed.ui
	cut := a.project.cuts[c.index]
	pf.clip_set(&a.plat, clip)
	pf.rect_fill(&a.plat, r, ui.ui_colour_get(u, "surface-container-highest"))
	pic := pf.Rect{r.x, r.y, r.w, r.h - CARD_FOOT_DP * dp}
	pf.rect_fill(&a.plat, pic, BACK)
	frame_draw(a, pic, f64(c.start))
	pf.clip_set(&a.plat, clip)
	card_words_draw(a, cut.id, pic, dp)
	bar := "primary" if c.clip % 2 == 0 else "inverse-primary"
	pf.rect_fill(&a.plat, {r.x, pic.y + pic.h, r.w, 4 * dp}, ui.ui_colour_get(u, bar))
	text := fmt.tprintf("%d  ·  %s", c.index + 1, time_format(cut.length, a.project.fps))
	tx.text_draw(&a.text, .Medium, int(12 * dp), text, r.x + 8 * dp, pic.y + pic.h + 8 * dp, ui.ui_colour_get(u, "on-surface"))
	click_draw(a, r, cut.wait, dp)
	if a.ed.sel == {.Cut, cut.id} {
		outline_draw(a, r, 2 * dp, ui.ui_colour_get(u, "primary"))
	}
}

// card_words_draw: the cut's first subtitle line over the picture's foot.
card_words_draw :: proc(a: ^App, cut: core.Id, pic: pf.Rect, dp: f32) {
	for s in a.project.subtitles {
		if s.cut != cut {
			continue
		}
		px := int(11 * dp)
		_, h := tx.text_measure(&a.text, .Body, px, s.text)
		band := pf.Rect{pic.x, pic.y + pic.h - h - 4 * dp, pic.w, h + 4 * dp}
		pf.rect_fill(&a.plat, band, {0, 0, 0, 0.6})
		tx.text_draw(&a.text, .Body, px, s.text, pic.x + 4 * dp, band.y + 2 * dp, {1, 1, 1, 1})
		return
	}
}

// click_draw: the click point at the card's end: a filled dot when the
// clip waits there, a ring when it plays on.
click_draw :: proc(a: ^App, r: pf.Rect, wait: bool, dp: f32) {
	cx, cy := r.x + r.w - 14 * dp, r.y + r.h - 12 * dp
	primary := ui.ui_colour_get(&a.ed.ui, "primary")
	circle_fill(a, cx, cy, 6 * dp, primary)
	if !wait {
		circle_fill(a, cx, cy, 4 * dp, ui.ui_colour_get(&a.ed.ui, "surface-container-highest"))
	}
}

// board_touch: tap a card = select its cut (playhead to its start); tap
// its click point = click on or off; drag or wheel = scroll.
board_touch :: proc(a: ^App, t: ui.Touch) {
	_, _, dp := pf.size_get(&a.plat)
	if t.kind == .Wheel {
		a.ed.board_top -= t.wheel * 40 * dp
		return
	}
	if t.kind == .Pointer_Down {
		a.ed.board_base = a.ed.board_top
	}
	g := &a.ed.gesture
	tap := gesture_track(a, t)
	if t.kind == .Pointer_Move && g.moved && t.pointer == g.pointer {
		a.ed.board_top = a.ed.board_base - (t.pos.y - g.start.y)
	}
	if tap {
		board_tap(a, t, dp)
	}
}

board_tap :: proc(a: ^App, t: ui.Touch, dp: f32) {
	grid := grid_get(a, t.size.x, dp)
	for _, i in a.project.cuts {
		r := card_rect_get(grid, {0, 0, t.size.x, t.size.y}, i, a.ed.board_top)
		if !rect_has(r, t.pos.x, t.pos.y) {
			continue
		}
		cut := a.project.cuts[i]
		if t.pos.x > r.x + r.w - CLICK_DP * dp && t.pos.y > r.y + r.h - CLICK_DP * dp {
			edit_run(a, core.cut_wait_set(&a.project, i, !cut.wait))
			return
		}
		a.ed.sel = {.Cut, cut.id}
		a.play.t = f64(core.cut_start_get(&a.project, i))
		a.ed.dirty = true
		return
	}
}
