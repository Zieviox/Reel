// Package ui is Reel's one way to Iske and Clay. It runs the Iske app on
// Reel's data, lays the view out with Iske's Clay wrapper, and draws it with
// Reel's platform and text wrappers. Nothing else in Reel imports Iske or
// Clay, and no Iske or Clay type leaves this package.
package ui

import "core:mem/virtual"
import "core:os"
import "core:path/filepath"
import ic "../iske/wrappers/odin/clay"
import iske "../iske/impl/odin"
import pf "../platform"
import tx "../text"

// Custom: a custom element (~name) for the app to draw in box, or a
// picture (name "", picture: its address).
Custom :: struct {
	name, key: string,
	picture:   string,
	box:       pf.Rect,
	clip:      pf.Rect, // the UI's clip here ({} = none): draw inside it
}

// Command: a function of the app that a tap runs (Iske "run" effect).
Command :: struct {
	fn: string,
	at: string, // the data item it runs on, if any
}

Ui :: struct {
	plat:        ^pf.Platform,
	text:        ^tx.Text,
	app:         ^iske.App,
	store:       iske.Store,
	clay:        ^ic.Ui,
	icons:       map[string]string, // Material Symbol name: its character
	arena:       virtual.Arena, // the app, its data and the icons
	scratch:     virtual.Arena, // this frame's tree, draws and actions
	datas:       [2]virtual.Arena, // the app's data (see data.odin)
	data_at:     int,
	dark:        bool,
	commands:    [dynamic]Command, // since the last frame (scratch)
	touches:     [dynamic]Touch, // input on custom elements since the last frame (scratch)
	press:       Press,
	custom_draw: proc(data: rawptr, c: Custom),
	custom_data: rawptr,
	seen:        ^[dynamic]Seen, // when set, each text drawn (checks and tools)
}

// Seen: a text as drawn: its box in px, size and weight, colour.
Seen :: struct {
	text:   string,
	box:    pf.Rect,
	size:   f32,
	weight: int,
	icon:   bool,
	color:  [4]u8,
}

// ui_open reads the layout and style, parses the data (JSON) and gets ready
// to draw. customs: the custom elements the app draws.
ui_open :: proc(u: ^Ui, plat: ^pf.Platform, text: ^tx.Text, layout, style, data: string, fonts: string, customs: []string) -> bool {
	u.plat, u.text = plat, text
	_ = virtual.arena_init_growing(&u.arena)
	_ = virtual.arena_init_growing(&u.scratch)
	_ = virtual.arena_init_growing(&u.datas[0])
	_ = virtual.arena_init_growing(&u.datas[1])
	context.allocator = virtual.arena_allocator(&u.arena)
	value, ok := iske.json_parse(data)
	u.app = iske.app_create(layout, style)
	u.store = iske.store_create(u.app, value)
	path, _ := filepath.join({fonts, "icons.codepoints"})
	u.icons = icons_load(path)
	host := ic.Host{measure = text_measure_on, data = u, dp = 1, customs = customs}
	u.clay = ic.ui_create(u.app, host)
	u.commands = make([dynamic]Command, virtual.arena_allocator(&u.scratch))
	u.touches = make([dynamic]Touch, virtual.arena_allocator(&u.scratch))
	return ok && len(u.icons) > 0
}

ui_close :: proc(u: ^Ui) {
	ic.ui_destroy(u.clay)
	virtual.arena_destroy(&u.scratch)
	virtual.arena_destroy(&u.datas[0])
	virtual.arena_destroy(&u.datas[1])
	virtual.arena_destroy(&u.arena)
	u^ = {}
}

// ui_warnings_get: the layout's and style's warnings (lines Iske skipped).
ui_warnings_get :: proc(u: ^Ui) -> []string {
	return u.app.warnings[:]
}

// ui_frame lays out and draws the UI at w x h px (dp px per dp). Custom
// elements are drawn in their place through custom_draw. Commands and
// touches from the last frame's events are gone after this call.
ui_frame :: proc(u: ^Ui, w, h, dp, dt: f32) {
	virtual.arena_free_all(&u.scratch)
	scratch := virtual.arena_allocator(&u.scratch)
	u.commands = make([dynamic]Command, scratch)
	u.touches = make([dynamic]Touch, scratch)
	action_run(u, ic.pointer_tick(u.clay, ms_get())) // a press held long enough
	pf.text_input_set(u.plat, ic.focus_get(u.clay) != "")
	u.clay.host.dp, u.clay.host.dark = dp, u.dark
	v := iske.view(u.app, &u.store, {dark = u.dark}, scratch)
	draws := ic.frame_build(u.clay, v.root, w, h, dt, scratch)
	draws_draw(u, draws)
}

// ui_actions_run runs actions given as a JSON list (tests and screenshots).
ui_actions_run :: proc(u: ^Ui, actions: string) {
	list, _ := iske.json_parse(actions)
	items, _ := list.(iske.List)
	for a in items {
		action_run(u, a)
	}
}

// action_run gives an action to Iske and keeps the commands it runs.
action_run :: proc(u: ^Ui, a: iske.Value) {
	if a == nil {
		return
	}
	scratch := virtual.arena_allocator(&u.scratch)
	effects := iske.act(u.app, &u.store, a, {dark = u.dark}, scratch)
	for e in effects {
		if iske.act_str(e, "type") != "run" {
			continue
		}
		at, _ := iske.act_get(e, "at")
		append(&u.commands, Command{iske.act_str(e, "fn"), iske.value_string(at) if at != nil else ""})
	}
}

// file_read: a whole text file, or "" (tests and tools).
file_read :: proc(path: string) -> string {
	data, err := os.read_entire_file(path, context.allocator)
	return string(data) if err == nil else ""
}
