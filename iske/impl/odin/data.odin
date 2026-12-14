package iske

import "core:fmt"
import "core:strings"

// Data refs and line conditions (impl/js/src/data.js). Pure: data, scope and
// warnings come in; nothing global.

// Ref: a path into the data, or a constant value (a file path "@./x").
Ref :: struct {
	path:     []Step,
	value:    Value,
	is_value: bool,
}

// Scope: values passed into a reusable piece, and the current list item.
Scope :: struct {
	params:    ^map[string]Ref,
	item_path: []Step,
	at:        []Step, // the list item a reusable piece stands for
}

// Data_Cx: what reading the data needs.
Data_Cx :: struct {
	data: Value,
	warn: Warn,
}

STATUS := []string{"ready", "busy", "off", "none", "idle"}

mod_has :: proc(n: ^Node, id: string) -> bool {
	_, ok := mod_find(n, id)
	return ok
}

mod_find :: proc(n: ^Node, id: string) -> (Mod, bool) {
	for m in n.mods {
		if m.id == id {
			return m, true
		}
	}
	return {}, false
}

// fn_ref_is: "@lower" names an app function, not data (/^@[a-z_]\w*$/).
fn_ref_is :: proc(r: string) -> bool {
	if len(r) < 2 || r[0] != '@' || !(r[1] == '_' || (r[1] >= 'a' && r[1] <= 'z')) {
		return false
	}
	for i in 2 ..< len(r) {
		if !word_char(r[i]) {
			return false
		}
	}
	return true
}

ref_get :: proc(r: Maybe(Ref), data: Value) -> (Value, bool) {
	x, ok := r.?
	if !ok {
		return nil, false
	}
	if x.is_value {
		return x.value, true
	}
	return walk(data, x.path)
}

// ref_build: $x is a value passed into a reusable piece, @./file a file path,
// @CAPS data read from the current list item first, then the data.
ref_build :: proc(tok: string, scope: Scope, dc: Data_Cx) -> Maybe(Ref) {
	if tok == "" {
		return nil
	}
	if tok[0] == '$' {
		return param_find(tok, scope, dc)
	}
	if strings.has_prefix(tok, "@./") {
		return Ref{value = tok[1:], is_value = true}
	}
	path := strings.split(tok[1:], ".")
	if len(path[0]) == 0 || path[0][0] < 'A' || path[0][0] > 'Z' {
		return nil
	}
	steps := make([]Step, len(path))
	for p, i in path {
		steps[i] = p
	}
	if item, found := item_get(scope, dc); found {
		if o, is_obj := item.(Obj); is_obj && obj_has(o, path[0]) {
			return Ref{path = path_join(scope.item_path, ..steps)}
		}
	}
	if o, is_obj := dc.data.(Obj); !is_obj || !obj_has(o, path[0]) {
		warn_add(dc.warn, strings.concatenate({"data ", tok, " is not in the data"}))
	}
	return Ref{path = steps}
}

param_find :: proc(tok: string, scope: Scope, dc: Data_Cx) -> Maybe(Ref) {
	if scope.params != nil {
		if r, ok := scope.params[tok]; ok {
			return r
		}
	}
	warn_add(dc.warn, strings.concatenate({"\"", tok, "\" is used outside a reusable piece, or was not passed in"}))
	return nil
}

item_get :: proc(scope: Scope, dc: Data_Cx) -> (Value, bool) {
	if len(scope.item_path) == 0 {
		return nil, false
	}
	return walk(dc.data, scope.item_path)
}

path_join :: proc(a: []Step, b: ..Step) -> []Step {
	out := make([]Step, len(a) + len(b))
	copy(out, a)
	copy(out[len(a):], b)
	return out
}

// path_value: a path as a list for the tree (indexes as numbers).
path_value :: proc(path: []Step) -> Value {
	out := make(List, len(path))
	for s, i in path {
		switch x in s {
		case string:
			out[i] = x
		case int:
			out[i] = f64(x)
		}
	}
	return out
}

token_read :: proc(tok: string, scope: Scope, dc: Data_Cx) -> (Value, bool) {
	return ref_get(ref_build(tok, scope, dc), dc.data)
}

// cond_holds: "@DATA" = DATA has something; "@DATA-x" = DATA is x;
// "@DATA-" or "@DATA-0" = DATA is 0, no, empty or missing.
cond_holds :: proc(m: Mod, scope: Scope, dc: Data_Cx) -> bool {
	v, _ := token_read(m.src, scope, dc)
	l, is_list := v.(List)
	empty := !truthy(v) || (is_list && len(l) == 0)
	if !m.has_val {
		return !empty
	}
	if m.val == "" || m.val == "0" {
		return empty
	}
	return value_string(v) == m.val
}

// all_hold: "-- hd" hides a line, "-- ht" lights it; "hd@DATA" only while it
// holds. Several on one line: all their conditions must hold.
all_hold :: proc(n: ^Node, id: string, scope: Scope, dc: Data_Cx) -> bool {
	count := 0
	for m in n.mods {
		if m.id != id {
			continue
		}
		count += 1
		if m.src != "" && !cond_holds(m, scope, dc) {
			return false
		}
	}
	return count > 0
}

// badges_build: "-- bd@DATA" (M3 BadgeTokens): true = a small dot, a number = a
// count, a state word = a status dot before the label.
badges_build :: proc(n: ^Node, scope: Scope, dc: Data_Cx) -> List {
	out := make(List)
	for m in n.mods {
		if m.id != "bd" || m.src == "" {
			continue
		}
		v, _ := token_read(m.src, scope, dc)
		if s, is_s := v.(string); is_s && word_in(s, STATUS) {
			append(&out, obj("kind", "status", "state", s))
		} else if x, is_n := v.(f64); is_n && x > 0 {
			append(&out, obj("kind", "count", "count", min(x, 999)))
		} else if b, is_b := v.(bool); is_b && b {
			append(&out, obj("kind", "dot"))
		}
	}
	return out
}

word_in :: proc(w: string, list: []string) -> bool {
	for x in list {
		if x == w {
			return true
		}
	}
	return false
}

// Style: one style sheet entry, prop to value.
Style :: map[string]string

// style_of: a style named after a letter (b, T, L ...) styles every line with
// that letter; an ID like b12 or b_find adds to it for that one line.
style_of :: proc(styles: map[string]Style, id: string, line: int, letter: string, w: Warn) -> Style {
	base := styles[letter] if letter != "" else nil
	if id == "" {
		return base
	}
	own, ok := styles[id]
	if !ok {
		warn_add(w, fmt.aprintf("line %d: style \"%s\" is not in the style sheet", line, id))
		return base
	}
	out := make(Style)
	for k, v in base {
		out[k] = v
	}
	for k, v in own {
		out[k] = v
	}
	return out
}

// tuck_lines: "T -- ec" tucks a long text (over N + 2 lines or 600
// characters; N = 6 or "ecN").
tuck_lines :: proc(n: ^Node, text: string) -> int {
	m, _ := mod_find(n, "ec")
	lines := int(m.num) if m.num != 0 else 6
	long := rune_count(text) > 600 || strings.count(text, "\n") + 1 > lines + 2
	return lines if long else 0
}
