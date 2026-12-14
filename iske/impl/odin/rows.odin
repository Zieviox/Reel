package iske

import "core:strings"
import "core:unicode/utf8"

// Rows, buttons, toggles and texts as view-tree nodes (impl/js/src/rows.js).

PICTURE_STARTS := []string{"data:image/", "http://", "https://", "file:", "content:", "blob:"}

// picture_is: a picture's address: a data: image, a web address, or a file
// the app serves.
picture_is :: proc(v: Value) -> bool {
	s, ok := v.(string)
	if !ok {
		return false
	}
	for p in PICTURE_STARTS {
		if strings.has_prefix(s, p) {
			return true
		}
	}
	return false
}

// icon_build: "-- i@./name", "i@DATA" or "i$value": a named Material icon, a
// picture (M3 avatar) when the value is a picture's address, else the first
// letter in a tile. Empty data draws no icon.
icon_build :: proc(n: ^Node, cx: Cx) -> Value {
	m, ok := mod_find(n, "i")
	if !ok {
		return nil
	}
	name: Value = ""
	file := strings.has_prefix(m.src, "@./")
	if file {
		name = m.src[3:]
	} else if m.src != "" {
		v, _ := cx_read(cx, m.src)
		name = v if truthy(v) else ""
		if !truthy(v) {
			return nil
		}
	}
	pic := picture_is(name)
	letter := value_string(name) if !pic && truthy(name) else label_get(n, cx)
	sym, has_sym := pair_find(NAMED_ICONS, value_string(name))
	o := obj("letter", letter_first(letter if letter != "" else "?"), "src", str_or_nil(m.src)).(Obj)
	obj_set(&o, "sym", sym if has_sym else nil)
	if pic {
		obj_set(&o, "img", name)
	}
	return o
}

// letter_first: the first letter, upper case.
letter_first :: proc(s: string) -> string {
	r, size := utf8.decode_rune_in_string(s)
	if size == 0 {
		return ""
	}
	return strings.to_upper(utf8.runes_to_string({r}))
}

// mark_build: "-- n@DATA": a count or dot at the row's end.
mark_build :: proc(n: ^Node, cx: Cx) -> Value {
	m, ok := mod_find(n, "n")
	if !ok || m.src == "" {
		return nil
	}
	v, _ := cx_read(cx, m.src)
	switch x in v {
	case f64:
		return obj("text", number_format(x)) if x > 0 else nil
	case bool:
		return obj("dot", true) if x else nil
	case string:
		return obj("text", x) if x != "" else nil
	case List, Obj:
	}
	return nil
}

// subs_build: the second lines of a row: plain words stay small text,
// anything else is drawn.
subs_build :: proc(n: ^Node, cx: Cx) -> List {
	out := make(List)
	for c in n.children {
		if !plain_text_is(c) {
			if v := render(c, cx); v != nil {
				append(&out, v)
			}
		} else if !all_hold(c, "hd", cx.scope, cx_data(cx)) {
			sub := obj("t", "text", "k", key_build(c, cx), "text", label_get(c, cx), "format", "bold", "sub", true).(Obj)
			if mod_has(c, "ae") {
				obj_set(&sub, "align", "end")
			}
			append(&out, sub)
		}
	}
	return out
}

// inputs_attach: U lines (hold, rclick, hover) put their action on the line
// they sit under.
inputs_attach :: proc(node: ^Obj, us: []Value) {
	on := obj_sub(node^, "on")
	for u in us {
		uo := u.(Obj)
		act, _ := obj_get(uo, "act")
		trig, _ := obj_get(uo, "triggers")
		for t in trig.(List) {
			switch t.(string) {
			case "hold":
				obj_set(&on, "hold", act)
			case "rclick":
				obj_set(&on, "menu", act)
			case "hover":
				hover_add(node, obj("k", obj_str(uo, "k"), "label", obj_str(uo, "label"), "act", act))
			}
		}
	}
	obj_set(node, "on", on)
}

hover_add :: proc(node: ^Obj, item: Value) {
	v, _ := obj_get(node^, "hover")
	list := make(List)
	if l, ok := v.(List); ok {
		append(&list, ..l[:])
	}
	append(&list, item)
	obj_set(node, "hover", list)
}

// inputs_lift: a second line with "ae" goes to the row's end (M3 list item
// trailing supporting text, like a chat's time); an icon button with "ae" is
// the row's trailing control.
inputs_lift :: proc(row: ^Obj) {
	subs, _ := obj_get(row^, "subs")
	trail, tool := -1, -1
	for s, i in subs.(List) {
		o := s.(Obj) or_else {}
		end := obj_str(o, "align") == "end"
		if trail < 0 && end && obj_str(o, "t") == "text" {
			trail = i
			text, _ := obj_get(o, "text")
			obj_set(row, "trail", text)
		} else if tool < 0 && end && obj_str(o, "t") == "row" && obj_str(o, "variant") == "icon" {
			tool = i
			obj_set(row, "tool", s)
		}
	}
	kept, us := make(List), make(List)
	for s, i in subs.(List) {
		t := obj_str(s.(Obj) or_else {}, "t")
		if t == "u" {
			append(&us, s)
		} else if i != trail && i != tool && t != "gone" {
			append(&kept, s)
		}
	}
	obj_set(row, "subs", kept)
	inputs_attach(row, us[:])
}

