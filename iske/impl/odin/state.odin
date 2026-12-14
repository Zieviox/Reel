package iske

import "base:runtime"
import "core:fmt"
import "core:strings"

// State and the reducer (impl/js/src/state.js). Actions and effects are
// plain values. The store owns its state and data: the reducer changes them in
// place and copies into the store's allocator what it keeps.

Follow :: struct {
	n, unseen: int,
	low:       bool,
}

Tip :: struct {
	k:    string,
	rich: bool,
	act:  Value,
	id:   int,
}

State :: struct {
	page:     string,
	stack:    [dynamic]string,
	pops:     [dynamic]string,
	banners:  [dynamic]string,
	toast:    string,
	vals:     map[string]Value,
	open:     map[string]bool,
	sel:      map[string][dynamic]Value,
	sel_mode: map[string]bool,
	order:    map[string][]int,
	tip:      Maybe(Tip),
	tip_mode: bool,
	follow:   map[string]Follow,
	seq:      int,
	full:     string,
}

Store :: struct {
	state: State,
	data:  Value,
	alloc: runtime.Allocator,
}

// Env: controlled = the app keeps where it is; a tap that goes somewhere only
// tells it. busy = the app is working.
Env :: struct {
	dark, controlled, busy: bool,
}

Effects :: [dynamic]Value

store_create :: proc(app: ^App, data: Value) -> Store {
	s := Store {
		data  = data,
		alloc = context.allocator,
	}
	s.state.page = group_first(app)
	return s
}

// act_get, act_str, act_num, act_bool: an action's fields.
act_get :: proc(a: Value, key: string) -> (Value, bool) {
	o, ok := a.(Obj)
	if !ok {
		return nil, false
	}
	return obj_get(o, key)
}

act_str :: proc(a: Value, key: string) -> string {
	v, _ := act_get(a, key)
	s, _ := v.(string)
	return s
}

act_num :: proc(a: Value, key: string) -> f64 {
	v, _ := act_get(a, key)
	return number_get(v)
}

act_bool :: proc(a: Value, key: string) -> bool {
	v, _ := act_get(a, key)
	return truthy(v)
}

// act_path: an action's data path ("path" or "at"), or nil.
act_path :: proc(a: Value, key: string) -> []Step {
	v, _ := act_get(a, key)
	l, ok := v.(List)
	if !ok {
		return nil
	}
	out := make([]Step, len(l))
	for x, i in l {
		switch y in x {
		case f64:
			out[i] = int(y)
		case string:
			out[i] = y
		case bool, List, Obj:
		}
	}
	return out
}

log_build :: proc(text: string) -> Value {
	return obj("type", "log", "text", text)
}

// keep: a copy of s in the store's allocator.
keep :: proc(store: ^Store, s: string) -> string {
	return strings.clone(s, store.alloc)
}

list_has :: proc(list: [dynamic]string, s: string) -> bool {
	for x in list {
		if x == s {
			return true
		}
	}
	return false
}

list_drop :: proc(list: ^[dynamic]string, s: string) {
	for i := len(list) - 1; i >= 0; i -= 1 {
		if list[i] == s {
			ordered_remove(list, i)
		}
	}
}

reduce :: proc(app: ^App, store: ^Store, a: Value, env: Env, fx: ^Effects) {
	switch t := act_str(a, "t"); t {
	case "go":
		go_act(app, store, a, env, fx)
	case "back":
		back_act(app, store, a, env, fx)
	case "nav":
		nav_act(app, store, a)
	case "closeNote":
		note_close(store, act_str(a, "p"), act_num(a, "id"))
	case "set", "pick":
		val_set(store, a)
	case "chip":
		chip_act(store, a)
	case "move":
		move_act(app, store, a, env)
	case "sel", "select", "selMode":
		sel_act(store, a, t == "selMode")
	case "tip", "hideTip", "tipMode":
		tip_act(store, a, t, fx)
	case "key":
		key_act(app, store, a, env, fx)
	case "scroll", "jump":
		follow_act(store, a, t == "jump", fx)
	case:
		reduce_plain(store, a, t, fx)
	}
}

// reduce_plain: the actions that only change one field or only tell the app.
reduce_plain :: proc(store: ^Store, a: Value, t: string, fx: ^Effects) {
	s := &store.state
	switch t {
	case "run":
		run_act(a, fx)
	case "press":
		append(fx, log_build(fmt.aprintf("pressed \"%s\"", act_str(a, "label"))))
	case "open":
		s.open[keep(store, act_str(a, "k"))] = !act_bool(a, "was")
	case "full":
		s.full = keep(store, act_str(a, "k"))
	case "copy":
		v, _ := act_get(a, "text")
		append(fx, obj("type", "copy", "text", "" if v == nil else value_string(v)))
	case "data":
		v, _ := act_get(a, "data")
		store.data = value_clone(v, store.alloc)
	case "init":
	case:
		append(fx, log_build(fmt.aprintf("unknown action \"%s\"", t)))
	}
}

run_act :: proc(a: Value, fx: ^Effects) {
	e := obj_make()
	obj_set(&e, "type", "run")
	obj_set(&e, "fn", act_str(a, "fn"))
	if label, ok := act_get(a, "label"); ok {
		obj_set(&e, "label", label)
	}
	if at, ok := act_get(a, "at"); ok && at != nil {
		obj_set(&e, "at", at)
	}
	append(fx, e)
	append(fx, log_build(fmt.aprintf("ran %s()", act_str(a, "fn"))))
}
