package app

import core "../core"
import pf "../platform"
import tx "../text"
import ui "../ui"

// What each Timeline lane shows (blocks, keys, the clip bar).

// block_draw: a span of frames in a lane as a block with a name, 2 dp in
// from the lane's edges and 1 from the block's ends.
block_draw :: proc(a: ^App, s: Span, r: pf.Rect, from, to: int, name, role: string, dp: f32) {
	x0, x1 := span_x(s, f64(from)) + dp, span_x(s, f64(to)) - dp
	if x1 < r.x || x0 > r.x + r.w || x1 <= x0 {
		return
	}
	box := pf.Rect{x0, r.y + 14 * dp, x1 - x0, r.h - 16 * dp}
	pf.rect_fill(&a.plat, box, ui.ui_colour_get(&a.ed.ui, role))
	if name == "" || box.w < 24 * dp {
		return
	}
	text_role := "on-secondary-container" if role == "secondary-container" else "on-surface"
	pf.clip_set(&a.plat, ui.rect_cut(s.box, box))
	tx.text_draw(&a.text, .Body, int(11 * dp), name, max(x0, r.x + 48 * dp) + 4 * dp, box.y, ui.ui_colour_get(&a.ed.ui, text_role))
	pf.clip_set(&a.plat, s.box)
}

// clips_draw: one bar per clip; a clip that waits for a click ends in a
// darker mark (the click point).
clips_draw :: proc(a: ^App, s: Span, r: pf.Rect, dp: f32) {
	for c in core.clips_get(&a.project, context.temp_allocator) {
		x0, x1 := span_x(s, f64(c.start)) + dp, span_x(s, f64(c.end)) - dp
		box := pf.Rect{x0, r.y + 4 * dp, x1 - x0, r.h - 8 * dp}
		pf.rect_fill(&a.plat, box, ui.ui_colour_get(&a.ed.ui, "inverse-primary"))
		last := a.project.cuts[c.first + c.count - 1]
		if last.wait {
			pf.rect_fill(&a.plat, {x1 - 4 * dp, box.y, 4 * dp, box.h}, ui.ui_colour_get(&a.ed.ui, "primary"))
		}
	}
	handle_draw(a, s, r, dp)
}

// handle_draw: while a clip's end is dragged, where it lands.
handle_draw :: proc(a: ^App, s: Span, r: pf.Rect, dp: f32) {
	v := a.ed.view
	if v.drag != .Handle || v.handle[1] < 0 {
		return
	}
	end := core.cut_start_get(&a.project, v.handle[1]) + a.project.cuts[v.handle[1]].length
	x := span_x(s, f64(end))
	pf.rect_fill(&a.plat, {x - 2 * dp, r.y, 4 * dp, r.h}, ui.ui_colour_get(&a.ed.ui, "primary"))
}

// swaps_draw: each swap as a block until the next swap of the layer or the
// cut's end, named after its image.
swaps_draw :: proc(a: ^App, s: Span, r: pf.Rect, layer: core.Id, dp: f32) {
	starts := core.cut_starts_build(&a.project, context.temp_allocator)
	for sw in a.project.swaps {
		if sw.layer != layer || sw.image == core.EMPTY {
			continue
		}
		start := starts[sw.cut]
		end := start + a.project.cuts[core.cut_index_find(&a.project, sw.cut)].length
		for other in a.project.swaps {
			if other.layer == layer && other.cut == sw.cut && other.rel > sw.rel {
				end = min(end, start + other.rel)
			}
		}
		block_draw(a, s, r, start + sw.rel, end, media_name_get(a, sw.image), "surface-container-highest", dp)
	}
}

media_name_get :: proc(a: ^App, id: core.Id) -> string {
	if i := core.media_index_find(&a.project, id); i >= 0 {
		return a.project.media[i].name
	}
	return ""
}

// keys_draw: a diamond (10 dp) at each frame that has a key of the target.
keys_draw :: proc(a: ^App, s: Span, r: pf.Rect, target: core.Id, dp: f32) {
	starts := core.cut_starts_build(&a.project, context.temp_allocator)
	col := ui.ui_colour_get(&a.ed.ui, "primary")
	cy := r.y + r.h / 2 + 4 * dp
	picked := core.key_group_list(&a.project, a.ed.sel.id, context.temp_allocator) if a.ed.sel.kind == .Key else nil
	for k in a.project.keys {
		if k.target != target {
			continue
		}
		x := span_x(s, f64(starts[k.cut] + k.rel))
		if len(picked) > 0 && picked[0].target == k.target && picked[0].cut == k.cut && picked[0].rel == k.rel {
			diamond_fill(a, x, cy, 9 * dp, ui.ui_colour_get(&a.ed.ui, "on-surface"))
		}
		diamond_fill(a, x, cy, 5 * dp, col)
	}
}

diamond_fill :: proc(a: ^App, x, y, d: f32, colour: pf.Color) {
	pf.shape_fill(&a.plat, {{x, y - d}, {x + d, y}, {x, y + d}, {x - d, y}}, colour)
}

subtitles_draw :: proc(a: ^App, s: Span, r: pf.Rect, dp: f32) {
	starts := core.cut_starts_build(&a.project, context.temp_allocator)
	for sub in a.project.subtitles {
		start := starts[sub.cut]
		block_draw(a, s, r, start + sub.rel_in, start + sub.rel_out, sub.text, "secondary-container", dp)
	}
}

// sounds_draw: a sound in a cut starts with the cut; a music bed (cut 0)
// starts at frame 0.
sounds_draw :: proc(a: ^App, s: Span, r: pf.Rect, dp: f32) {
	starts := core.cut_starts_build(&a.project, context.temp_allocator)
	for so in a.project.sounds {
		base := starts[so.cut] if so.cut != 0 else 0
		block_draw(a, s, r, base + so.rel, base + so.rel + so.length, media_name_get(a, so.media), "surface-container-high", dp)
		wave_draw(a, s, r, base + so.rel, so, dp)
	}
}

// wave_draw: the sound's loudness under its block, one bar per 2 dp.
wave_draw :: proc(a: ^App, s: Span, r: pf.Rect, from: int, so: core.Sound, dp: f32) {
	slot := pcm_slot_get(a, so.media)
	if !slot.ok || len(slot.peaks) == 0 {
		return
	}
	x0 := max(span_x(s, f64(from)), s.box.x)
	x1 := min(span_x(s, f64(from + so.length)), s.box.x + s.box.w)
	mid, half := r.y + r.h - 9 * dp, 7 * dp
	colour := ui.ui_colour_get(&a.ed.ui, "on-surface-variant", 0.6)
	peaks_per_frame := 100 / f64(max(a.project.fps, 1))
	for x := x0; x < x1; x += 2 * dp {
		frame := s.t + f64(x - s.box.x - s.mid) / f64(s.per) - f64(from)
		k := int(frame * peaks_per_frame)
		if k < 0 || k >= len(slot.peaks) {
			continue
		}
		v := min(slot.peaks[k], 1) * half
		pf.rect_fill(&a.plat, {x, mid - v, dp, 2 * v + dp}, colour)
	}
}
