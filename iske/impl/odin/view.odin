package iske

import "core:fmt"
import "core:strings"

// The view: layout, style, data and state in, one plain tree out
// (impl/js/src/view.js). A wrapper draws the tree and sends back the actions
// it carries; it makes no choices of its own.

// "L -- ab" keeps to its newest end: it follows only when under 80 dp from
// the bottom, and offers "Jump to latest" when over 60 dp up.
FOLLOW_SEEN_UNDER :: 80
FOLLOW_SHOW_OVER :: 60

ALIGNS := [][2]string{{"ac", "center"}, {"as", "start"}, {"ae", "end"}}
SHAPES := [][2]string{{"pl", "plain"}, {"bu", "bubble"}, {"fl", "fill"}}

// render: one line to its node, or nil. A hidden line still holds its place
// (so neighbours keep their keys).
render :: proc(n: ^Node, cx: Cx) -> Value {
	if all_hold(n, "hd", cx.scope, cx_data(cx)) {
		return obj("t", "gone", "k", strings.concatenate({key_build(n, cx), "|gone"}))
	}
	node, ok := node_render(n, cx).(Obj)
	if !ok {
		return nil
	}
	decorate(&node, n, cx)
	tip_add(&node, cx)
	cx.out.by_key[obj_str(node, "k")] = node
	return node
}

node_render :: proc(n: ^Node, cx: Cx) -> Value {
	plain := n.nav == nil && n.kind == "" && n.input == ""
	if n.kind == "U" {
		return input_render(n, cx)
	}
	if n.custom != "" {
		return custom_render(n, cx)
	}
	if def, ok := cx.app.defs[strings.to_lower(n.title)]; ok && plain && n.title != "" {
		return def_use(def, n, cx)
	}
	switch {
	case len(n.parts) > 0:
		return split_render(n, cx)
	case n.title == "-" && plain:
		return obj("t", "divider", "k", key_build(n, cx))
	case n.kind == "L":
		return list_render(n, cx)
	case n.kind == "C":
		return chips_render(n, cx)
	case n.kind == "T" || n.kind == "I":
		return text_render(n, cx)
	}
	return row_render(n, cx)
}

// row_render: a button, a control, a group or a text. Rows of a list take
// the letters written after its L.
row_render :: proc(n: ^Node, cx: Cx) -> Value {
	leaf := len(n.children) == 0 || n.input != ""
	input, i_s := n.input, n.i_s
	if n.input == "" && leaf && cx.inh != nil {
		input, i_s = cx.inh.inh_input, cx.inh.inh_s
	}
	fn := fn_name(n)
	if input != "x" && (n.nav != nil || (fn != "" && input == "") || input == "b") {
		return button_render(n, cx, fn, i_s)
	}
	if input != "" {
		return control_render(n, cx, input, i_s)
	}
	if len(n.children) > 0 {
		return group_render(n, cx)
	}
	return text_render(n, cx)
}

// turn_off: "-- of": the line is shown but off, M3 disabled (38% content, no
// state layer, not tappable). Its taps and changes go; a tooltip may stay.
turn_off :: proc(node: ^Obj) {
	obj_set(node, "off", true)
	if on, ok := obj_get(node^, "on"); ok && on != nil {
		kept := obj_make()
		for key in ([]string{"hover", "leave"}) {
			if v, has := act_get(on, key); has {
				obj_set(&kept, key, v)
			}
		}
		obj_set(node, "on", kept)
	}
	obj_delete(node, "change")
	if obj_has(node^, "readOnly") {
		obj_set(node, "readOnly", true)
	}
	if t, ok := obj_get(node^, "toggle"); ok && t != nil {
		off := obj_copy(t.(Obj))
		obj_set(&off, "readOnly", true)
		obj_set(&off, "change", nil)
		obj_set(node, "toggle", off)
	}
}

