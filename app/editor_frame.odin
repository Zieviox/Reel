package app

import pf "../platform"
import ui "../ui"

// editor_input_apply: input goes to the UI; keys it does not use are the
// editor's (design/0-ux-plan.md section 13).
editor_input_apply :: proc(a: ^App, e: pf.Event) {
	#partial switch e.kind {
	case .Quit:
		a.running = false
	case .Background:
		project_save(a)
	case .Files:
		files_apply(a, e.files)
	case .Key:
		if !ui.ui_event(&a.ed.ui, e) {
			editor_key_apply(a, e)
		}
	case:
		ui.ui_event(&a.ed.ui, e)
	}
}

editor_key_apply :: proc(a: ^App, e: pf.Event) {
	if e.ctrl && e.key == .Z {
		command_run(a, {fn = "redo" if e.shift else "undo"})
		return
	}
	#partial switch e.key {
	case .Space:
		command_run(a, {fn = "pause" if a.play.playing else "play"})
	case .Left, .Right:
		frame_step(a, (-1 if e.key == .Left else 1) * (a.project.fps if e.shift else 1))
	case .T:
		tuck_start(a)
	case .Escape:
		a.ed.sel = {}
	}
	a.ed.dirty = true
}

// editor_frame: the layout's commands and touches, its data, then the draw.
editor_frame :: proc(a: ^App, dt: f32) {
	commands_run(a)
	touches_apply(a)
	place_fields_refresh(a)
	editor_data_push(a)
	w, h, dp := pf.size_get(&a.plat)
	a.ed.ui.dark = ui.ui_bool_get(&a.ed.ui, "DARK")
	pf.frame_begin(&a.plat, BACK)
	ui.ui_frame(&a.ed.ui, w, h, dp, dt)
	pf.frame_end(&a.plat)
}

// editor_return: back from Preview to the editor, at the same frame.
editor_return :: proc(a: ^App) {
	if a.player {
		return
	}
	a.ed.on, a.ed.dirty = true, true
	a.play.playing, a.play.waiting = false, false
}

// touches_apply: input on the Stage, Timeline and Board (gestures: step 7e).
touches_apply :: proc(a: ^App) {
	for t in a.ed.ui.touches {
		switch t.name {
		case "timeline":
			timeline_touch(a, t)
		case "board":
			board_touch(a, t)
		case "stage":
			stage_touch(a, t)
		}
	}
}
