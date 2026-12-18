package iske

import "core:fmt"
import "core:strings"

// Reusable pieces, U inputs, "A | B" splits and folding groups
// (impl/js/src/lists.js, rows.js).

// def_use: a piece may use itself (folders in folders); it stops when its
// data runs out, and at depth 12 in case the data loops.
def_use :: proc(def: ^Node, n: ^Node, cx: Cx) -> Value {
	depth := cx.depth + 1
	k := key_build(n, cx)
	if depth > 12 {
		cx_warn(cx, fmt.aprintf("line %d: \"%s\" uses itself more than 12 deep", n.line, def.title))
		return nil
	}
	if len(n.refs) != len(def.params) {
		msg := "line %d: \"%s\" takes %d values (%s), got %d"
		all := strings.join(def.params, " ")
		cx_warn(cx, fmt.aprintf(msg, n.line, def.title, len(def.params), all, len(n.refs)))
	}
	params := new(map[string]Ref)
	for p, i in def.params {
		if i < len(n.refs) {
			if r, ok := cx_ref(cx, n.refs[i]).?; ok {
				params[p] = r
			}
		}
	}
	cx2 := cx
	cx2.scope = Scope{params = params, at = at_get(cx)}
	cx2.key, cx2.part, cx2.inh, cx2.head_parts, cx2.depth = k, -1, nil, nil, depth
	return obj("t", "group", "k", k, "kids", kids_render(def.children[:], cx2))
}

// input_render: U: user input. Keys run the action anywhere on the screen;
// hold and rclick act on the row the line sits under; hover shows the line as
// an icon button on that row.
input_render :: proc(n: ^Node, cx: Cx) -> Value {
	label := label_get(n, cx)
	act := tap_build(n, label, fn_name(n), at_get(cx))
	if len(n.triggers) == 0 {
		cx_warn(cx, fmt.aprintf("line %d: U needs a trigger after it (keys, hover, hold, rclick)", n.line))
	}
	triggers := make(List)
	for t in n.triggers {
		append(&triggers, t)
		if t != "hover" && t != "hold" && t != "rclick" {
			append(&cx.out.keys, Key_Bind{t, act})
		}
	}
	return obj("t", "u", "k", key_build(n, cx), "triggers", triggers, "label", label, "act", act)
}

// fills: parts of "A | B" size from their content: buttons and toggles take
// what they need; text, fields, sliders, lists and custom elements (~name)
// fill the rest.
fills :: proc(p: ^Node) -> bool {
	row := p.nav != nil && p.input == "" && p.kind == "" && !icon_button_is(p, p.title if p.title != "" else "xx")
	return row || p.custom != "" || p.kind == "T" || p.kind == "L" || p.input == "t" || p.input == "s" || p.input == "dt"
}

// split_render: "A | B": the parts side by side. On tabs, a captioned list or
// an expandable header the other parts go into its header row.
split_render :: proc(n: ^Node, cx: Cx) -> Value {
	first := n.parts[0]
	tabs := mod_has(first, "ct") || (first.kind == "C" && mod_has(first, "c"))
	captioned := first.kind == "L" && first.title != "" && !mod_has(first, "cd")
	for p in n.parts[1:] {
		captioned = captioned && p.kind != "L"
	}
	if tabs || captioned || mod_has(first, "e") || mod_has(first, "ec") {
		cx2 := cx
		cx2.head_parts = n.parts[1:]
		return render(first, cx2)
	}
	cells := make(List)
	for p, i in n.parts {
		cell := obj("fill", fills(p) && !(p.kind == "T" && fills_before(n.parts[:i]))).(Obj)
		cx2 := cx
		cx2.part = i
		node := render(p, cx2)
		if node_gone(node) {
			continue // a hidden part takes no room (no gap either)
		}
		grow_set(&cell, node)
		obj_set(&cell, "node", node)
		append(&cells, cell)
	}
	if len(cells) == 0 {
		return obj("t", "gone", "k", strings.concatenate({key_build(n, cx), "|gone"}))
	}
	return obj("t", "split", "k", strings.concatenate({key_build(n, cx), "|split"}), "cells", cells)
}

// fills_before: a text after a part that already fills sizes to its content.
fills_before :: proc(parts: []^Node) -> bool {
	for p in parts {
		if fills(p) {
			return true
		}
	}
	return false
}

// grow_set: a cell's grow is its node's look grow (null with no node or look,
// left out when the look has none).
grow_set :: proc(cell: ^Obj, node: Value) {
	look: Value
	if o, ok := node.(Obj); ok {
		look, _ = obj_get(o, "look")
	}
	if look == nil {
		obj_set(cell, "grow", nil)
	} else if g, has := act_get(look, "grow"); has {
		obj_set(cell, "grow", g)
	}
}

// expand_build: "-- e": M3 expandable list item; "-- ec" starts closed;
// "e@DATA" starts open while DATA holds. Parts after "|" on the header sit in
// the header row. Rows play "expand" as they show and backwards as they go.
expand_build :: proc(n: ^Node, cx: Cx, label: string, lines: []^Node, lines_cx: Cx) -> Obj {
	k := key_build(n, cx)
	open := expand_open(n, cx, k)
	tools := head_parts_render(cx)
	shown, us := expand_kids(n, cx, open, lines, lines_cx)
	_, icon_only := pair_find(ICONS, label)
	o := obj("t", "expand", "k", k, "label", label, "icon", icon_build(n, cx), "iconOnly", icon_only).(Obj)
	obj_set(&o, "open", open)
	obj_set(&o, "tools", tools)
	obj_set(&o, "kids", shown)
	obj_set(&o, "on", obj_make())
	obj_set(&o, "toggle", obj("t", "open", "k", k, "was", open))
	if n.i_s != "" {
		obj_set(&o, "compact", true)
		obj_set(&o, "look", look_build(cx, n.i_s, n.line))
	}
	inputs_attach(&o, us[:])
	return o
}

// expand_kids: the rows it shows, and its U lines (rendered even when closed,
// so a folded header keeps its hold and hover).
expand_kids :: proc(n: ^Node, cx: Cx, open: bool, lines: []^Node, lines_cx: Cx) -> (shown, us: List) {
	shown, us = make(List), make(List)
	if !open {
		for c in n.children {
			if c.kind != "U" {
				continue
			}
			if v := render(c, cx); v != nil {
				append(&us, v)
			}
		}
		return
	}
	for c in kids_render(lines, lines_cx) {
		if obj_str(c.(Obj), "t") == "u" {
			append(&us, c)
		} else {
			append(&shown, expand_motion_add(c.(Obj)))
		}
	}
	return
}

expand_open :: proc(n: ^Node, cx: Cx, k: string) -> bool {
	if v, ok := cx.state.open[k]; ok {
		return v
	}
	for m in n.mods {
		if m.id == "e" && m.src != "" {
			return all_hold(n, "e", cx.scope, cx_data(cx))
		}
	}
	return !mod_has(n, "ec")
}

expand_motion_add :: proc(c: Obj) -> Obj {
	out := obj_copy(c)
	m := obj("enter", "expand", "exit", "expand").(Obj)
	if own, ok := obj_get(c, "motion"); ok {
		if mo, is_obj := own.(Obj); is_obj {
			for key, i in mo.keys {
				obj_set(&m, key, mo.vals[i])
			}
		}
	}
	obj_set(&out, "motion", m)
	return out
}

node_gone :: proc(v: Value) -> bool {
	o, ok := v.(Obj)
	if !ok {
		return false
	}
	t, _ := obj_get(o, "t")
	return value_string(t) == "gone"
}
