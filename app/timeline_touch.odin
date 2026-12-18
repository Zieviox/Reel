package app

import "core:math/linalg"
import "../core"
import pf "../platform"
import "../ui"

// Timeline gestures: a mostly sideways drag scrubs (the lanes move under
// the fixed playhead), a mostly upright one scrolls the lanes; two
// fingers zoom; a drag from a clip's end moves the end to another cut
// line (one undo step, at release). A tap selects (timeline_tap).
timeline_touch :: proc(a: ^App, t: ui.Touch) {
	_, _, dp := pf.size_get(&a.plat)
	if t.kind == .Wheel {
		timeline_wheel(a, t, dp)
		return
	}
	tap := gesture_track(a, t)
	f := &a.ed.grab.fingers
	#partial switch t.kind {
	case .Pointer_Down:
		fingers_add(f, t.pointer, t.pos)
		timeline_drag_start(a, t, dp)
	case .Pointer_Move:
		fingers_move(f, t.pointer, t.pos)
		timeline_drag_move(a, t, dp)
	case .Pointer_Up:
		timeline_drag_end(a, t)
	}
	if tap {
		timeline_tap(a, t, dp)
	}
}

timeline_drag_start :: proc(a: ^App, t: ui.Touch, dp: f32) {
	v := &a.ed.view
	v.base = {v.frame_dp, v.top, a.play.t}
	if a.ed.grab.n == 2 {
		v.drag = .Zoom
		return
	}
	v.drag = .None
	if first, ok := clip_handle_find(a, t, dp); ok {
		v.drag, v.handle = .Handle, {first, -1}
	}
}

timeline_drag_move :: proc(a: ^App, t: ui.Touch, dp: f32) {
	v := &a.ed.view
	f := a.ed.grab.fingers
	if f.n == 0 || !a.ed.gesture.moved {
		return
	}
	d := f.now[0] - f.start[0]
	if v.drag == .None {
		v.drag = .Scrub if abs(d.x) >= abs(d.y) else .Scroll
	}
	#partial switch v.drag {
	case .Scrub:
		length := core.project_length_get(&a.project)
		a.play.t = clamp(v.base.t - f64(d.x / (v.base.frame_dp * dp)), 0, f64(max(length - 1, 0)))
		a.play.playing = false
	case .Scroll:
		v.top = max(v.base.top - d.y, 0)
	case .Zoom:
		ratio := linalg.length(f.now[1] - f.now[0]) / max(linalg.length(f.start[1] - f.start[0]), 1)
		v.frame_dp = clamp(v.base.frame_dp * ratio, ZOOM_MIN, ZOOM_MAX)
	case .Handle:
		v.handle[1] = cut_line_find(a, touch_frame_get(a, t, dp), v.handle[0])
	}
	a.ed.dirty = true
}

timeline_drag_end :: proc(a: ^App, t: ui.Touch) {
	v := &a.ed.view
	if fingers_drop(&a.ed.grab.fingers, t.pointer, a.ed.gesture.pointer) > 0 {
		v.base = {v.frame_dp, v.top, a.play.t}
		v.drag = .Scrub
		return
	}
	if v.drag == .Handle && v.handle[1] >= v.handle[0] {
		edit_run(a, core.clip_end_set(&a.project, v.handle[0], v.handle[1]))
	}
	v.drag = .None
}

ZOOM_MIN :: 0.25 // dp per frame
ZOOM_MAX :: 64

// touch_frame_get: the frame under a touch on the Timeline.
touch_frame_get :: proc(a: ^App, t: ui.Touch, dp: f32) -> f64 {
	return a.play.t + f64((t.pos.x - t.size.x / 2) / (a.ed.view.frame_dp * dp))
}

// clip_handle_find: a press within 16 dp of a clip's end on the clip bar
// (a 32 dp target, over WCAG 2.5.8's 24) gives the clip's first cut.
clip_handle_find :: proc(a: ^App, t: ui.Touch, dp: f32) -> (int, bool) {
	s := Span{{0, 0, t.size.x, t.size.y}, t.size.x / 2, a.play.t, a.ed.view.frame_dp * dp}
	for l in lanes_build(&a.project, dp, a.ed.view.top) {
		if l.kind != .Clips || t.pos.y < l.y || t.pos.y >= l.y + l.h {
			continue
		}
		for c in core.clips_get(&a.project, context.temp_allocator) {
			if abs(t.pos.x - span_x(s, f64(c.end))) <= 16 * dp {
				return c.first, true
			}
		}
	}
	return 0, false
}

// cut_line_find: the cut (from `first` on) whose end is nearest frame.
cut_line_find :: proc(a: ^App, frame: f64, first: int) -> int {
	best, gap := first, max(f64)
	end := core.cut_start_get(&a.project, first)
	for i in first ..< len(a.project.cuts) {
		end += a.project.cuts[i].length
		if d := abs(f64(end) - frame); d < gap {
			best, gap = i, d
		}
	}
	return best
}

// zoom_run: the Timeline's zoom buttons (the one-pointer way, WCAG
// 2.5.1). Fit shows the whole project on either side of the playhead.
zoom_run :: proc(a: ^App, name: string) {
	_, _, dp := pf.size_get(&a.plat)
	v := &a.ed.view
	switch name {
	case "zoom_in":
		v.frame_dp = min(v.frame_dp * 1.5, ZOOM_MAX)
	case "zoom_out":
		v.frame_dp = max(v.frame_dp / 1.5, ZOOM_MIN)
	case "zoom_fit":
		length := f32(max(core.project_length_get(&a.project), 1))
		v.frame_dp = clamp(v.width / 2 / dp / length, ZOOM_MIN, ZOOM_MAX)
	}
}
