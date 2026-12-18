package ui

import ic "../iske/wrappers/odin/clay"
import pf "../platform"

// Touch: a pointer event on a custom element (~name), for the app. pos is
// from the element's top left, size is the element's size (both px).
Touch :: struct {
	name, key: string,
	kind:      pf.Event_Kind, // Pointer_Down, Pointer_Move, Pointer_Up, Wheel
	pointer:   u64,
	pos, size: [2]f32,
	wheel:     f32,
	ctrl:      bool,
	shift:     bool,
}

// Press: the pointer the UI follows (the first one down) and the custom
// element it went to, if any. Other fingers go to that element too.
Press :: struct {
	pointer:   u64,
	down:      bool,
	name, key: string, // "" when the press is not on a custom element
	box:       [4]f32,
}

// ui_event gives one input to the UI. A tap runs its Iske action (the
// app's functions land in u.commands); input on a custom element lands in
// u.touches. Returns false for a key the UI does not use (the app may).
ui_event :: proc(u: ^Ui, e: pf.Event) -> bool {
	#partial switch e.kind {
	case .Pointer_Down, .Pointer_Move, .Pointer_Up:
		pointer_apply(u, e)
	case .Wheel:
		wheel_apply(u, e)
	case .Text:
		action_run(u, ic.text_add(u.clay, e.text))
	case .Key:
		return key_apply(u, e)
	}
	return true
}

pointer_apply :: proc(u: ^Ui, e: pf.Event) {
	p := &u.press
	if p.down && e.pointer != p.pointer {
		touch_add(u, e) // a second finger: for the same element
		return
	}
	#partial switch e.kind {
	case .Pointer_Down:
		p.pointer, p.down = e.pointer, true
		action_run(u, ic.pointer_press(u.clay, e.x, e.y, ms_get()))
		p.name, p.key, p.box, _ = ic.pointer_custom_get(u.clay)
		touch_add(u, e)
	case .Pointer_Move:
		action_run(u, ic.pointer_move(u.clay, e.x, e.y))
		touch_add(u, e)
	case .Pointer_Up:
		touch_add(u, e)
		p.down = false
		action_run(u, ic.pointer_release(u.clay, e.x, e.y))
		p.name, p.key = "", ""
	}
}

// touch_add: the event for the custom element the press went to, if any.
touch_add :: proc(u: ^Ui, e: pf.Event) {
	p := u.press
	if p.name == "" {
		return
	}
	pos := [2]f32{e.x - p.box[0], e.y - p.box[1]}
	append(&u.touches, Touch{p.name, p.key, e.kind, e.pointer, pos, {p.box[2], p.box[3]}, 0, e.ctrl, e.shift})
}

// wheel_apply: over a custom element the wheel is the app's; else it
// scrolls (3 lines a notch).
wheel_apply :: proc(u: ^Ui, e: pf.Event) {
	name, key, box, ok := ic.custom_under_get(u.clay)
	if !ok {
		ic.wheel_add(u.clay, 0, e.wheel * 3)
		return
	}
	pos := [2]f32{e.x - box[0], e.y - box[1]}
	append(&u.touches, Touch{name, key, .Wheel, e.pointer, pos, {box[2], box[3]}, e.wheel, e.ctrl, e.shift})
}

// key_apply: while a field has the focus, keys edit it.
key_apply :: proc(u: ^Ui, e: pf.Event) -> bool {
	if ic.focus_get(u.clay) == "" {
		return false
	}
	#partial switch e.key {
	case .Back:
		action_run(u, ic.text_key(u.clay, .Back))
	case .Enter:
		action_run(u, ic.text_key(u.clay, .Enter))
	case .Escape:
		action_run(u, ic.text_key(u.clay, .Escape))
	}
	return true
}

ms_get :: proc() -> f64 {
	return pf.time_get() * 1000
}
