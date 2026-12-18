package app

import "core:encoding/json"
import "core:path/filepath"
import "core:strings"
import core "../core"
import ui "../ui"

// The editor: Reel's Iske layout (assets/ui/editor.layout) with the Stage,
// Timeline and Board drawn by the app. design/0-ux-plan.md sections 2-10.

Sel_Kind :: enum u8 {
	None,
	Camera,
	Layer,
	Cut,
	Subtitle,
	Sound,
	Key, // a key group: one diamond on the Timeline
}

Selection :: struct {
	kind: Sel_Kind,
	id:   core.Id,
}

Editor :: struct {
	ui:    ui.Ui,
	on:    bool, // the editor shows (off: the player, for Preview)
	sel:   Selection,
	board: bool, // the Board shows instead of the Timeline
	dirty: bool, // the layout's data needs a rebuild
	view:     Timeline_View,
	gesture:  Gesture,
	grab:     Grab,
	place_at: Place_At,
	pick:     Pick, // what the open dialog is for
	export_note: string, // the Export sheet's last result (heap)
	exported:    bool, // a file is in the export folder
	board_top:  f32, // the Board scrolled up by this (px)
	board_base: f32, // board_top when the drag started
	added:    [dynamic]core.Id, // pictures just added (the Add pictures dialog places them)
}

// UI_KEEP: the layout's own data (what the person types or sets there).
UI_KEEP := []string{"SUB_TEXT", "SUB_WHO", "DARK", "PL_NAME", "PL_X", "PL_Y", "PL_SIZE", "PL_ROLL"}
CUSTOMS := []string{"stage", "timeline", "board"}

editor_open :: proc(a: ^App, fonts: string) -> bool {
	assets := filepath.dir(fonts)
	path := proc(dir, name: string) -> string {
		p, _ := filepath.join({dir, "ui", name}, context.temp_allocator)
		return p
	}
	layout := ui.file_read(path(assets, "editor.layout"))
	style := ui.file_read(path(assets, "reel.style"))
	if !ui.ui_open(&a.ed.ui, &a.plat, &a.text, layout, style, `{"DARK": true}`, fonts, CUSTOMS) {
		return false
	}
	a.ed.ui.custom_draw, a.ed.ui.custom_data = custom_draw, a
	a.ed.on, a.ed.dirty = true, true
	a.ed.view = timeline_view_create()
	missing_sheet_open(a)
	return true
}

Data_Row :: struct {
	name: string `json:"NAME"`,
	pic:  string `json:"PIC"`,
	file: string `json:"FILE"`,
	lit:   bool `json:"LIT"`,
	shown: bool `json:"SHOWN"`,
}

// View_Data: what the layout reads (Iske data is in CAPS).
View_Data :: struct {
	title:     string `json:"TITLE"`,
	playing:   bool `json:"PLAYING"`,
	board:     bool `json:"BOARD"`,
	undo:      bool `json:"UNDO"`,
	redo:      bool `json:"REDO"`,
	sel_none:  bool `json:"SEL_NONE"`,
	sel_layer: bool `json:"SEL_LAYER"`,
	sel_cam:   bool `json:"SEL_CAM"`,
	sel_cut:   bool `json:"SEL_CUT"`,
	sel_keys:  bool `json:"SEL_KEYS"`,
	sel_sub:   bool `json:"SEL_SUB"`,
	sel_sound: bool `json:"SEL_SOUND"`,
	sel_pics:  bool `json:"SEL_PICS"`,
	sel_moves: bool `json:"SEL_MOVES"`,
	sel_key:   bool `json:"SEL_KEY"`,
	sel_del:   bool `json:"SEL_DEL"`,
	cut_wait:  bool `json:"CUT_WAIT"`,
	sel_name:  string `json:"SEL_NAME"`,
	key_here:  bool `json:"KEY_HERE"`,
	media:     []Data_Row `json:"MEDIA"`,
	layers:    []Data_Row `json:"LAYERS"`,
	eases:     []Data_Row `json:"EASES"`,
	missing:   []Data_Row `json:"MISSING"`,
	add_text:  string `json:"ADD_TEXT"`,
	unused:    string `json:"UNUSED_TEXT"`,
	export:    string `json:"EXPORT_TEXT"`,
	exported:  bool `json:"EXPORTED"`,
	video_off: bool `json:"VIDEO_OFF"`,
}

