package iske

import "core:fmt"
import "core:strings"

// Screens and layers: the top bar, the screen, banners, drawers and panels,
// the toast and the tooltip, all as one root node (impl/js/src/screen.js).
// Guides (-- gd) are not in the Odin version yet: root.guide stays null.

View :: struct {
	root: Value,
	out:  Out,
}

// view: the whole tree for the store. It allocates with allocator (a scratch
// arena: the tree is built again for every change).
view :: proc(app: ^App, store: ^Store, env: Env, allocator := context.temp_allocator) -> View {
	context.allocator = allocator
	v := View{}
	cx := cx_root(app, store, env, &v.out, store.state.page)
	s := &store.state
	top, screen := screen_build(cx)
	root := obj("t", "app", "k", "app", "tipMode", s.tip_mode, "top", top, "screen", screen).(Obj)
	obj_set(&root, "banners", notes_build(s.banners[:], cx))
	pops := pops_build(s.pops[:], cx)
	obj_set(&root, "pops", pops)
	// env.busy: the bar runs on the top-most page (the last pop-up, else the
	// screen).
	if env.busy && len(pops) > 0 {
		obj_set(&pops[len(pops) - 1].(Obj), "busy", true)
	} else if env.busy {
		obj_set(&screen, "busy", true)
		obj_set(&root, "screen", screen)
	}
	toast: Value = nil
	if s.toast in app.groups {
		toast = note_build(s.toast, cx)
	}
	obj_set(&root, "toast", toast)
	obj_set(&root, "guide", nil)
	tip, has_tip := s.tip.?
	obj_set(&root, "tip", tip_build(tip, &v.out) if has_tip else nil)
	obj_set(&root, "full", full_build(v.out.by_key[s.full]) if s.full != "" else nil)
	v.root = root
	return v
}

cx_root :: proc(app: ^App, store: ^Store, env: Env, out: ^Out, key: string) -> Cx {
	return Cx {
		app = app,
		data = store.data,
		state = &store.state,
		dark = env.dark,
		out = out,
		key = key,
		part = -1,
	}
}

// bar_own: the screen's first line, if it has its own back button ("<"), is
// its bar.
bar_own :: proc(g: ^Node) -> bool {
	if len(g.children) == 0 {
		return false
	}
	first := g.children[0]
	parts := first.parts if len(first.parts) > 0 else []^Node{first}
	for p in parts {
		if nav, ok := p.nav.?; ok && nav.type == "<" {
			return true
		}
	}
	return false
}

// bar_build: a group's top bar is the line it could write itself:
// "‹ < | Title T" (the ‹ only with somewhere to go back to) plus the
// heading's own parts. "-- hd" leaves the name out; "-- ac" centres the title
// (M3 centre-aligned top app bar).
bar_build :: proc(name: string, back: bool, cx: Cx) -> Value {
	g := cx.app.groups[name]
	title, _ := strings.remove_all(g.title, "|")
	for c in ([]string{"@", "$", "\"", "'"}) {
		title, _ = strings.remove_all(title, c)
	}
	src := strings.concatenate({"‹ < | " if back else "", title, " T | x"})
	ignored := make([dynamic]string)
	line := heading_parse(2, src, 0, &ignored)
	parts := make([dynamic]^Node)
	append(&parts, ..line.parts[:len(line.parts) - 1])
	if mod_has(g, "hd") {
		pop(&parts)
	} else if _, has := cx.app.sheet.styles["bar"]; has {
		parts[len(parts) - 1].k_s = "bar"
	}
	append(&parts, ..g.bar_parts)
	if len(parts) == 0 {
		return nil
	}
	line.parts = parts[:]
	key := strings.concatenate({"bar:", name})
	cx2 := cx
	cx2.key = key
	return obj("t", "bar", "k", key, "center", mod_has(g, "ac"), "row", render(line, cx2))
}

// busy_get: "# Page -- bd@BUSY": while BUSY is "busy" (or yes), an M3 linear
// progress indicator runs across the page's top.
busy_get :: proc(g: ^Node, cx: Cx) -> bool {
	if g == nil {
		return false
	}
	for m in g.mods {
		if m.id == "bd" && m.src != "" {
			v, _ := cx_read(cx, m.src)
			s, is_s := v.(string)
			b, is_b := v.(bool)
			return (is_s && s == "busy") || (is_b && b)
		}
	}
	return false
}

screen_build :: proc(cx: Cx) -> (top: Value, screen: Obj) {
	s := cx.state
	g, has := cx.app.groups[s.page]
	if has && !bar_own(g) {
		cx2 := cx
		cx2.key = s.page
		top = bar_build(s.page, len(s.stack) > 0, cx2)
	}
	screen = obj("t", "screen", "k", strings.concatenate({"screen:", s.page}), "busy", busy_get(g, cx)).(Obj)
	if has {
		obj_set(&screen, "kids", kids_render(g.children[:], cx))
		obj_set(&screen, "empty", nil)
	} else {
		obj_set(&screen, "kids", make(List))
		obj_set(&screen, "empty", "Start with \"# Home\".")
	}
	return
}

