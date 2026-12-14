package iske

import "core:strings"

// Values, chips, moves, selection, tooltips, keys and following a list's end
// (impl/js/src/state.js).

// val_write: a value into the line's own state, and into the data when it
// writes there.
val_write :: proc(store: ^Store, a: Value, v: Value) {
	context.allocator = store.alloc
	s := &store.state
	s.vals[keep(store, act_str(a, "k"))] = value_clone(v)
	if close := act_str(a, "close"); close != "" {
		s.open[keep(store, close)] = false
	}
	if path := act_path(a, "path"); path != nil {
		set_in(&store.data, path, value_clone(v))
	}
}

val_set :: proc(store: ^Store, a: Value) {
	v, _ := act_get(a, "value")
	val_write(store, a, v)
}

// chips_get: a chip list's value as a list ([].concat(v || [])).
chips_get :: proc(v: Value) -> List {
	out := make(List, context.temp_allocator)
	if l, ok := v.(List); ok {
		append(&out, ..l[:])
	} else if truthy(v) {
		append(&out, v)
	}
	return out
}

chip_act :: proc(store: ^Store, a: Value) {
	path := act_path(a, "path")
	cur: Value
	if path != nil {
		cur, _ = walk(store.data, path)
	} else {
		cur = store.state.vals[act_str(a, "k")]
	}
	label, _ := act_get(a, "label")
	next := make(List, context.temp_allocator)
	had := false
	for x in chips_get(cur) {
		if value_equal(x, label) {
			had = true
		} else {
			append(&next, x)
		}
	}
	if !had {
		append(&next, label)
	}
	val_write(store, a, next)
}

// moved: a copy of list with the item at a moved to b.
moved :: proc(list: []$T, a, b: int) -> [dynamic]T {
	out := make([dynamic]T, 0, len(list))
	append(&out, ..list)
	x := out[a]
	ordered_remove(&out, a)
	inject_at(&out, b, x)
	return out
}

// move_act: a row within its list (drag, or Move up / Move down). Data lists
// move their items.
move_act :: proc(app: ^App, store: ^Store, a: Value, env: Env) {
	v := view(app, store, env)
	L, ok := v.out.lists[act_str(a, "k")]
	pos, to := int(act_num(a, "pos")), int(act_num(a, "to"))
	if !ok || to < 0 || to >= len(L.order) || pos == to || pos < 0 || pos >= len(L.order) {
		return
	}
	context.allocator = store.alloc
	if L.path != nil {
		items, _ := walk(store.data, L.path)
		set_in(&store.data, path_keep(L.path), List(moved(items.(List)[:], pos, to)))
		return
	}
	store.state.order[keep(store, act_str(a, "k"))] = moved(L.order, pos, to)[:]
}

// path_keep: a copy of a path in the current allocator.
path_keep :: proc(path: []Step) -> []Step {
	out := make([]Step, len(path))
	for s, i in path {
		switch x in s {
		case string:
			out[i] = strings.clone(x)
		case int:
			out[i] = x
		}
	}
	return out
}

sel_act :: proc(store: ^Store, a: Value, mode: bool) {
	context.allocator = store.alloc
	s := &store.state
	k := keep(store, act_str(a, "k"))
	if mode {
		s.sel_mode[k] = !s.sel_mode[k]
		s.sel[k] = make([dynamic]Value)
		return
	}
	id, _ := act_get(a, "id")
	cur := &s.sel[k]
	for x, i in cur {
		if value_equal(x, id) {
			ordered_remove(cur, i)
			return
		}
	}
	append(cur, value_clone(id))
}

tip_act :: proc(store: ^Store, a: Value, t: string, fx: ^Effects) {
	s := &store.state
	switch t {
	case "tipMode":
		s.tip_mode = act_bool(a, "on")
		s.tip = nil
	case "hideTip":
		id := int(act_num(a, "id"))
		if tip, ok := s.tip.?; id == 0 || (ok && tip.id == id) {
			s.tip = nil
		}
	case "tip":
		s.seq += 1
		if ms := act_num(a, "ms"); ms != 0 {
			append(fx, obj("type", "timer", "ms", ms, "action", obj("t", "hideTip", "id", s.seq)))
		}
		act, _ := act_get(a, "act")
		s.tip = Tip{keep(store, act_str(a, "k")), act_bool(a, "rich"), value_clone(act, store.alloc), s.seq}
	}
}

// key_act: Esc closes the top pop-up; any other combo runs its U line.
key_act :: proc(app: ^App, store: ^Store, a: Value, env: Env, fx: ^Effects) {
	combo := act_str(a, "combo")
	if combo == "escape" && (len(store.state.pops) > 0 || env.controlled) {
		back_act(app, store, a, env, fx)
		return
	}
	for k in view(app, store, env).out.keys {
		if k.combo == combo {
			reduce(app, store, k.act, env, fx)
			return
		}
	}
}

// follow_act: scroll reports whether a following list is at its end; jump
// goes to the first new row, else to the very end.
follow_act :: proc(store: ^Store, a: Value, jump: bool, fx: ^Effects) {
	s := &store.state
	k := act_str(a, "k")
	f := s.follow[k]
	if !jump {
		f.low = act_bool(a, "low")
		f.unseen = 0 if f.low else f.unseen
	} else if f.unseen > 0 {
		append(fx, obj("type", "scroll", "k", k, "row", f.n - f.unseen))
	} else {
		append(fx, obj("type", "scroll", "k", k, "to", "end", "smooth", true))
	}
	if jump {
		f.unseen = 0
	}
	s.follow[keep(store, k)] = f
}