// shell_build: a row with its label, icon, second lines, help and mark.
shell_build :: proc(n: ^Node, cx: Cx, role: string) -> Obj {
	row := obj(
		"t", "row", "k", key_build(n, cx), "role", role, "label", label_get(n, cx), "icon", icon_build(n, cx),
		"subs", subs_build(n, cx), "help", help_get(n, cx), "mark", mark_build(n, cx), "on", obj_make(),
	).(Obj)
	inputs_lift(&row)
	return row
}

// icon_button_is: a button whose title is one symbol (‹ ▷ ? ✕) and has no
// second line draws as a round icon button, wherever it is.
icon_button_is :: proc(n: ^Node, label: string) -> bool {
	if utf8.rune_count_in_string(label) > 2 || len(n.children) > 0 {
		return false
	}
	run := 0
	for i in 0 ..< len(label) {
		c := label[i]
		run = run + 1 if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') else 0
		if run >= 2 {
			return false
		}
	}
	return true
}

button_render :: proc(n: ^Node, cx: Cx, fn: string, i_s: string) -> Value {
	row := shell_build(n, cx, "button")
	label := obj_str(row, "label")
	icon := icon_button_is(n, label)
	obj_set(&row, "variant", "icon" if icon else "button" if n.input == "b" else nil)
	nav, has_nav := n.nav.?
	obj_set(&row, "chev", has_nav && nav.type != "<" && !icon)
	obj_set(&row, "look", look_build(cx, i_s, n.line, "b"))
	on := obj_sub(row, "on")
	obj_set(&on, "tap", tap_build(n, label, fn, at_get(cx)))
	obj_set(&row, "on", on)
	return row
}

// text_format: T text is Markdown; "-- nm" turns it off. One plain line stays
// inline; a newline or a block mark (# - * > 1. ```) makes blocks.
text_format :: proc(n: ^Node, t: string) -> string {
	if mod_has(n, "nm") {
		return "plain"
	}
	if strings.contains_rune(t, '\n') {
		return "md-block"
	}
	s := strings.trim_left_space(t)
	for mark in ([]string{"#", "- ", "* ", "+ ", ">", "```"}) {
		if strings.has_prefix(s, mark) {
			return "md-block"
		}
	}
	digits := 0
	for digits < len(s) && s[digits] >= '0' && s[digits] <= '9' {
		digits += 1
	}
	return "md-block" if digits > 0 && strings.has_prefix(s[digits:], ". ") else "md-inline"
}

text_render :: proc(n: ^Node, cx: Cx) -> Value {
	if n.kind != "I" && len(n.children) > 0 {
		return shell_build(n, cx, "item")
	}
	text := label_get(n, cx)
	k := key_build(n, cx)
	node := obj("t", "text", "k", k, "text", text, "format", "image" if n.kind == "I" else text_format(n, text)).(Obj)
	if n.kind == "I" && picture_is(text) {
		obj_set(&node, "src", text)
	}
	obj_set(&node, "look", look_build(cx, n.k_s, n.line, n.kind))
	obj_set(&node, "help", help_get(n, cx))
	on := obj_make()
	if fn := fn_name(n); n.nav != nil || fn != "" {
		obj_set(&on, "tap", tap_build(n, text, fn, at_get(cx)))
	}
	obj_set(&node, "on", on)
	if lines := tuck_lines(n, text) if n.kind == "T" && mod_has(n, "ec") else 0; lines > 0 {
		open := cx.state.open[k]
		obj_set(&node, "tuck", obj("lines", lines, "open", open, "toggle", obj("t", "open", "k", k, "was", open)))
	}
	return node
}

// custom_render: "## Route Map ~map": a custom element (SPEC 11.2). The app
// draws "map" from its own list; the lines under it are the fallback for a
// wrapper that doesn't know it.
custom_render :: proc(n: ^Node, cx: Cx) -> Value {
	label := label_get(n, cx)
	node := obj("t", "custom", "k", key_build(n, cx), "name", n.custom, "label", label, "help", help_get(n, cx)).(Obj)
	obj_set(&node, "look", look_build(cx, n.k_s, n.line))
	obj_set(&node, "kids", kids_render(n.children[:], cx_under(n, cx)))
	on := obj_make()
	if fn := fn_name(n); n.nav != nil || fn != "" {
		obj_set(&on, "tap", tap_build(n, label, fn, at_get(cx)))
	}
	obj_set(&node, "on", on)
	return node
}

group_render :: proc(n: ^Node, cx: Cx) -> Value {
	cx2 := cx_under(n, cx)
	label := label_get(n, cx)
	if mod_has(n, "e") || mod_has(n, "ec") {
		return expand_build(n, cx, label, n.children[:], cx2)
	}
	icon := icon_build(n, cx) if label != "" else nil
	g := obj("t", "group", "k", key_build(n, cx), "cap", str_or_nil(label)).(Obj)
	obj_set(&g, "kids", kids_render(n.children[:], cx2))
	obj_set(&g, "look", look_build(cx, n.k_s, n.line))
	if icon != nil {
		obj_set(&g, "icon", icon)
	}
	return g
}

// kids_render: lines to nodes, leaving out lines that draw nothing.
kids_render :: proc(lines: []^Node, cx: Cx) -> List {
	out := make(List)
	for c in lines {
		if v := render(c, cx); v != nil {
			append(&out, v)
		}
	}
	return out
}

