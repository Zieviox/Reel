package app

import "core:fmt"
import core "../core"
import pf "../platform"
import tx "../text"
import ui "../ui"

// The Timeline (design/0-ux-plan.md section 6): lanes under a ruler, the
// playhead fixed in the middle; the lanes move under it.

Lane_Kind :: enum u8 {
	Ruler,
	Clips,
	Camera,
	Layer,
	Subtitles,
	Sounds,
}

Lane :: struct {
	kind:  Lane_Kind,
	layer: core.Id,
	y, h:  f32, // px, in the timeline's box
}

// Lane heights (dp): the ruler and clip bar are thin; picture lanes are
// 40 (room for a name), camera, words and sound 32.
LANE_DP := [Lane_Kind]f32 {
	.Ruler     = 24,
	.Clips     = 20,
	.Camera    = 32,
	.Layer     = 40,
	.Subtitles = 32,
	.Sounds    = 32,
}

Timeline_View :: struct {
	frame_dp: f32, // zoom: dp per frame
	top:      f32, // lanes scrolled up by this (px)
	width:    f32, // px, as last drawn (for Fit)
	drag:     Timeline_Drag,
	base:     Timeline_Base, // the values when the drag (re)started
	handle:   [2]int, // clip handle drag: the clip's first cut, the cut it ends on now (-1: not moved)
}

Timeline_Drag :: enum u8 {
	None, // not decided yet: the first move decides
	Scrub,
	Scroll,
	Zoom,
	Handle,
}

Timeline_Base :: struct {
	frame_dp, top: f32,
	t:             f64,
}

timeline_view_create :: proc() -> Timeline_View {
	return {frame_dp = 4}
}

// lanes_build: the lanes from the top: ruler, clips, camera, each layer
// (top layer first), subtitles, sounds.
lanes_build :: proc(p: ^core.Project, dp, top: f32, allocator := context.temp_allocator) -> []Lane {
	out := make([dynamic]Lane, 0, len(p.layers) + 5, allocator)
	y := -top
	add := proc(out: ^[dynamic]Lane, y: ^f32, kind: Lane_Kind, layer: core.Id, dp: f32) {
		h := LANE_DP[kind] * dp
		append(out, Lane{kind, layer, y^, h})
		y^ += h
	}
	add(&out, &y, .Ruler, 0, dp)
	add(&out, &y, .Clips, 0, dp)
	add(&out, &y, .Camera, 0, dp)
	#reverse for l in p.layers {
		add(&out, &y, .Layer, l.id, dp)
	}
	add(&out, &y, .Subtitles, 0, dp)
	add(&out, &y, .Sounds, 0, dp)
	out[0].y = 0 // the ruler stays on top
	return out[:]
}

// Span: the timeline's x for frames: x = mid + (frame - t) * per.
Span :: struct {
	box:  pf.Rect,
	mid:  f32,
	t:    f64,
	per:  f32, // px per frame
}

span_x :: proc(s: Span, frame: f64) -> f32 {
	return s.box.x + s.mid + f32(frame - s.t) * s.per
}

timeline_draw :: proc(a: ^App, box: pf.Rect) {
	_, _, dp := pf.size_get(&a.plat)
	u := &a.ed.ui
	s := Span{box, box.w / 2, a.play.t, a.ed.view.frame_dp * dp}
	a.ed.view.width = box.w
	pf.rect_fill(&a.plat, box, ui.ui_colour_get(u, "surface"))
	lanes := lanes_build(&a.project, dp, a.ed.view.top)
	#reverse for l in lanes { // the ruler last: over the lanes
		lane_draw(a, s, l, dp)
	}
	cut_lines_draw(a, s)
	cut_outline_draw(a, s, dp)
	playhead_draw(a, s, dp)
}

lane_draw :: proc(a: ^App, s: Span, l: Lane, dp: f32) {
	r := pf.Rect{s.box.x, s.box.y + l.y, s.box.w, l.h}
	u := &a.ed.ui
	lit := l.kind == .Layer && a.ed.sel == {.Layer, l.layer} || l.kind == .Camera && a.ed.sel.kind == .Camera
	pf.rect_fill(&a.plat, r, ui.ui_colour_get(u, "secondary-container" if lit else "surface-container-low"))
	pf.rect_fill(&a.plat, {r.x, r.y + r.h - dp, r.w, dp}, ui.ui_colour_get(u, "outline-variant"))
	switch l.kind {
	case .Ruler:
		ruler_draw(a, s, r, dp)
	case .Clips:
		clips_draw(a, s, r, dp)
	case .Camera:
		keys_draw(a, s, r, core.CAMERA, dp)
	case .Layer:
		swaps_draw(a, s, r, l.layer, dp)
		keys_draw(a, s, r, l.layer, dp)
	case .Subtitles:
		subtitles_draw(a, s, r, dp)
	case .Sounds:
		sounds_draw(a, s, r, dp)
	}
	lane_name_draw(a, l, r, dp)
}

