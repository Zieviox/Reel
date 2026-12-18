package app

import "core:math"
import core "../core"
import pf "../platform"
import ui "../ui"

// Gestures on the Timeline, Board and Stage (design/0-ux-plan.md section
// 13). A press that moves less than the slop is a tap (select); more is a
// drag (scrub on the Timeline, camera or layer move on the Stage).

SLOP_DP :: 8

Gesture :: struct {
	start:   [2]f32, // px, in the element
	last:    [2]f32,
	t:       f64, // the playhead at the press
	moved:   bool,
	pointer: u64,
}

gesture_track :: proc(a: ^App, t: ui.Touch) -> (tap: bool) {
	g := &a.ed.gesture
	_, _, dp := pf.size_get(&a.plat)
	#partial switch t.kind {
	case .Pointer_Down:
		g^ = {t.pos, t.pos, a.play.t, false, t.pointer}
	case .Pointer_Move:
		g.moved ||= math.hypot(t.pos.x - g.start.x, t.pos.y - g.start.y) > SLOP_DP * dp
	case .Pointer_Up:
		return !g.moved
	}
	return false
}

// timeline_touch: drag = scrub (the lanes move under the fixed playhead);
// tap = select the lane's thing; wheel = scroll the lanes, ctrl + wheel =
// zoom.
timeline_touch :: proc(a: ^App, t: ui.Touch) {
	_, _, dp := pf.size_get(&a.plat)
	per := a.ed.view.frame_dp * dp
	if t.kind == .Wheel {
		timeline_wheel(a, t, dp)
		return
	}
	g := &a.ed.gesture
	tap := gesture_track(a, t)
	if t.kind == .Pointer_Move && g.moved && t.pointer == g.pointer {
		length := core.project_length_get(&a.project)
		a.play.t = clamp(g.t - f64((t.pos.x - g.start.x) / per), 0, f64(max(length - 1, 0)))
		a.play.playing = false
		a.ed.dirty = true
	}
	if tap {
		timeline_tap(a, t, dp)
	}
}

timeline_wheel :: proc(a: ^App, t: ui.Touch, dp: f32) {
	v := &a.ed.view
	if t.ctrl {
		v.frame_dp = clamp(v.frame_dp * (1.25 if t.wheel > 0 else 0.8), 0.25, 64)
		return
	}
	v.top = max(v.top - t.wheel * 40 * dp, 0)
}

// timeline_tap: the ruler moves the playhead there; any other lane
// selects what is under the finger. A selected subtitle fills the
// Subtitle sheet, so the sheet edits it.
timeline_tap :: proc(a: ^App, t: ui.Touch, dp: f32) {
	s := Span{{0, 0, t.size.x, t.size.y}, t.size.x / 2, a.play.t, a.ed.view.frame_dp * dp}
	frame := int(s.t + f64((t.pos.x - s.mid) / s.per))
	for l in lanes_build(&a.project, dp, a.ed.view.top) {
		if t.pos.y < l.y || t.pos.y >= l.y + l.h {
			continue
		}
		a.ed.dirty = true
		if l.kind == .Ruler {
			a.play.t = f64(clamp(frame, 0, max(core.project_length_get(&a.project) - 1, 0)))
			return
		}
		a.ed.sel = lane_pick(a, l, frame)
		if i := core.table_index_find(a.project.subtitles[:], a.ed.sel.id); a.ed.sel.kind == .Subtitle && i >= 0 {
			sub_fields_set(a, a.project.subtitles[i].text, a.project.subtitles[i].speaker)
		}
		return
	}
}

// lane_pick: what a tap at frame selects in lane l.
lane_pick :: proc(a: ^App, l: Lane, frame: int) -> Selection {
	starts := core.cut_starts_build(&a.project, context.temp_allocator)
	#partial switch l.kind {
	case .Clips:
		if i, _, ok := core.cut_find(&a.project, frame); ok {
			return {.Cut, a.project.cuts[i].id}
		}
	case .Camera:
		return {.Camera, 0}
	case .Layer:
		return {.Layer, l.layer}
	case .Subtitles:
		for sub in a.project.subtitles {
			start := starts[sub.cut]
			if frame >= start + sub.rel_in && frame < start + sub.rel_out {
				return {.Subtitle, sub.id}
			}
		}
	case .Sounds:
		for so in a.project.sounds {
			base := starts[so.cut] if so.cut != 0 else 0
			if frame >= base + so.rel && frame < base + so.rel + so.length {
				return {.Sound, so.id}
			}
		}
	}
	return {}
}

// board_touch: a tap on a card selects its cut and moves the playhead to
// its start.
board_touch :: proc(a: ^App, t: ui.Touch) {
	if !gesture_track(a, t) {
		return
	}
	_, _, dp := pf.size_get(&a.plat)
	i := board_card_find(a, t.pos, t.size.x, dp)
	if i < 0 {
		return
	}
	a.ed.sel = {.Cut, a.project.cuts[i].id}
	a.play.t = f64(core.cut_start_get(&a.project, i))
	a.ed.dirty = true
}

board_card_find :: proc(a: ^App, pos: [2]f32, width, dp: f32) -> int {
	gap := CARD_GAP_DP * dp
	cols := max(int((width - gap) / (CARD_MIN_DP * dp + gap)), 1)
	w := (width - gap * f32(cols + 1)) / f32(cols)
	h := w * 9 / 16 + 24 * dp
	col, row := int((pos.x - gap) / (w + gap)), int((pos.y - gap) / (h + gap))
	i := row * cols + col
	return i if col < cols && i < len(a.project.cuts) && pos.x >= gap && pos.y >= gap else -1
}

// stage_touch: a tap selects the top layer under the finger (its box), or
// the camera where there is none.
stage_touch :: proc(a: ^App, t: ui.Touch) {
	if !gesture_track(a, t) {
		return
	}
	a.ed.sel = {.Camera, 0}
	if id, ok := layer_under_find(a, t); ok {
		a.ed.sel = {.Layer, id}
	}
	a.ed.dirty = true
}

layer_under_find :: proc(a: ^App, t: ui.Touch) -> (core.Id, bool) {
	p := &a.project
	if p.width <= 0 || p.height <= 0 {
		return 0, false
	}
	scale, area := frame_fit_get({0, 0, t.size.x, t.size.y}, p.width, p.height)
	x, y := (t.pos.x - area.x) / scale, (t.pos.y - area.y) / scale // project px
	f := core.frame_build(p, a.play.t, context.temp_allocator)
	#reverse for d in f.layers {
		if place_has(p, d, x, y) {
			return d.layer, true
		}
	}
	return 0, false
}

// place_has: (x, y) in project px falls on the layer's picture.
place_has :: proc(p: ^core.Project, d: core.Layer_Draw, x, y: f32) -> bool {
	i := core.media_index_find(p, d.image)
	if i < 0 {
		return false
	}
	m := p.media[i]
	inv := core.affine_invert(d.place)
	q := core.affine_point_apply(inv, x, y)
	return q.x >= 0 && q.y >= 0 && q.x < f32(m.w) && q.y < f32(m.h)
}
