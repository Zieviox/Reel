package platform

import "core:strings"
import sdl "vendor:sdl3"

Event_Kind :: enum u8 {
	None,
	Quit,
	Pointer_Down, // a finger or a mouse button
	Pointer_Move,
	Pointer_Up,
	Wheel,
	Key,
	Text, // typed text (after text_input_set on)
	Resize,
	Background, // the app goes to the background: save now
	Files, // the open dialog's answer (no files: cancelled)
}

Key :: enum u8 {
	Other,
	Space,
	Left,
	Right,
	Enter,
	Back,
	Escape,
	A,
	T,
	Z,
}

// Event is one input in Reel's own terms: touch and mouse are both pointers.
// x, y are in pixels. pointer 0 is the mouse; fingers have other ids.
Event :: struct {
	kind:    Event_Kind,
	pointer: u64,
	x, y:    f32,
	wheel:   f32,
	key:     Key,
	shift:   bool,
	ctrl:    bool,
	text:    string, // Text: the characters (temp allocator)
	files:   []string, // Files: paths or content:// addresses (temp allocator)
}

events_poll :: proc(p: ^Platform, out: ^[dynamic]Event) {
	e: sdl.Event
	for sdl.PollEvent(&e) {
		ev := event_from_sdl(p, e)
		if ev.kind != .Key {
			mods := sdl.GetModState()
			ev.shift = .LSHIFT in mods || .RSHIFT in mods
			ev.ctrl = .LCTRL in mods || .RCTRL in mods
		}
		if ev.kind != .None {
			append(out, ev)
		}
	}
	picks_take(p, out)
}

event_from_sdl :: proc(p: ^Platform, e: sdl.Event) -> Event {
	#partial switch e.type {
	case .QUIT:
		return {kind = .Quit}
	case .WINDOW_PIXEL_SIZE_CHANGED:
		return {kind = .Resize}
	case .DID_ENTER_BACKGROUND, .WILL_ENTER_BACKGROUND:
		return {kind = .Background}
	case .MOUSE_BUTTON_DOWN, .MOUSE_BUTTON_UP, .MOUSE_MOTION:
		return mouse_event_build(p, e)
	case .FINGER_DOWN, .FINGER_UP, .FINGER_MOTION:
		return finger_event_build(p, e)
	case .MOUSE_WHEEL:
		x, y := mouse_pixels_get(p, e.wheel.mouse_x, e.wheel.mouse_y)
		return {kind = .Wheel, x = x, y = y, wheel = e.wheel.y}
	case .KEY_DOWN:
		return key_event_build(e.key)
	case .TEXT_INPUT:
		return {kind = .Text, text = strings.clone_from_cstring(e.text.text, context.temp_allocator)}
	}
	return {}
}

mouse_event_build :: proc(p: ^Platform, e: sdl.Event) -> Event {
	#partial switch e.type {
	case .MOUSE_BUTTON_DOWN:
		x, y := mouse_pixels_get(p, e.button.x, e.button.y)
		return {kind = .Pointer_Down, x = x, y = y}
	case .MOUSE_BUTTON_UP:
		x, y := mouse_pixels_get(p, e.button.x, e.button.y)
		return {kind = .Pointer_Up, x = x, y = y}
	}
	x, y := mouse_pixels_get(p, e.motion.x, e.motion.y)
	return {kind = .Pointer_Move, x = x, y = y}
}

finger_event_build :: proc(p: ^Platform, e: sdl.Event) -> Event {
	w, h, _ := size_get(p)
	ev := Event{pointer = u64(e.tfinger.fingerID) + 1, x = e.tfinger.x * w, y = e.tfinger.y * h}
	#partial switch e.type {
	case .FINGER_DOWN:
		ev.kind = .Pointer_Down
	case .FINGER_UP:
		ev.kind = .Pointer_Up
	case:
		ev.kind = .Pointer_Move
	}
	return ev
}

// mouse_pixels_get turns window points into drawing pixels (high-density screens).
mouse_pixels_get :: proc(p: ^Platform, x, y: f32) -> (f32, f32) {
	return x * sdl.GetWindowPixelDensity(p.window), y * sdl.GetWindowPixelDensity(p.window)
}

key_event_build :: proc(k: sdl.KeyboardEvent) -> Event {
	shift := .LSHIFT in k.mod || .RSHIFT in k.mod
	ctrl := .LCTRL in k.mod || .RCTRL in k.mod
	return {kind = .Key, key = key_from_sdl(k.key), shift = shift, ctrl = ctrl}
}

key_from_sdl :: proc(k: sdl.Keycode) -> Key {
	switch k {
	case sdl.K_SPACE:
		return .Space
	case sdl.K_LEFT:
		return .Left
	case sdl.K_RIGHT:
		return .Right
	case sdl.K_RETURN:
		return .Enter
	case sdl.K_BACKSPACE:
		return .Back
	case sdl.K_ESCAPE, sdl.K_AC_BACK:
		return .Escape
	case sdl.K_A:
		return .A
	case sdl.K_T:
		return .T
	case sdl.K_Z:
		return .Z
	}
	return .Other
}

// text_input_set turns typing on or off (on Android: the screen keyboard).
text_input_set :: proc(p: ^Platform, on: bool) {
	if on == sdl.TextInputActive(p.window) {
		return
	}
	if on {
		_ = sdl.StartTextInput(p.window)
	} else {
		_ = sdl.StopTextInput(p.window)
	}
}