lane_name_draw :: proc(a: ^App, l: Lane, r: pf.Rect, dp: f32) {
	name: string
	#partial switch l.kind {
	case .Camera:
		name = "Camera"
	case .Layer:
		name = layer_name_get(a, l.layer)
	case .Subtitles:
		name = "Words"
	case .Sounds:
		name = "Sound"
	}
	if name != "" {
		px := int(11 * dp)
		tx.text_draw(&a.text, .Medium, px, name, r.x + 4 * dp, r.y + 2 * dp, ui.ui_colour_get(&a.ed.ui, "on-surface-variant"))
	}
}

// ruler_draw: a tick each second, a number each second (or each 5 when
// they would crowd).
ruler_draw :: proc(a: ^App, s: Span, r: pf.Rect, dp: f32) {
	fps := max(a.project.fps, 1)
	every := 1 if s.per * f32(fps) > 40 * dp else 5
	col := ui.ui_colour_get(&a.ed.ui, "on-surface-variant")
	first := max(int(s.t - f64(s.mid / s.per)) / fps, 0)
	for sec := first; ; sec += 1 {
		x := span_x(s, f64(sec * fps))
		if x > r.x + r.w {
			break
		}
		pf.rect_fill(&a.plat, {x, r.y + r.h - 6 * dp, dp, 6 * dp}, col)
		if sec % every == 0 {
			tx.text_draw(&a.text, .Body, int(11 * dp), fmt.tprintf("%ds", sec), x + 3 * dp, r.y + 3 * dp, col)
		}
	}
}

// cut_lines_draw: a line at each cut start, over the lanes.
cut_lines_draw :: proc(a: ^App, s: Span) {
	col := ui.ui_colour_get(&a.ed.ui, "outline")
	start := 0
	for c in a.project.cuts {
		x := span_x(s, f64(start))
		pf.rect_fill(&a.plat, {x, s.box.y, 1, s.box.h}, col)
		start += c.length
	}
}

// playhead_draw: the fixed line in the middle and the time above it.
playhead_draw :: proc(a: ^App, s: Span, dp: f32) {
	col := ui.ui_colour_get(&a.ed.ui, "primary")
	x := s.box.x + s.mid
	pf.rect_fill(&a.plat, {x - dp, s.box.y, 2 * dp, s.box.h}, col)
	text := time_format(int(a.play.t), a.project.fps)
	px := int(12 * dp)
	w, h := tx.text_measure(&a.text, .Medium, px, text)
	pad := 6 * dp
	pill := pf.Rect{x - w / 2 - pad, s.box.y + 2 * dp, w + 2 * pad, h + 2 * dp}
	pf.rect_fill(&a.plat, pill, col)
	tx.text_draw(&a.text, .Medium, px, text, pill.x + pad, pill.y + dp, ui.ui_colour_get(&a.ed.ui, "on-primary"))
}

// cut_outline_draw: the selected cut, outlined 2 dp in primary over all
// lanes (M3 selected state).
cut_outline_draw :: proc(a: ^App, s: Span, dp: f32) {
	i := core.cut_index_find(&a.project, a.ed.sel.id)
	if a.ed.sel.kind != .Cut || i < 0 {
		return
	}
	start := core.cut_start_get(&a.project, i)
	x0, x1 := span_x(s, f64(start)), span_x(s, f64(start + a.project.cuts[i].length))
	r := pf.Rect{x0, s.box.y, x1 - x0, s.box.h}
	outline_draw(a, r, 2 * dp, ui.ui_colour_get(&a.ed.ui, "primary"))
}

outline_draw :: proc(a: ^App, r: pf.Rect, w: f32, colour: pf.Color) {
	pf.rect_fill(&a.plat, {r.x, r.y, r.w, w}, colour)
	pf.rect_fill(&a.plat, {r.x, r.y + r.h - w, r.w, w}, colour)
	pf.rect_fill(&a.plat, {r.x, r.y, w, r.h}, colour)
	pf.rect_fill(&a.plat, {r.x + r.w - w, r.y, w, r.h}, colour)
}
