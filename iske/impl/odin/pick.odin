package iske

import "core:fmt"

// Pick one: tabs (-- ct), chips (C -- c) or a dropdown (-- cd); and filter
// or assist chips (impl/js/src/lists.js).

// Choice: one choice, the line that dresses it, and its "|" parts.
Choice :: struct {
	label: string,
	node:  ^Node,
	parts: []^Node,
	cx:    Cx,
}

// action_is: a line with its own tap (a dropdown's menu action).
action_is :: proc(c: ^Node) -> bool {
	return c.nav != nil || fn_name(c) != ""
}

// choices_list: the list's lines, or its data items (an item's NAME, else the
// item). A line under data choices dresses and fills each one. skip_actions:
// lines with their own tap are not choices.
choices_list :: proc(n: ^Node, cx: Cx, skip_actions := false) -> [dynamic]Choice {
	tpl: ^Node
	for c in n.children {
		if !(skip_actions && action_is(c)) {
			tpl = c
			break
		}
	}
	items, _ := items_list(n, cx)
	out := make([dynamic]Choice)
	for it in items {
		if it.node != nil && skip_actions && action_is(it.node) {
			continue
		}
		if it.node != nil {
			own, parts := line_own(it.node)
			append(&out, Choice{label_get(own, cx), own, parts, cx})
			continue
		}
		cxi := cx
		cxi.scope = Scope{params = cx.scope.params, item_path = it.item_path}
		own, parts := line_own(tpl)
		append(&out, Choice{item_label(it.item), own, parts, cxi})
	}
	return out
}

item_label :: proc(v: Value) -> string {
	#partial switch x in v {
	case Obj:
		name, ok := obj_get(x, "NAME")
		return "" if !ok || name == nil else value_string(name)
	case List:
		return ""
	}
	return value_string(v)
}

line_own :: proc(line: ^Node) -> (^Node, []^Node) {
	if line != nil && len(line.parts) > 0 {
		return line.parts[0], line.parts[1:]
	}
	return line, nil
}

// Picked: the picked choice and how to pick another.
Picked :: struct {
	cur:  Value,
	k:    string,
	path: Value,
}

picked_get :: proc(n: ^Node, cx: Cx, k: string, choices: []Choice) -> Picked {
	r := data_ref_get(n, cx)
	v := ref_value(r, cx) if r != nil && n.dir != ":" else cx.state.vals[k]
	cur := v
	if n.kind != "C" && !choice_find(choices, v) {
		cur = len(choices) > 0 ? Value(choices[0].label) : nil
	}
	return {cur, k, ref_path_value(r) if r != nil && n.dir != "" else nil}
}

choice_find :: proc(choices: []Choice, v: Value) -> bool {
	for c in choices {
		if s, ok := v.(string); ok && s == c.label {
			return true
		}
	}
	return false
}

pick_act :: proc(p: Picked, label: string) -> Obj {
	return obj("t", "pick", "k", p.k, "path", p.path, "value", label).(Obj)
}

picked_is :: proc(p: Picked, label: string) -> bool {
	s, ok := p.cur.(string)
	return ok && s == label
}

// picked_body: under the tabs or dropdown, the lines of the picked choice.
picked_body :: proc(choices: []Choice, p: Picked, k: string) -> List {
	for c in choices {
		if !picked_is(p, c.label) || c.node == nil {
			continue
		}
		cx2 := c.cx
		cx2.key = fmt.aprintf("%s|%d", k, c.node.line)
		cx2.part, cx2.inh, cx2.head_parts = -1, nil, nil
		return kids_render(c.node.children[:], cx2)
	}
	return make(List)
}

tabs_render :: proc(n: ^Node, cx: Cx, k, variant: string) -> Value {
	choices := choices_list(n, cx)
	p := picked_get(n, cx, k, choices[:])
	items := make(List)
	for c, i in choices {
		ck := fmt.aprintf("%s#%d", k, i)
		item := obj("k", ck, "label", c.label, "on", picked_is(p, c.label), "act", pick_act(p, c.label)).(Obj)
		obj_set(&item, "mark", mark_build(c.node, c.cx) if c.node != nil else nil)
		obj_set(&item, "badges", badges_build(c.node, c.cx.scope, cx_data(c.cx)) if c.node != nil else make(List))
		cxp := c.cx
		cxp.key, cxp.head_parts = ck, nil
		obj_set(&item, "parts", parts_render(c.parts, cxp))
		append(&items, item)
	}
	// "|" parts on the tab list line itself go at the end of the tab row.
	end := head_parts_render(cx)
	body := picked_body(choices[:], p, k)
	return obj("t", "tabs", "k", k, "variant", variant, "items", items, "end", end, "body", body)
}