// editor_data_push gives the layout the project's state, when it changed.
editor_data_push :: proc(a: ^App) {
	if !a.ed.dirty {
		return
	}
	a.ed.dirty = false
	d := View_Data {
		title    = filepath.base(a.dir),
		playing  = a.play.playing,
		board    = a.ed.board,
		undo     = len(a.history.undo) > 0,
		redo     = len(a.history.redo) > 0,
		media    = media_rows_build(a),
		layers   = layer_rows_build(a),
		eases    = ease_rows_build(a),
		missing  = missing_rows_build(a),
		key_here = key_here_get(a),
		add_text = added_text_get(a),
		unused   = unused_text_get(a),
		export   = a.ed.export_note,
		exported = a.ed.exported,
		video_off = true,
	}
	selection_data_set(a, &d)
	out, err := json.marshal(d, allocator = context.temp_allocator)
	if err == nil {
		ui.ui_data_set(&a.ed.ui, string(out), UI_KEEP)
	}
}

selection_data_set :: proc(a: ^App, d: ^View_Data) {
	s := a.ed.sel
	d.sel_none = s.kind == .None
	d.sel_layer = s.kind == .Layer
	d.sel_cam = s.kind == .Camera
	d.sel_cut = s.kind == .Cut
	d.sel_keys = s.kind == .Camera || s.kind == .Layer
	d.sel_sub = s.kind == .Subtitle
	d.sel_sound = s.kind == .Sound
	d.sel_key = s.kind == .Key
	d.sel_pics = d.sel_none || d.sel_keys
	d.sel_moves = d.sel_cut || d.sel_sub || d.sel_sound || d.sel_key
	d.sel_del = !d.sel_none && !d.sel_cam
	if i := core.cut_index_find(&a.project, s.id); s.kind == .Cut && i >= 0 {
		d.cut_wait = a.project.cuts[i].wait
	}
	#partial switch s.kind { // camera and layer: the Stage chip names them
	case .Cut:
		d.sel_name = "Cut"
	case .Subtitle:
		d.sel_name = "Subtitle"
	case .Sound:
		d.sel_name = "Sound"
	case .Key:
		d.sel_name = "Key"
	}
}

layer_name_get :: proc(a: ^App, id: core.Id) -> string {
	if i := core.table_index_find(a.project.layers[:], id); i >= 0 {
		return a.project.layers[i].name
	}
	return ""
}

// picture_address: how the layout names a library picture (drawn by
// custom_draw).
picture_address :: proc(m: core.Media) -> string {
	return strings.concatenate({"file:", m.path}, context.temp_allocator)
}

media_rows_build :: proc(a: ^App) -> []Data_Row {
	rows := make([dynamic]Data_Row, context.temp_allocator)
	shown := shown_image_get(a)
	for m in a.project.media {
		if m.kind == .Image {
			append(&rows, Data_Row{name = m.name, pic = picture_address(m), file = m.path, lit = m.id == shown})
		}
	}
	return rows[:]
}

layer_rows_build :: proc(a: ^App) -> []Data_Row {
	rows := make([dynamic]Data_Row, context.temp_allocator)
	#reverse for l in a.project.layers { // top layer first
		lit := a.ed.sel.kind == .Layer && a.ed.sel.id == l.id
		append(&rows, Data_Row{name = l.name, lit = lit, shown = !l.hidden})
	}
	return rows[:]
}

missing_rows_build :: proc(a: ^App) -> []Data_Row {
	rows := make([dynamic]Data_Row, context.temp_allocator)
	for m in a.project.media {
		if m.stamp == 0 {
			append(&rows, Data_Row{name = m.name, file = m.path})
		}
	}
	return rows[:]
}

// EASE_NAMES: the ease presets in plain words (M3 motion: standard and
// emphasized easing).
EASE_NAMES := [core.Ease]string {
	.Ease_In_Out      = "Smooth",
	.Linear           = "Even speed",
	.Hold             = "Hold, then jump",
	.Ease_In          = "Slow start",
	.Ease_Out         = "Slow end",
	.Standard         = "Standard",
	.Standard_Accel   = "Standard, speed up",
	.Standard_Decel   = "Standard, slow down",
	.Emphasized_Accel = "Strong, speed up",
	.Emphasized_Decel = "Strong, slow down",
}

ease_rows_build :: proc(a: ^App) -> []Data_Row {
	group := core.key_group_list(&a.project, a.ed.sel.id, context.temp_allocator)
	if a.ed.sel.kind != .Key || len(group) == 0 {
		return nil
	}
	rows := make([]Data_Row, len(core.Ease), context.temp_allocator)
	for e in core.Ease {
		rows[int(e)] = {name = EASE_NAMES[e], lit = group[0].ease == e}
	}
	return rows
}
