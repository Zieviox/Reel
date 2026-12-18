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
	down:    bool,
}

gesture_track :: proc(a: ^App, t: ui.Touch) -> (tap: bool) {
	g := &a.ed.gesture
	_, _, dp := pf.size_get(&a.plat)
	#partial switch t.kind {
	case .Pointer_Down:
		if g.down && t.pointer != g.pointer {
			g.moved = true // a second finger: a gesture, never a tap
			return false
		}
		g^ = {t.pos, t.pos, a.play.t, false, t.pointer, true}
	case .Pointer_Move:
		if t.pointer == g.pointer {
			g.moved ||= math.hypot(t.pos.x - g.start.x, t.pos.y - g.start.y) > SLOP_DP * dp
		}
	case .Pointer_Up:
		if t.pointer != g.pointer {
			return false
		}
		g.down = false
		return !g.moved
	}
	return false
}

timeline_wheel :: proc(a: ^App, t: ui.Touch, dp: f32) {
	v := &a.ed.view
	if t.ctrl {
		v.frame_dp = clamp(v.frame_dp * (1.25 if t.wheel > 0 else 0.8), ZOOM_MIN, ZOOM_MAX)
		return
	}
	v.top = max(v.top - t.wheel * 40 * dp, 0)
}

// timeline_tap: the ruler moves the playhead there; any other lane
// selects what is under the finger. A selected subtitle fills the
// Subtitle sheet, so the sheet edits it.
timeline_tap :: proc(a: ^App, t: ui.Touch, dp: f32) {
	frame := touch_frame_get(a, t, dp)
	for l in lanes_build(&a.project, dp, a.ed.view.top) {
		if t.pos.y < l.y || t.pos.y >= l.y + l.h {
			continue
		}
		a.ed.dirty = true
		if l.kind == .Ruler {
			a.play.t = clamp(math.floor(frame), 0, f64(max(core.project_length_get(&a.project) - 1, 0)))
			return
		}
		a.ed.sel = lane_pick(a, l, frame, f64(12 / a.ed.view.frame_dp))
		if i := core.table_index_find(a.project.subtitles[:], a.ed.sel.id); a.ed.sel.kind == .Subtitle && i >= 0 {
			sub_fields_set(a, a.project.subtitles[i].text, a.project.subtitles[i].speaker)
		}
		return
	}
}

// lane_pick: what a tap at frame selects in lane l (a key within slop
// frames first).
lane_pick :: proc(a: ^App, l: Lane, frame, slop: f64) -> Selection {
	starts := core.cut_starts_build(&a.project, context.temp_allocator)
	#partial switch l.kind {
	case .Clips:
		if i, _, ok := core.cut_find(&a.project, int(frame)); ok {
			return {.Cut, a.project.cuts[i].id}
		}
	case .Camera, .Layer:
		target := core.CAMERA if l.kind == .Camera else l.layer
		if id, ok := key_near_find(a, starts, target, frame, slop); ok {
			return {.Key, id}
		}
		if l.kind == .Layer {
			swap_open(a, l.layer, int(frame))
		}
		return {.Layer, l.layer} if l.kind == .Layer else {.Camera, 0}
	case .Subtitles:
		for sub in a.project.subtitles {
			if f := int(frame) - starts[sub.cut]; f >= sub.rel_in && f < sub.rel_out {
				return {.Subtitle, sub.id}
			}
		}
	case .Sounds:
		return sound_pick(a, starts, int(frame))
	}
	return {}
}

sound_pick :: proc(a: ^App, starts: map[core.Id]int, frame: int) -> Selection {
	for so in a.project.sounds {
		base := starts[so.cut] if so.cut != 0 else 0
		if frame >= base + so.rel && frame < base + so.rel + so.length {
			return {.Sound, so.id}
		}
	}
	return {}
}

// key_near_find: the target's key nearest frame, within slop frames.
key_near_find :: proc(a: ^App, starts: map[core.Id]int, target: core.Id, frame, slop: f64) -> (core.Id, bool) {
	best, gap := core.Id(0), slop
	for k in a.project.keys {
		if d := abs(f64(starts[k.cut] + k.rel) - frame); k.target == target && d <= gap {
			best, gap = k.id, d
		}
	}
	return best, best != 0
}

// swap_open: a tap on a picture block moves the playhead to where the
// picture starts and opens the Images sheet (a tap there swaps it).
swap_open :: proc(a: ^App, layer: core.Id, frame: int) {
	i, start, ok := core.cut_find(&a.project, frame)
	if !ok {
		return
	}
	cut, best := a.project.cuts[i].id, -1
	for s in a.project.swaps {
		if s.cut == cut && s.layer == layer && s.rel <= frame - start && s.rel > best {
			best = s.rel
		}
	}
	if best >= 0 {
		a.play.t = f64(start + best)
		ui.ui_actions_run(&a.ed.ui, `[{"t":"go","nav":{"type":">>","to":"Images"}}]`)
	}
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
