package iske_clay

import "core:math"
import clay "clay"
import iske "../../../impl/odin"

// Pointer, wheel and keys. The host gives the events in px and ms; out come
// the Iske actions (with `from`, the key of the node that sent them) for
// iske.act. An action lives in the frame's scratch: give it to act before
// the next frame_build.

// SLOP: a press that moves more than this (dp) is a scroll, not a tap
// (wrappers/js/dom/src/input.js).
SLOP :: 8

Pointer :: struct {
	pos, start: [2]f32,
	wheel:      clay.Vector2,
	down:       bool,
	moved:      bool, // went past the slop
	held:       bool, // the hold action went
	capture:    bool, // a slider has the pointer
	host:       bool, // a custom element has the pointer (the host reads it)
	target:     u32, // the element the press hit (0: none)
	down_ms:    f64,
}

pointer_press :: proc(u: ^Ui, x, y: f32, ms: f64) -> iske.Value {
	context.allocator = u.scratch
	p := &u.pointer
	p.pos, p.start, p.down, p.down_ms = {x, y}, {x, y}, true, ms
	p.moved, p.held, p.capture, p.host = false, false, false, false
	clay.SetCurrentContext(u.ctx)
	clay.SetPointerState(p.pos, true)
	p.target = hit_find(u)
	h := u.hits[p.target]
	p.host = h.custom != ""
	if iske.act_str(h.tap, "t") != "slide" {
		return nil
	}
	p.capture = true
	return slide_value(u, h)
}

pointer_move :: proc(u: ^Ui, x, y: f32) -> iske.Value {
	context.allocator = u.scratch
	p := &u.pointer
	p.pos = {x, y}
	clay.SetCurrentContext(u.ctx)
	clay.SetPointerState(p.pos, p.down)
	if p.down && math.hypot(x - p.start.x, y - p.start.y) > dp(u, SLOP) {
		p.moved = true
	}
	if !p.capture {
		return nil
	}
	return slide_value(u, u.hits[p.target])
}

// pointer_release: a press that did not move, hold or slide is a tap.
// (Read pointer_custom_get first: the release ends the host's press.)
pointer_release :: proc(u: ^Ui, x, y: f32) -> iske.Value {
	context.allocator = u.scratch
	p := &u.pointer
	p.pos, p.down, p.host = {x, y}, false, false
	clay.SetCurrentContext(u.ctx)
	clay.SetPointerState(p.pos, false)
	if p.capture || p.moved || p.held {
		p.capture = false
		return nil
	}
	h, ok := u.hits[p.target]
	if !ok || h.tap == nil {
		focus_end(u)
		return nil
	}
	return tap_send(u, h)
}

// pointer_tick: call it each frame; after app.gestures.hold ms a still press
// sends its hold action.
pointer_tick :: proc(u: ^Ui, ms: f64) -> iske.Value {
	context.allocator = u.scratch
	p := &u.pointer
	if !p.down || p.moved || p.held || ms - p.down_ms < u.app.gestures.hold {
		return nil
	}
	h := u.hits[p.target]
	if h.hold == nil {
		return nil
	}
	p.held = true
	return from_set(h.hold, h.k)
}

// pointer_custom_get: the custom element the press went to: its name, key
// and box (px). ok is false when the press is not on one.
pointer_custom_get :: proc(u: ^Ui) -> (name, key: string, box: [4]f32, ok: bool) {
	if !u.pointer.host {
		return
	}
	return custom_box_get(u, u.pointer.target)
}

// custom_under_get: the custom element under the pointer now (for the
// wheel), if the top layer has one there.
custom_under_get :: proc(u: ^Ui) -> (name, key: string, box: [4]f32, ok: bool) {
	clay.SetCurrentContext(u.ctx)
	return custom_box_get(u, hit_find(u))
}

custom_box_get :: proc(u: ^Ui, id: u32) -> (name, key: string, box: [4]f32, ok: bool) {
	h := u.hits[id]
	if h.custom == "" {
		return
	}
	clay.SetCurrentContext(u.ctx)
	b := clay.GetElementData({id = id}).boundingBox
	return h.custom, h.k, {b.x, b.y, b.width, b.height}, true
}

// wheel_add: wheel or touchpad scroll in lines (Clay moves 10 px a line).
wheel_add :: proc(u: ^Ui, dx, dy: f32) {
	u.pointer.wheel += {dx, dy}
}

// hit_find: the last tappable element under the pointer: the deepest one in
// the top layer (Clay lists parents before children, top layer only).
hit_find :: proc(u: ^Ui) -> u32 {
	over := clay.GetPointerOverIds()
	ids := over.internalArray[:over.length]
	#reverse for id in ids {
		if id.id in u.hits {
			return id.id
		}
	}
	return 0
}

tap_send :: proc(u: ^Ui, h: Hit) -> iske.Value {
	if iske.act_str(h.tap, "t") == "focus" {
		focus_start(u, h.tap)
		return nil
	}
	if h.k != u.fields.focus {
		focus_end(u)
	}
	return from_set(h.tap, h.k)
}

// from_set: the action with `from` (the action's own `from` wins).
from_set :: proc(a: iske.Value, k: string) -> iske.Value {
	o, ok := a.(iske.Obj)
	if !ok {
		return a
	}
	out := iske.obj_copy(o)
	if iske.act_str(a, "from") == "" {
		iske.obj_set(&out, "from", k)
	}
	return out
}

// slide_value: the slider's change with the value under the pointer,
// rounded to the step.
slide_value :: proc(u: ^Ui, h: Hit) -> iske.Value {
	box := clay.GetElementData({id = u.pointer.target}).boundingBox
	r := list(h.tap, "range")
	lo, hi := iske.number_get(r[0]), iske.number_get(r[1])
	at := f64(clamp((u.pointer.pos.x - box.x) / max(box.width, 1), 0, 1))
	value := lo + at * (hi - lo)
	step := iske.number_get(field(h.tap, "step"))
	if step > 0 {
		value = lo + math.round((value - lo) / step) * step
	}
	change, _ := field(h.tap, "change").(iske.Obj)
	out := iske.obj_copy(change)
	iske.obj_set(&out, "value", value)
	return from_set(out, h.k)
}
