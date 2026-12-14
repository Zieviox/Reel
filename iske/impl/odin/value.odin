package iske

import "core:fmt"
import "core:strconv"
import "core:strings"

// Value is plain JSON data, with objects that keep their key order (as in
// JavaScript), for the app's data and for the view tree. nil is null.
Value :: union {
	bool,
	f64,
	string,
	List,
	Obj,
}

List :: distinct [dynamic]Value

Obj :: struct {
	keys: [dynamic]string,
	vals: [dynamic]Value,
}

// Step is one step of a data path: a field name or a list index.
Step :: union {
	string,
	int,
}

obj_make :: proc(n := 8) -> Obj {
	return Obj{make([dynamic]string, 0, n), make([dynamic]Value, 0, n)}
}

// obj_set sets a field; a new field goes at the end (JavaScript order).
obj_set :: proc(o: ^Obj, key: string, v: Value) {
	for k, i in o.keys {
		if k == key {
			o.vals[i] = v
			return
		}
	}
	append(&o.keys, key)
	append(&o.vals, v)
}

obj_get :: proc(o: Obj, key: string) -> (Value, bool) {
	for k, i in o.keys {
		if k == key {
			return o.vals[i], true
		}
	}
	return nil, false
}

obj_has :: proc(o: Obj, key: string) -> bool {
	_, ok := obj_get(o, key)
	return ok
}

obj_delete :: proc(o: ^Obj, key: string) {
	for k, i in o.keys {
		if k == key {
			ordered_remove(&o.keys, i)
			ordered_remove(&o.vals, i)
			return
		}
	}
}

// obj_copy: a shallow copy (the "...spread" of JavaScript).
obj_copy :: proc(o: Obj) -> Obj {
	out := obj_make(len(o.keys) + 4)
	append(&out.keys, ..o.keys[:])
	append(&out.vals, ..o.vals[:])
	return out
}

// obj builds an object from key, value pairs: obj("t", "row", "k", key).
obj :: proc(pairs: ..any) -> Value {
	o := obj_make(len(pairs) / 2 + 4)
	for i := 0; i + 1 < len(pairs); i += 2 {
		obj_set(&o, pairs[i].(string), value_of(pairs[i + 1]))
	}
	return o
}

// value_of turns an Odin value into a Value (int becomes f64).
value_of :: proc(x: any) -> Value {
	switch v in x {
	case Value:
		return v
	case bool:
		return v
	case int:
		return f64(v)
	case f64:
		return v
	case string:
		return v
	case Obj:
		return v
	case List:
		return v
	}
	return nil
}

// walk follows a path into the data; found is false where JavaScript has
// undefined.
walk :: proc(root: Value, path: []Step) -> (v: Value, found: bool) {
	v, found = root, true
	for s in path {
		if !found || v == nil {
			return nil, false
		}
		v, found = step_get(v, s)
	}
	return
}

step_get :: proc(v: Value, s: Step) -> (Value, bool) {
	#partial switch x in v {
	case Obj:
		return obj_get(x, step_string(s))
	case List:
		i, ok := step_index(s)
		if ok && i >= 0 && i < len(x) {
			return x[i], true
		}
	case string:
		if step_string(s) == "length" {
			return f64(rune_count(x)), true
		}
	}
	return nil, false
}

step_string :: proc(s: Step) -> string {
	switch x in s {
	case string:
		return x
	case int:
		return fmt.tprint(x)
	}
	return ""
}

step_index :: proc(s: Step) -> (int, bool) {
	switch x in s {
	case int:
		return x, true
	case string:
		return strconv.parse_int(x)
	}
	return 0, false
}

// set_in writes v at path, making objects on the way (data is changed in
// place; the store owns it).
set_in :: proc(root: ^Value, path: []Step, v: Value) {
	if len(path) == 0 {
		root^ = v
		return
	}
	#partial switch &x in root {
	case List:
		i, _ := step_index(path[0])
		for len(x) <= i {
			append(&x, nil)
		}
		set_in(&x[i], path[1:], v)
		return
	case Obj:
		key := step_string(path[0])
		if !obj_has(x, key) {
			obj_set(&x, strings.clone(key), nil)
		}
		for k, i in x.keys {
			if k == key {
				set_in(&x.vals[i], path[1:], v)
				return
			}
		}
	}
	root^ = obj_make()
	set_in(root, path, v)
}

// value_clone copies a value deeply into the allocator.
value_clone :: proc(v: Value, allocator := context.allocator) -> Value {
	context.allocator = allocator
	switch x in v {
	case bool, f64:
		return x
	case string:
		return strings.clone(x)
	case List:
		out := make(List, len(x))
		for e, i in x {
			out[i] = value_clone(e)
		}
		return out
	case Obj:
		out := obj_make(len(x.keys))
		for k, i in x.keys {
			obj_set(&out, strings.clone(k), value_clone(x.vals[i]))
		}
		return out
	}
	return nil
}

// truthy: JavaScript's !!v (nil, false, 0, "" are false).
truthy :: proc(v: Value) -> bool {
	switch x in v {
	case bool:
		return x
	case f64:
		return x != 0
	case string:
		return x != ""
	case List, Obj:
		return true
	}
	return false
}

// value_string: JavaScript's String(v) for the values layouts show.
value_string :: proc(v: Value) -> string {
	switch x in v {
	case bool:
		return x ? "true" : "false"
	case f64:
		return number_format(x)
	case string:
		return x
	case List:
		parts := make([]string, len(x), context.temp_allocator)
		for e, i in x {
			parts[i] = e == nil ? "" : value_string(e)
		}
		return strings.join(parts, ",", context.temp_allocator)
	case Obj:
		return "[object Object]"
	}
	return "null"
}

number_format :: proc(x: f64) -> string {
	if x == f64(i64(x)) && abs(x) < 1e15 {
		return fmt.tprintf("%d", i64(x))
	}
	return fmt.tprintf("%v", x)
}

// value_equal compares two values; object key order does not count.
value_equal :: proc(a, b: Value) -> bool {
	switch x in a {
	case nil:
		return b == nil
	case bool:
		y, ok := b.(bool)
		return ok && x == y
	case f64:
		y, ok := b.(f64)
		return ok && x == y
	case string:
		y, ok := b.(string)
		return ok && x == y
	case List:
		y, ok := b.(List)
		if !ok || len(x) != len(y) {
			return false
		}
		for e, i in x {
			if !value_equal(e, y[i]) {
				return false
			}
		}
		return true
	case Obj:
		return obj_equal(x, b)
	}
	return false
}

obj_equal :: proc(x: Obj, b: Value) -> bool {
	y, ok := b.(Obj)
	if !ok || len(x.keys) != len(y.keys) {
		return false
	}
	for k, i in x.keys {
		w, found := obj_get(y, k)
		if !found || !value_equal(x.vals[i], w) {
			return false
		}
	}
	return true
}
