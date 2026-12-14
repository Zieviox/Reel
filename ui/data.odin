package ui

import "core:mem/virtual"
import iske "../iske/impl/odin"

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
