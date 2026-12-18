package app

import core "../core"
import pf "../platform"

input_apply :: proc(a: ^App, e: pf.Event) {
	#partial switch e.kind {
	case .Quit:
		a.running = false
	case .Key:
		key_apply(a, e.key)
	case .Pointer_Down:
		pointer_down_apply(a, e)
	case .Pointer_Move:
		if a.drag == .Track {
			seek_apply(a, e.x)
		}
	case .Pointer_Up:
		a.drag = .None
	}
}

key_apply :: proc(a: ^App, k: pf.Key) {
	#partial switch k {
	case .Space:
		play_toggle(a)
	case .Right, .Enter:
		a.play = core.play_apply(&a.project, a.play, {click = true})
	case .Left, .Back:
		a.play = core.play_apply(&a.project, a.play, {back = true})
	case .A:
		a.play.auto = !a.play.auto
	case .Escape:
		editor_return(a)
	}
}

// pointer_down_apply: the bar's controls first; a tap on the Stage is the
// viewer's click (next clip), like in the exported player.
pointer_down_apply :: proc(a: ^App, e: pf.Event) {
	w, h, dp := pf.size_get(&a.plat)
	l := layout_build(w, h, dp)
	switch {
	case rect_has(l.play, e.x, e.y):
		play_toggle(a)
	case rect_has(l.auto, e.x, e.y):
		a.play.auto = !a.play.auto
	case rect_has(l.back, e.x, e.y):
		editor_return(a)
	case rect_has(l.track, e.x, e.y):
		a.drag = .Track
		seek_apply(a, e.x)
	case rect_has(l.stage, e.x, e.y):
		a.drag = .Stage
		a.play = core.play_apply(&a.project, a.play, {click = true})
	}
}

play_toggle :: proc(a: ^App) {
	if a.play.finished {
		a.play = core.Play_State{playing = true, auto = a.play.auto}
		return
	}
	if a.play.waiting {
		a.play = core.play_apply(&a.project, a.play, {click = true})
		return
	}
	a.play.playing = !a.play.playing
}

// seek_apply moves the playhead; it keeps playing if it played before.
seek_apply :: proc(a: ^App, x: f32) {
	w, h, dp := pf.size_get(&a.plat)
	l := layout_build(w, h, dp)
	length := core.project_length_get(&a.project)
	a.play.t = f64(track_frame_get(l.track, x, length))
	a.play.waiting = false
	a.play.finished = false
}