// decorate: what every line can carry: highlight, badges, a shape, sticking,
// alignment, motion.
decorate :: proc(node: ^Obj, n: ^Node, cx: Cx) {
	if all_hold(n, "ht", cx.scope, cx_data(cx)) {
		obj_set(node, "lit", true)
	}
	if all_hold(n, "of", cx.scope, cx_data(cx)) {
		turn_off(node)
	}
	if bd := badges_build(n, cx.scope, cx_data(cx)); len(bd) > 0 {
		obj_set(node, "badges", bd)
	}
	if shape, ok := mod_pick(n, SHAPES); ok {
		obj_set(node, "shape", shape)
	}
	if mod_has(n, "ab") && obj_str(node^, "t") == "list" {
		obj_set(node, "follow", follow_build(cx, node^))
	} else if mod_has(n, "ab") {
		obj_set(node, "stick", "bottom")
	}
	if mod_has(n, "at") {
		obj_set(node, "stick", "top")
	}
	if align, ok := mod_pick(n, ALIGNS); ok {
		obj_set(node, "align", align)
	}
	if n.anim_open != "" || n.anim_close != "" {
		obj_set(node, "motion", motion_build(n.anim_open, n.anim_close))
	}
}

// motion_build: enter and exit animation names; an empty one is left out.
motion_build :: proc(enter, exit: string) -> Obj {
	m := obj_make()
	if enter != "" {
		obj_set(&m, "enter", enter)
	}
	if exit != "" {
		obj_set(&m, "exit", exit)
	}
	return m
}

// mod_pick: the first modifier of the table the line has, and its word.
mod_pick :: proc(n: ^Node, table: [][2]string) -> (string, bool) {
	for p in table {
		if mod_has(n, p[0]) {
			return p[1], true
		}
	}
	return "", false
}

follow_build :: proc(cx: Cx, node: Obj) -> Value {
	k := obj_str(node, "k")
	unseen := cx.state.follow[k].unseen
	rows, _ := obj_get(node, "rows")
	append(&cx.out.follows, Follow_Seen{k, len(rows.(List))})
	label := fmt.aprintf("%d new ↓", unseen) if unseen > 0 else "Jump to latest ↓"
	return obj(
		"seenUnder", FOLLOW_SEEN_UNDER, "showOver", FOLLOW_SHOW_OVER, "unseen", unseen, "label", label,
		"jump", obj("t", "jump", "k", k), "report", obj("t", "scroll", "k", k),
	)
}

// tip_add: a line's quoted text is its tooltip: on mouse hover, or on press
// and hold (unless the line's own U hold uses it), gone 1500 ms after (M3
// BasicTooltip). In tooltip mode every row, text and field explains itself.
tip_add :: proc(node: ^Obj, cx: Cx) {
	k := obj_str(node^, "k")
	t := obj_str(node^, "t")
	on := obj_sub(node^, "on")
	if cx.state.tip_mode && (t == "row" || t == "text" || t == "field") && !obj_has(on, "tap") {
		obj_set(&on, "tap", obj("t", "tip", "k", k, "rich", true))
		obj_set(node, "on", on)
	}
	help, _ := obj_get(node^, "help")
	if !truthy(help) {
		return
	}
	obj_set(&on, "hover", obj("t", "tip", "k", k))
	obj_set(&on, "leave", obj("t", "hideTip"))
	if !obj_has(on, "hold") {
		obj_set(&on, "hold", obj("t", "tip", "k", k, "ms", 1500))
	}
	obj_set(node, "on", on)
}

// obj_str: a string field of a node ("" if none).
obj_str :: proc(o: Obj, key: string) -> string {
	v, _ := obj_get(o, key)
	s, _ := v.(string)
	return s
}

// obj_sub: an object field of a node, as a copy to change ({} if none).
obj_sub :: proc(o: Obj, key: string) -> Obj {
	v, _ := obj_get(o, key)
	if x, ok := v.(Obj); ok {
		return obj_copy(x)
	}
	return obj_make()
}
