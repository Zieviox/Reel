package iske

import "core:fmt"
import "core:strconv"
import "core:strings"

// Shared helpers for building the view tree (impl/js/src/ctx.js). Cx is the
// drawing context of one line; Out collects what the whole view needs.

Key_Bind :: struct {
	combo: string,
	act:   Value,
}

List_Info :: struct {
	path:  []Step, // nil: not a data list
	order: []int,
	group: string,
}

// Follow_Seen: a following list ("L -- ab") and its row count.
Follow_Seen :: struct {
	k: string,
	n: int,
}

Out :: struct {
	warnings: [dynamic]string,
	keys:     [dynamic]Key_Bind,
	by_key:   map[string]Obj,
	lists:    map[string]List_Info,
	follows:  [dynamic]Follow_Seen,
}

// Pick: the pick-one list (L -- c) a row sits in.
Pick :: struct {
	k:   string,
	ref: Maybe(Ref),
	dir: string,
}

Cx :: struct {
	app:        ^App,
	data:       Value,
	state:      ^State,
	dark:       bool,
	out:        ^Out,
	scope:      Scope,
	key:        string,
	part:       int, // place on an "A | B" line; -1: none
	inh:        ^Node, // the list whose letters its rows take
	pick:       Maybe(Pick),
	head_parts: []^Node,
	depth:      int,
}

cx_warn :: proc(cx: Cx, msg: string) {
	warn_add(&cx.out.warnings, msg)
}

cx_data :: proc(cx: Cx) -> Data_Cx {
	return {cx.data, &cx.out.warnings}
}

cx_ref :: proc(cx: Cx, tok: string) -> Maybe(Ref) {
	return ref_build(tok, cx.scope, cx_data(cx))
}

cx_read :: proc(cx: Cx, tok: string) -> (Value, bool) {
	return token_read(tok, cx.scope, cx_data(cx))
}

// key_build: where a node sits (screen, list row ...) plus its line, plus its
// place on the line for "A | B" parts.
key_build :: proc(n: ^Node, cx: Cx) -> string {
	if cx.part >= 0 {
		return fmt.aprintf("%s|%d.%d", cx.key, n.line, cx.part)
	}
	return fmt.aprintf("%s|%d", cx.key, n.line)
}

// cx_under: the context for a line's children: under its key, nothing
// inherited.
cx_under :: proc(n: ^Node, cx: Cx) -> Cx {
	out := cx
	out.key = key_build(n, cx)
	out.part = -1
	out.inh = nil
	out.head_parts = nil
	return out
}

fn_name :: proc(n: ^Node) -> string {
	for r in n.refs {
		if fn_ref_is(r) {
			return r[1:]
		}
	}
	return ""
}

// label_get: a title that is data shows the data; "@DATA" words inside a
// title read theirs too ("AI page · @SITE T").
label_get :: proc(n: ^Node, cx: Cx) -> string {
	if n.title_ref == "" {
		return refs_fill(n.title, cx)
	}
	v, _ := cx_read(cx, n.title_ref)
	return "" if v == nil else value_string(v)
}

// refs_fill: "@NAME" and "$name" words inside a text read their data
// (/@[A-Z_][\w.]*|\$[a-z_]\w*/).
refs_fill :: proc(t: string, cx: Cx) -> string {
	b := strings.builder_make()
	i := 0
	for i < len(t) {
		end := ref_word_end(t, i)
		if end == i {
			strings.write_byte(&b, t[i])
			i += 1
			continue
		}
		if v, _ := cx_read(cx, t[i:end]); v != nil {
			strings.write_string(&b, value_string(v))
		}
		i = end
	}
	return strings.to_string(b)
}

// ref_word_end: the end of a data word starting at i, or i if none starts.
ref_word_end :: proc(t: string, i: int) -> int {
	if i + 1 >= len(t) {
		return i
	}
	c, d := t[i], t[i + 1]
	data := c == '@' && (d == '_' || (d >= 'A' && d <= 'Z'))
	param := c == '$' && (d == '_' || (d >= 'a' && d <= 'z'))
	if !data && !param {
		return i
	}
	end := i + 2
	for end < len(t) && (word_char(t[end]) || (data && t[end] == '.')) {
		end += 1
	}
	return end
}

// help_get: a quoted text at the end of the line, or a value given as "$help".
help_get :: proc(n: ^Node, cx: Cx) -> Value {
	if n.help != "" {
		return n.help
	}
	if n.help_ref == "" {
		return nil
	}
	v, _ := cx_read(cx, n.help_ref)
	return nil if v == nil else value_string(v)
}