// parts_render: "|" parts as parts 1, 2 ... under cx's key.
parts_render :: proc(parts: []^Node, cx: Cx) -> List {
	out := make(List)
	for x, j in parts {
		cx2 := cx
		cx2.part = j + 1
		if v := render(x, cx2); v != nil {
			append(&out, v)
		}
	}
	return out
}

// dropdown_render: "-- cd": M3 exposed dropdown menu. Open, its choices show
// in a menu (the picked one marked) and a pick closes it. Lines with their own
// tap are menu actions, after a divider at the menu's end.
dropdown_render :: proc(n: ^Node, cx: Cx, k: string) -> Value {
	choices := choices_list(n, cx, true)
	p := picked_get(n, cx, k, choices[:])
	open := cx.state.open[k]
	toggle := obj("t", "open", "k", k, "was", open)
	actions := make(List)
	menu := make(List)
	if open {
		actions = menu_actions_render(n, cx, k)
		for c, i in choices {
			act := pick_act(p, c.label)
			obj_set(&act, "close", k)
			on := picked_is(p, c.label)
			append(&menu, obj("k", fmt.aprintf("%s#%d", k, i), "label", c.label, "on", on, "act", act))
		}
	}
	cap := refs_fill(n.title, cx) if n.title_ref != "" else label_get(n, cx)
	o := obj("t", "dropdown", "k", k, "value", p.cur if truthy(p.cur) else Value(""), "cap", str_or_nil(cap)).(Obj)
	obj_set(&o, "open", open)
	obj_set(&o, "toggle", toggle)
	obj_set(&o, "close", toggle if open else nil)
	obj_set(&o, "actions", actions)
	obj_set(&o, "choices", menu)
	obj_set(&o, "body", picked_body(choices[:], p, k))
	return o
}

// menu_actions_render: a menu action also closes the menu.
menu_actions_render :: proc(n: ^Node, cx: Cx, k: string) -> List {
	cx2 := cx
	cx2.key, cx2.part, cx2.inh, cx2.head_parts = k, -1, nil, nil
	out := make(List)
	for c in n.children {
		if !action_is(c) {
			continue
		}
		a, ok := render(c, cx2).(Obj)
		if !ok {
			continue
		}
		on := obj_sub(a, "on")
		if tap, has := obj_get(on, "tap"); has && tap != nil {
			t := obj_copy(tap.(Obj))
			obj_set(&t, "close", k)
			obj_set(&on, "tap", t)
			a = obj_copy(a)
			obj_set(&a, "on", on)
		}
		append(&out, a)
	}
	return out
}

// chips_render: M3 chips: C = filter chips, several on; C -- c = pick one.
// A chip line with @fn or > makes every chip a tap (assist chip).
chips_render :: proc(n: ^Node, cx: Cx) -> Value {
	k := key_build(n, cx)
	if mod_has(n, "c") {
		return tabs_render(n, cx, k, "chips")
	}
	r := data_ref_get(n, cx)
	cur := chips_get(ref_value(r, cx) if r != nil else cx.state.vals[k])
	look := look_build(cx, n.k_s, n.line, "C")
	items := make(List)
	for c, i in choices_list(n, cx) {
		append(&items, chip_build(n, c, k, i, r, cur, look, cx))
	}
	cap := label_get(n, cx)
	if n.title_ref != "" {
		cap = refs_fill(n.title, cx) if n.title != "" else ""
	}
	return obj("t", "chips", "k", k, "cap", str_or_nil(cap), "items", items)
}

chip_build :: proc(n: ^Node, c: Choice, k: string, i: int, r: Maybe(Ref), cur: List, look: Value, cx: Cx) -> Value {
	tn: ^Node
	if c.node != nil && action_is(c.node) {
		tn = c.node
	} else if action_is(n) {
		tn = n
	}
	act: Value
	if tn != nil {
		act = tap_build(tn, c.label, fn_name(tn), at_get(c.cx))
	} else {
		act = obj("t", "chip", "k", k, "path", ref_path_value(r), "label", c.label)
	}
	nav, _ := act_get(act, "nav")
	drop := act_str(act, "t") == "go" && act_str(nav, "type") == ">>"
	on := false
	for x in cur {
		on = on || (tn == nil && value_equal(x, c.label))
	}
	return obj("k", fmt.aprintf("%s#%d", k, i), "label", c.label, "on", on, "act", act, "look", look, "drop", drop)
}
