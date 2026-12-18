package app

import "core:math"
import "core:math/linalg"
import "../core"
import "../ui"

// Stage gestures (design/0-ux-plan.md sections 5 and 13). A tap selects
// the top layer under the finger, else the camera. With the camera
// selected: drag = pan, pinch = zoom, twist = roll (mouse: drag, wheel,
// Shift + drag). With a layer selected the same gestures move, scale and
// roll the layer. Each gesture is one undo step.

// Fingers: up to two pointers of one gesture. start is taken again when
// a finger lands or lifts, so a pinch that becomes a drag goes on without
// a jump.
Fingers :: struct {
	ids:   [2]u64,
	n:     int,
	start: [2][2]f32,
	now:   [2][2]f32,
}

// Grab: a gesture on the Stage (finger points in frame px, the project's
// pixels) or the Timeline (px in the element).
Grab :: struct {
	using fingers: Fingers,
	cam:   core.Camera, // the camera at the start
	layer: core.Layer, // the selected layer at the start
	live:  bool, // the gesture's undo step is open
	roll:  bool, // mouse: Shift + drag rolls
}

// Pose: what the fingers did since the start: the point under `from`
// goes to `to`, sizes times scale, turned by turn degrees.
Pose :: struct {
	from, to:    [2]f32,
	scale, turn: f32,
}

stage_touch :: proc(a: ^App, t: ui.Touch) {
	if t.kind == .Wheel {
		stage_wheel(a, t)
		return
	}
	tap := gesture_track(a, t)
	f := frame_point_get(a, t)
	#partial switch t.kind {
	case .Pointer_Down:
		grab_add(a, t.pointer, f, t.shift)
	case .Pointer_Move:
		grab_move(a, t.pointer, f)
	case .Pointer_Up:
		grab_end(a, t.pointer)
	}
	if tap {
		stage_tap(a, t)
	}
}

// stage_tap: the top layer under the finger, else the camera.
stage_tap :: proc(a: ^App, t: ui.Touch) {
	a.ed.sel = {.Camera, 0}
	if id, ok := layer_under_find(a, t); ok {
		a.ed.sel = {.Layer, id}
	}
	a.ed.dirty = true
}

// frame_point_get: a point of the Stage element in frame px.
frame_point_get :: proc(a: ^App, t: ui.Touch) -> [2]f32 {
	p := &a.project
	if p.width <= 0 || p.height <= 0 {
		return {}
	}
	scale, area := frame_fit_get({0, 0, t.size.x, t.size.y}, p.width, p.height)
	return {(t.pos.x - area.x) / scale, (t.pos.y - area.y) / scale}
}

grab_add :: proc(a: ^App, id: u64, f: [2]f32, roll: bool) {
	g := &a.ed.grab
	if g.n == 0 {
		g.live, g.roll = false, roll
	}
	fingers_add(&g.fingers, id, f)
	grab_rebase(a)
}

fingers_add :: proc(f: ^Fingers, id: u64, pos: [2]f32) {
	if f.n < 2 {
		f.ids[f.n], f.now[f.n] = id, pos
		f.n += 1
	}
	f.start = f.now
}

fingers_move :: proc(f: ^Fingers, id: u64, pos: [2]f32) {
	for i in 0 ..< f.n {
		if f.ids[i] == id {
			f.now[i] = pos
		}
	}
}

// fingers_drop: the first finger up ends the gesture (the UI stops
// sending the others); another finger up leaves one finger. Gives the
// fingers left.
fingers_drop :: proc(f: ^Fingers, id, first: u64) -> int {
	if f.n == 2 && f.ids[1] == id && id != first {
		f.n = 1
		f.start = f.now
		return 1
	}
	f.n = 0
	return 0
}

// grab_rebase: the start is now (the project already holds the live
// values, so the gesture goes on from them).
grab_rebase :: proc(a: ^App) {
	g := &a.ed.grab
	f := core.frame_build(&a.project, a.play.t, context.temp_allocator)
	g.cam = f.camera
	i := core.table_index_find(a.project.layers[:], a.ed.sel.id)
	if a.ed.sel.kind == .Layer && i >= 0 {
		g.layer = a.project.layers[i]
	}
}

grab_move :: proc(a: ^App, id: u64, f: [2]f32) {
	g := &a.ed.grab
	fingers_move(&g.fingers, id, f)
	if g.n == 0 || !a.ed.gesture.moved {
		return
	}
	pose := grab_pose_get(g, {f32(a.project.width) / 2, f32(a.project.height) / 2})
	#partial switch a.ed.sel.kind {
	case .Camera:
		live_apply(a, camera_ops_build(a, pose))
	case .Layer:
		live_apply(a, layer_ops_build(a, pose))
	}
}

grab_end :: proc(a: ^App, id: u64) {
	g := &a.ed.grab
	if fingers_drop(&g.fingers, id, a.ed.gesture.pointer) > 0 {
		grab_rebase(a)
		return
	}
	if g.live {
		g.live = false
		project_save(a)
	}
}

grab_pose_get :: proc(g: ^Grab, centre: [2]f32) -> Pose {
	if g.n == 1 && g.roll {
		return {centre, centre, 1, angle_get(g.now[0] - centre) - angle_get(g.start[0] - centre)}
	}
	if g.n == 1 {
		return {g.start[0], g.now[0], 1, 0}
	}
	d0, d1 := g.start[1] - g.start[0], g.now[1] - g.now[0]
	scale := linalg.length(d1) / max(linalg.length(d0), 1)
	from, to := (g.start[0] + g.start[1]) / 2, (g.now[0] + g.now[1]) / 2
	return {from, to, scale, angle_get(d1) - angle_get(d0)}
}

// angle_get: degrees, clockwise on screen (y points down).
angle_get :: proc(v: [2]f32) -> f32 {
	return math.to_degrees(math.atan2(v.y, v.x))
}

// live_apply: the first change of a gesture opens its undo step; the
// next ones change the project without history (the step already holds
// the values from before the gesture).
live_apply :: proc(a: ^App, ops: []core.Op) {
	if len(ops) == 0 {
		return
	}
	if a.ed.grab.live {
		delete(core.ops_apply(&a.project, ops))
		delete(ops)
	} else {
		core.edit_apply(&a.project, &a.history, ops)
		a.ed.grab.live = true
	}
	a.ed.dirty = true
}

// stage_wheel: zoom (camera) or scale (layer) about the mouse, one undo
// step a notch.
stage_wheel :: proc(a: ^App, t: ui.Touch) {
	grab_rebase(a)
	f := frame_point_get(a, t)
	pose := Pose{f, f, math.pow(f32(1.1), t.wheel), 0}
	#partial switch a.ed.sel.kind {
	case .Camera:
		edit_run(a, camera_ops_build(a, pose))
	case .Layer:
		edit_run(a, layer_ops_build(a, pose))
	}
}