pops_build :: proc(names: []string, cx: Cx) -> List {
	out := make(List)
	for p in names {
		if p in cx.app.groups {
			append(&out, pop_build(p, cx))
		}
	}
	return out
}

// pop_build: "# Chats -- d" (d, then f for full, then side s/e/u/b; bottom
// by default): M3 modal navigation drawer. ">>" to any other group: a
// floating panel (M3 dialog). Both close on the scrim.
pop_build :: proc(p: string, cx: Cx) -> Value {
	g := cx.app.groups[p]
	k := strings.concatenate({"pop:", p})
	cxp := cx
	cxp.key = k
	d, drawer := drawer_find(g)
	if !drawer {
		// "-- hd" leaves a panel's name out; a data word in the heading
		// ("# Dialog @TITLE") is its title instead.
		title := g.title if !mod_has(g, "hd") else ""
		if len(g.refs) > 0 {
			title = title_read(g, cx)
		}
		motion := obj("enter", or_word(g.anim_open, "panel"), "exit", or_word(g.anim_close, "panel"))
		return obj("t", "panel", "k", k, "title", title, "busy", busy_get(g, cx), "kids", kids_render(g.children[:], cxp), "close", obj("t", "back"), "motion", motion)
	}
	side := strings.trim_prefix(strings.trim_prefix(d.id, "d"), "f")
	side = side if side != "" else "b"
	o := obj("t", "drawer", "k", k, "side", side, "full", len(d.id) > 1 && d.id[1] == 'f', "bar", bar_build(p, false, cxp)).(Obj)
	obj_set(&o, "busy", busy_get(g, cx))
	obj_set(&o, "kids", kids_render(g.children[:], cxp))
	obj_set(&o, "close", obj("t", "back"))
	obj_set(&o, "motion", obj("enter", or_word(g.anim_open, "drawer"), "exit", or_word(g.anim_close, "drawer"), "side", side))
	return o
}

or_word :: proc(s, other: string) -> string {
	return s if s != "" else other
}

// title_read: a group's data word as its title ("" when the data is null).
title_read :: proc(g: ^Node, cx: Cx) -> string {
	v, _ := cx_read(cx, g.refs[0])
	return "" if v == nil else value_string(v)
}

notes_build :: proc(names: []string, cx: Cx) -> List {
	out := make(List)
	for p in names {
		if p in cx.app.groups {
			append(&out, note_build(p, cx))
		}
	}
	return out
}

// note_build: "-- ts" toast (M3 snackbar) and "-- bn" banner: the heading is
// the message (or its data), the lines under it its buttons; a tap on a
// button closes it.
note_build :: proc(p: string, cx: Cx) -> Value {
	g := cx.app.groups[p]
	kind := note_kind(g)
	k := strings.concatenate({"note:", p})
	cx2 := cx
	cx2.key = k
	extra, acts := make(List), make(List)
	for x in kids_render(g.children[:], cx2) {
		o := x.(Obj)
		tap, _ := act_get(obj_sub(o, "on"), "tap")
		append(&acts if truthy(tap) && obj_str(o, "t") == "row" else &extra, x)
	}
	msg := title_read(g, cx) if len(g.refs) > 0 else g.title
	motion := obj("enter", or_word(g.anim_open, kind), "exit", or_word(g.anim_close, kind))
	return obj("t", "note", "k", k, "kind", kind, "msg", msg, "extra", extra, "acts", acts, "motion", motion)
}

// tip_build: the tooltip: plain (on hover or hold) or rich (tooltip mode,
// with "Do it").
tip_build :: proc(tip: Tip, out: ^Out) -> Value {
	node, ok := out.by_key[tip.k]
	if !ok {
		return nil
	}
	name := ""
	for key in ([]string{"label", "text", "placeholder", "cap"}) {
		if v, _ := obj_get(node, key); name == "" && truthy(v) {
			name = value_string(v)
		}
	}
	if name == "" && tip.act != nil {
		name = act_str(tip.act, "label")
	}
	help, _ := obj_get(node, "help")
	text: Value = help if truthy(help) else Value("No tooltip yet." if tip.rich else "")
	do_it: Value = obj("t", "doIt") if tip.rich && tip.act != nil else nil
	k := fmt.aprintf("tip:%s:%d", tip.k, tip.id)
	return obj("t", "tip", "k", k, "anchor", tip.k, "rich", tip.rich, "name", name, "text", text, "doIt", do_it, "motion", obj("enter", "tooltip", "exit", "tooltip"))
}

// full_build: a text field full screen: an editor page with the field's
// label as its title, the box filling it; back closes it.
full_build :: proc(f: Obj) -> Value {
	if obj_str(f, "t") != "field" {
		return nil
	}
	label := obj_str(f, "label")
	title := label if label != "" else obj_str(f, "placeholder")
	field := obj_copy(f)
	obj_set(&field, "fill", true)
	obj_set(&field, "full", nil)
	obj_set(&field, "form", false)
	obj_set(&field, "label", nil)
	obj_set(&field, "placeholder", title)
	k := strings.concatenate({"full:", obj_str(f, "k")})
	return obj("t", "full", "k", k, "title", title, "close", obj("t", "full", "k", nil), "field", field)
}