// data_ref_get: the data a control reads or writes: its last @ that isn't a
// function (@lower).
data_ref_get :: proc(n: ^Node, cx: Cx) -> Maybe(Ref) {
	#reverse for r in n.refs {
		if !fn_ref_is(r) {
			return cx_ref(cx, r)
		}
	}
	return nil
}

// at_get: the list item a line sits in (or the item a reusable piece stands
// for).
at_get :: proc(cx: Cx) -> []Step {
	return cx.scope.item_path if len(cx.scope.item_path) > 0 else cx.scope.at
}

// tap_build: go somewhere (> >> <), run the app's function, or just say it was
// pressed. at: the data path of the list item the line sits in.
tap_build :: proc(n: ^Node, label: string, fn: string, at: []Step) -> Value {
	if nav, ok := n.nav.?; ok {
		return obj("t", "go", "nav", obj("type", nav.type, "to", nav.to), "label", label)
	}
	if fn == "" {
		return obj("t", "press", "label", label)
	}
	if len(at) > 0 {
		return obj("t", "run", "fn", fn, "label", label, "at", path_value(at))
	}
	return obj("t", "run", "fn", fn, "label", label)
}

plain_text_is :: proc(c: ^Node) -> bool {
	if c.kind == "T" {
		return true
	}
	return c.kind == "" && c.input == "" && c.nav == nil && len(c.children) == 0 && len(c.refs) == 0
}

// colour_get: a colour word (%primary or primary) to its value in the mode.
colour_get :: proc(cx: Cx, v: string) -> string {
	k := strings.trim_prefix(v, "%")
	if r, ok := cx.app.sheet.roles[k]; ok {
		return r[1] if cx.dark else r[0]
	}
	return v
}

// look_build: a style sheet entry as plain numbers and colours (lengths in dp,
// text in sp), or nil when it has none.
look_build :: proc(cx: Cx, id: string, line: int, letter := "") -> Value {
	s := style_of(cx.app.sheet.styles, id, line, letter, &cx.out.warnings)
	o := obj_make()
	look_colour_add(&o, cx, s, "bg", "bg")
	look_colour_add(&o, cx, s, "fg", "fg")
	if v, ok := s["round"]; ok {
		obj_set(&o, "radius", number_parse(v))
	}
	if v, ok := s["size"]; ok {
		i := int(number_get(number_parse(v)))
		size := SIZES[i] if i > 0 && i < len(SIZES) else 16
		line_h := LINES[i] if i > 0 && i < len(LINES) else 24
		obj_set(&o, "font", obj("size", size, "line", line_h))
	}
	if v, ok := s["tw"]; ok {
		obj_set(&o, "weight", weight_get(v))
	}
	look_more_add(&o, cx, s)
	return o if len(o.keys) > 0 else nil
}

look_more_add :: proc(o: ^Obj, cx: Cx, s: Style) {
	if v, ok := s["align"]; ok {
		obj_set(o, "align", v if v == "start" || v == "end" else "center")
	}
	if v, ok := s["gap"]; ok {
		obj_set(o, "gap", gap_get(v))
	}
	if v, ok := s["weight"]; ok {
		g := number_get(number_parse(v))
		obj_set(o, "grow", g if g != 0 else 1)
	}
	if v, ok := s["w"]; ok {
		obj_set(o, "width", number_parse(v) if digits_is(v) else Value(v))
	}
	if v, ok := s["m"]; ok {
		obj_set(o, "margin", gap_get(v))
	}
	look_colour_add(o, cx, s, "ring", "ring")
}

look_colour_add :: proc(o: ^Obj, cx: Cx, s: Style, prop, key: string) {
	if v, ok := s[prop]; ok && v != "" {
		obj_set(o, key, colour_get(cx, v))
	}
}

weight_get :: proc(v: string) -> Value {
	switch v {
	case "regular":
		return 400.0
	case "medium":
		return 500.0
	case "bold":
		return 700.0
	}
	return number_parse(v)
}

gap_get :: proc(v: string) -> f64 {
	i, ok := strconv.parse_int(v)
	return GAPS[i] if ok && i >= 0 && i < len(GAPS) else 8
}

// number_parse: JavaScript's +v (nil where JavaScript has NaN).
number_parse :: proc(v: string) -> Value {
	t := strings.trim_space(v)
	if t == "" {
		return 0.0
	}
	if x, ok := strconv.parse_f64(t); ok {
		return x
	}
	return nil
}

number_get :: proc(v: Value) -> f64 {
	x, _ := v.(f64)
	return x
}
