package iske

import "core:math"

// Toggles, fields, text boxes and folding groups (impl/js/src/rows.js).

// FORM_LINES: a plain "t" is an M3 filled multi-line text field that grows
// with the text up to 8 lines, then scrolls.
FORM_LINES :: 8

FIELD_INPUTS := [][2]string{{"t", "text"}, {"dt", "date"}, {"s", "range"}}

// Model: where a control's value lives.
//   no @     its own state         x @ON    shows ON, read only
//   x : @ON  starts from ON, writes into it      x :: @ON shows ON and writes
// In a pick-one list (L -- c) each row is a radio for the list's value.
Model :: struct {
	value:     Value,
	read_only: Maybe(bool), // nil in a pick-one list
	change:    Value,
}

ref_path_value :: proc(r: Maybe(Ref)) -> Value {
	x, ok := r.?
	return path_value(x.path) if ok && !x.is_value else nil
}

value_model :: proc(n: ^Node, cx: Cx, label: string) -> Model {
	if p, ok := cx.pick.?; ok {
		return pick_model(p, cx, label)
	}
	r := data_ref_get(n, cx)
	k := key_build(n, cx)
	mode := "both" if n.dir == "::" else "write" if n.dir == ":" else "read" if r != nil else "local"
	value: Value
	if v, has := cx.state.vals[k]; r == nil || mode == "write" {
		value = v if has else ref_value(r, cx)
	} else {
		value = ref_value(r, cx)
	}
	path := ref_path_value(r) if mode == "write" || mode == "both" else nil
	return {value, mode == "read", obj("t", "set", "k", k, "path", path)}
}

pick_model :: proc(p: Pick, cx: Cx, label: string) -> Model {
	cur := ref_value(p.ref, cx) if p.ref != nil && p.dir != ":" else cx.state.vals[p.k]
	path := ref_path_value(p.ref) if p.dir != "" else nil
	s, is_s := cur.(string)
	return {is_s && s == label, nil, obj("t", "pick", "k", p.k, "path", path, "value", label)}
}

ref_value :: proc(r: Maybe(Ref), cx: Cx) -> Value {
	v, _ := ref_get(r, cx.data)
	return v
}

toggle_render :: proc(n: ^Node, cx: Cx, model: Model) -> Obj {
	fn := fn_name(n)
	tap := cx.pick == nil && (n.nav != nil || fn != "")
	row := shell_build(n, cx, "item" if tap else "label")
	on := obj_sub(row, "on")
	if tap {
		obj_set(&on, "tap", tap_build(n, obj_str(row, "label"), fn, at_get(cx)))
	}
	if cx.pick != nil {
		obj_set(&row, "radio", obj("on", truthy(model.value)))
		obj_set(&on, "tap", model.change)
		obj_set(&row, "on", on)
		return row
	}
	obj_set(&row, "on", on)
	// A read-only toggle with a tap (x @ON @fn): the switch is live and runs
	// the tap; the function makes the change.
	read_only := model.read_only.? or_else false
	if tap && read_only {
		tap_act, _ := obj_get(on, "tap")
		obj_set(&row, "toggle", obj("on", truthy(model.value), "readOnly", false, "change", nil, "tap", tap_act))
	} else {
		obj_set(&row, "toggle", obj("on", truthy(model.value), "readOnly", read_only, "change", model.change))
	}
	return row
}

// ticks_count: tick marks under a stepped slider (M3 discrete slider), when
// there are few enough.
ticks_count :: proc(r: [2]f64, step: f64) -> int {
	count := int(math.floor((r[1] - r[0]) / step)) + 1
	return count if count <= 21 else 0
}

field_render :: proc(n: ^Node, cx: Cx, input: string, model: Model) -> Obj {
	r, has_range, step := range_get(n, input)
	value := model.value
	if value == nil {
		value = r[0] if input == "s" else ""
	}
	f := obj("t", "field", "k", key_build(n, cx)).(Obj)
	if kind, ok := pair_find(FIELD_INPUTS, input); ok {
		obj_set(&f, "input", kind)
	}
	obj_set(&f, "label", label_get(n, cx))
	obj_set(&f, "value", value)
	model_read_only_set(&f, model)
	obj_set(&f, "range", List_of(r[0], r[1]) if has_range else nil)
	obj_set(&f, "step", step)
	ticks := ticks_count(r, step.(f64)) if input == "s" && step != nil else 0
	obj_set(&f, "ticks", f64(ticks))
	obj_set(&f, "subs", subs_build(n, cx))
	obj_set(&f, "help", help_get(n, cx))
	change := model.change
	if input == "s" {
		c := obj_copy(change.(Obj))
		obj_set(&c, "number", true)
		change = c
	}
	obj_set(&f, "change", change)
	return f
}

// range_get: a slider's range (0..100 by default) and its step ("-- st2").
range_get :: proc(n: ^Node, input: string) -> (r: [2]f64, has_range: bool, step: Value) {
	r, has_range = n.range.?
	if !has_range && input == "s" {
		r, has_range = {0, 100}, true
	}
	if st, has_st := mod_find(n, "st"); has_st {
		step = st.num if st.num != 0 else 1
	}
	return
}

model_read_only_set :: proc(f: ^Obj, model: Model) {
	if ro, ok := model.read_only.?; ok {
		obj_set(f, "readOnly", ro)
	}
}

// text_box_render: "t -- ml" grows with the text up to "ml N" lines (bare
// "ml" fills the free height); "t -- sr" is an M3 search bar; a plain "t" is
// an M3 filled multi-line field whose ⤢ opens it full screen.
text_box_render :: proc(n: ^Node, cx: Cx, model: Model, variant: string) -> Obj {
	ml, _ := mod_find(n, "ml")
	form := variant == "form"
	grow := variant == "grow"
	lines: Value = FORM_LINES if form else ((ml.num if ml.num != 0 else nil) if grow else 1)
	labelled := form || (grow && mod_has(n, "fl"))
	label := label_get(n, cx)
	k := key_build(n, cx)
	f := obj("t", "field", "k", k, "input", "text", "variant", "grow" if form else variant, "maxLines", lines).(Obj)
	if grow && ml.num == 0 {
		obj_set(&f, "fill", true)
	}
	if form {
		obj_set(&f, "form", true)
		obj_set(&f, "full", obj("t", "full", "k", k))
	}
	obj_set(&f, "label", label if labelled else nil)
	obj_set(&f, "placeholder", nil if labelled && label != "" else label)
	obj_set(&f, "value", model.value if model.value != nil else "")
	model_read_only_set(&f, model)
	obj_set(&f, "help", help_get(n, cx))
	obj_set(&f, "change", model.change)
	if form {
		obj_set(&f, "subs", subs_build(n, cx))
	}
	return f
}

control_render :: proc(n: ^Node, cx: Cx, input: string, i_s: string) -> Value {
	model := value_model(n, cx, label_get(n, cx))
	variant := ""
	if input == "t" {
		variant = "search" if mod_has(n, "sr") else "grow" if mod_has(n, "ml") else "form"
	}
	node: Obj
	switch {
	case input == "x":
		node = toggle_render(n, cx, model)
	case variant != "":
		node = text_box_render(n, cx, model, variant)
	case:
		node = field_render(n, cx, input, model)
	}
	obj_set(&node, "look", look_build(cx, i_s, n.line, input))
	return node
}
