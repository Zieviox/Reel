package ui

import "core:mem/virtual"
import ic "../iske/wrappers/odin/clay"
import iske "../iske/impl/odin"
import pf "../platform"

// The app's data for the layout lives in one of two arenas: each
// ui_data_set builds the new data in the free one and frees the old one,
// so the memory stays at most two copies.

// ui_data_set gives the layout new data (a JSON object). The keys in keep
// are the UI's own (fields the person types in): their values stay.
ui_data_set :: proc(u: ^Ui, json: string, keep: []string) {
	next := &u.datas[1 - u.data_at]
	virtual.arena_free_all(next)
	context.allocator = virtual.arena_allocator(next)
	v, _ := iske.json_parse(json)
	o, ok := v.(iske.Obj)
	if !ok {
		return
	}
	for k in keep {
		if old, has := iske.obj_get(u.store.data.(iske.Obj) or_else {}, k); has {
			iske.obj_set(&o, k, iske.value_clone(old))
		}
	}
	u.store.data = o
	u.data_at = 1 - u.data_at
}

// ui_text_get: a text the person typed (a field bound with ::), or "".
ui_text_get :: proc(u: ^Ui, key: string) -> string {
	v, _ := iske.obj_get(u.store.data.(iske.Obj) or_else {}, key)
	return iske.value_string(v) if v != nil else ""
}

// ui_bool_get: a switch the person set (bound with ::).
ui_bool_get :: proc(u: ^Ui, key: string) -> bool {
	v, _ := iske.obj_get(u.store.data.(iske.Obj) or_else {}, key)
	return iske.truthy(v)
}

// ui_colour_get: a colour role of the style (M3 names: "surface",
// "primary", "outline-variant" ...) in the current light or dark scheme,
// so custom elements match the rest of the UI.
ui_colour_get :: proc(u: ^Ui, role: string, alpha: f32 = 1) -> pf.Color {
	c := ic.colour_get(u.clay, role, alpha)
	return {c[0] / 255, c[1] / 255, c[2] / 255, c[3] / 255}
}

// ui_data_merge sets some keys of the layout's data (a JSON object),
// keeping every other key.
ui_data_merge :: proc(u: ^Ui, json: string) {
	next := &u.datas[1 - u.data_at]
	virtual.arena_free_all(next)
	context.allocator = virtual.arena_allocator(next)
	add, _ := iske.json_parse(json)
	n, ok := add.(iske.Obj)
	if !ok {
		return
	}
	o := iske.obj_make()
	if old, has := u.store.data.(iske.Obj); has {
		o = iske.value_clone(old).(iske.Obj)
	}
	for k, i in n.keys {
		iske.obj_set(&o, k, n.vals[i])
	}
	u.store.data = o
	u.data_at = 1 - u.data_at
}
