package app

import "core:encoding/json"
import "core:strings"
import core "../core"
import ui "../ui"

// Commands: the layout's @functions (design/0-ux-plan.md sections 8-10).

// Cursor: the cut under the playhead and the frame in it.
Cursor :: struct {
	index: int, // the cut's place
	cut:   core.Id,
	rel:   int,
	ok:    bool,
}

cursor_get :: proc(a: ^App) -> Cursor {
	i, start, ok := core.cut_find(&a.project, int(a.play.t))
	if !ok {
		return {}
	}
	return {i, a.project.cuts[i].id, int(a.play.t) - start, true}
}

// edit_run applies one user action (with undo) and saves.
edit_run :: proc(a: ^App, ops: []core.Op) {
	if len(ops) == 0 {
		return
	}
	core.edit_apply(&a.project, &a.history, ops)
	a.ed.dirty = true
	project_save(a)
}


commands_run :: proc(a: ^App) {
	for c in a.ed.ui.commands {
		command_run(a, c)
		a.ed.dirty = true
	}
}

command_run :: proc(a: ^App, c: ui.Command) {
	switch c.fn {
	case "undo":
		_ = core.undo_apply(&a.project, &a.history)
	case "redo":
		_ = core.redo_apply(&a.project, &a.history)
	case "preview":
		preview_start(a)
	case "tuck":
		tuck_start(a)
	case "export_pack":
		export_pack_run(a)
	case "export_folder":
		export_folder_open(a)
	case "play", "pause":
		a.play.playing, a.play.auto = c.fn == "play", true
	case "clip_prev", "clip_next":
		a.play = core.play_apply(&a.project, a.play, {click = c.fn == "clip_next", back = c.fn == "clip_prev"})
	case "frame_prev", "frame_next":
		frame_step(a, -1 if c.fn == "frame_prev" else 1)
	case "board_show", "timeline_show":
		a.ed.board = c.fn == "board_show"
	case "zoom_in", "zoom_out", "zoom_fit":
		zoom_run(a, c.fn)
	case "select_clear":
		a.ed.sel = {}
	case:
		tool_run(a, c)
	}
}

tool_run :: proc(a: ^App, c: ui.Command) {
	cur := cursor_get(a)
	switch c.fn {
	case "cut_add":
		edit_run(a, core.cut_add(&a.project, int(a.play.t)))
	case "subtitle_done":
		subtitle_run(a, cur)
	case "place_done":
		place_run(a)
	case "wait_toggle":
		wait_toggle_run(a)
	case "layer_up", "layer_down":
		edit_run(a, core.layer_move(&a.project, a.ed.sel.id, 1 if c.fn == "layer_up" else -1))
	case "layer_show":
		layer_show_run(a, c.at)
	case "key_toggle":
		key_toggle_run(a, cur)
	case "delete":
		delete_run(a)
	case:
		pick_run(a, c, cur)
	}
}

// pick_run: the commands of list rows (sheets) and the time nudges.
pick_run :: proc(a: ^App, c: ui.Command, cur: Cursor) {
	switch c.fn {
	case "ease_set":
		if e := at_index(c.at); e >= 0 && e < len(core.Ease) {
			edit_run(a, core.key_ease_set(&a.project, a.ed.sel.id, core.Ease(e)))
		}
	case "nudge_back", "nudge_on":
		nudge_run(a, -1 if c.fn == "nudge_back" else 1)
	case "swap":
		swap_run(a, cur, c.at)
	case "layer_select":
		layer_select_run(a, c.at)
	case:
		file_command_run(a, c)
	}
}

frame_step :: proc(a: ^App, by: int) {
	a.play.playing, a.play.waiting = false, false
	length := core.project_length_get(&a.project)
	a.play.t = f64(clamp(int(a.play.t) + by, 0, max(length - 1, 0)))
}

preview_start :: proc(a: ^App) {
	a.ed.on = false
	a.play.auto, a.play.playing, a.play.waiting = false, true, false
}

// tuck_start: the Stage and the thin bar only (Gtex rule: the UI tucks
// away any time); the frame and the selection stay for the way back.
tuck_start :: proc(a: ^App) {
	a.ed.on = false
	a.play.playing, a.play.waiting = false, false
}

// subtitle_run: Done in the Subtitle sheet: the selected subtitle takes
// the words; with none selected, a new one starts at the playhead.
subtitle_run :: proc(a: ^App, cur: Cursor) {
	text := ui.ui_text_get(&a.ed.ui, "SUB_TEXT")
	if !cur.ok || strings.trim_space(text) == "" {
		return
	}
	who := ui.ui_text_get(&a.ed.ui, "SUB_WHO")
	text, who = project_string(a, text), project_string(a, who)
	if a.ed.sel.kind == .Subtitle {
		edit_run(a, core.subtitle_set(&a.project, a.ed.sel.id, text, who))
	} else {
		edit_run(a, core.subtitle_add(&a.project, cur.cut, cur.rel, text, who))
	}
	sub_fields_set(a, "", "")
}

// sub_fields_set: the Subtitle sheet's fields (a new JSON object: the
// words are the person's).
sub_fields_set :: proc(a: ^App, text, who: string) {
	Fields :: struct {
		text: string `json:"SUB_TEXT"`,
		who:  string `json:"SUB_WHO"`,
	}
	out, err := json.marshal(Fields{text, who}, allocator = context.temp_allocator)
	if err == nil {
		ui.ui_data_merge(&a.ed.ui, string(out))
	}
	a.ed.dirty = true
}

wait_toggle_run :: proc(a: ^App) {
	if i := core.cut_index_find(&a.project, a.ed.sel.id); a.ed.sel.kind == .Cut && i >= 0 {
		edit_run(a, core.cut_wait_set(&a.project, i, !a.project.cuts[i].wait))
	}
}

// layer_show_run: the Show switch on a row of the Layers sheet.
layer_show_run :: proc(a: ^App, at: string) {
	n := len(a.project.layers) - 1 - at_index(at)
	if n >= 0 && n < len(a.project.layers) {
		l := a.project.layers[n]
		edit_run(a, core.layer_hidden_set(&a.project, l.id, !l.hidden))
	}
}

// key_target_get: the selection's key target (camera or a layer).
key_target_get :: proc(a: ^App) -> (core.Id, bool) {
	#partial switch a.ed.sel.kind {
	case .Camera:
		return core.CAMERA, true
	case .Layer:
		return a.ed.sel.id, true
	}
	return 0, false
}

key_toggle_run :: proc(a: ^App, cur: Cursor) {
	target, ok := key_target_get(a)
	if ok && cur.ok {
		edit_run(a, core.key_toggle(&a.project, cur.cut, target, cur.rel))
	}
}

// key_here_get: the selection has a key at the playhead (the ◆ lights).
key_here_get :: proc(a: ^App) -> bool {
	target, ok := key_target_get(a)
	cur := cursor_get(a)
	if !ok || !cur.ok {
		return false
	}
	for prop in core.target_props_get(target) {
		if core.key_at_find(&a.project, {cur.cut, target, prop}, cur.rel) >= 0 {
			return true
		}
	}
	return false
}

delete_run :: proc(a: ^App) {
	p, id := &a.project, a.ed.sel.id
	#partial switch a.ed.sel.kind {
	case .Cut:
		if i := core.cut_index_find(p, id); i >= 0 {
			edit_run(a, core.cut_delete(p, i))
		}
	case .Layer:
		edit_run(a, core.layer_delete(p, id))
	case .Subtitle:
		if i := core.table_index_find(p.subtitles[:], id); i >= 0 {
			edit_run(a, core.record_delete(p.subtitles[i]))
		}
	case .Sound:
		if i := core.table_index_find(p.sounds[:], id); i >= 0 {
			edit_run(a, core.record_delete(p.sounds[i]))
		}
	case .Key:
		edit_run(a, core.records_delete(core.key_group_list(p, id, context.temp_allocator)))
	}
	a.ed.sel = {}
}

// nudge_run: the selected subtitle, sound or key one frame earlier or
// later; a cut one place.
nudge_run :: proc(a: ^App, by: int) {
	p := &a.project
	#partial switch a.ed.sel.kind {
	case .Key:
		edit_run(a, core.key_group_move(p, a.ed.sel.id, by))
	case .Cut:
		if i := core.cut_index_find(p, a.ed.sel.id); i >= 0 && i + by >= 0 && i + by < len(p.cuts) {
			edit_run(a, core.cut_move(p, i, i + by))
		}
	case .Subtitle:
		if i := core.table_index_find(p.subtitles[:], a.ed.sel.id); i >= 0 {
			s := p.subtitles[i]
			step := max(by, -s.rel_in)
			s.rel_in, s.rel_out = s.rel_in + step, s.rel_out + step
			edit_run(a, core.record_set(s))
		}
	case .Sound:
		if i := core.table_index_find(p.sounds[:], a.ed.sel.id); i >= 0 {
			s := p.sounds[i]
			s.rel = max(s.rel + by, 0)
			edit_run(a, core.record_set(s))
		}
	}
}
