package iske

import "core:fmt"
import "core:strings"

// An app: the parsed layout and style sheet, ready for view and act
// (impl/js/src/app.js).

Sizing :: struct {
	u, t:    f64, // size and text size factors
	grouped: bool,
	density: f64, // dp taken off rows, bars, fields and buttons
}

// Gestures: press and hold time, ms.
Gestures :: struct {
	hold: f64,
}

App :: struct {
	groups:   map[string]^Node,
	order:    [dynamic]string, // group names in the order they came
	defs:     map[string]^Node,
	sheet:    Sheet,
	sizing:   Sizing,
	gestures: Gestures,
	warnings: [dynamic]string,
}

app_create :: proc(layout: string, style := "") -> ^App {
	app := new(App)
	w := &app.warnings
	app.sheet = style_parse(style, w)
	tree := layout_parse(layout, w)
	for g in tree {
		if g.is_def {
			group_add(&app.defs, nil, g)
		} else {
			group_add(&app.groups, &app.order, g)
		}
	}
	for n in tree {
		node_lint(n, app.groups, w)
	}
	st := app.sheet
	u := st.scale / 100
	app.sizing = {u, u * st.text_scale / 100, st.lists == "grouped", -st.density * 4}
	app.gestures = {hold = 500}
	return app
}

group_first :: proc(app: ^App) -> string {
	return app.order[0] if len(app.order) > 0 else ""
}

// group_add: a later group with the same name replaces the earlier one; with
// "-- ad" it adds its lines at the end, "-- ad<n>" before the group's line n.
group_add :: proc(groups: ^map[string]^Node, order: ^[dynamic]string, g: ^Node) {
	key := strings.to_lower(g.title)
	old, has_old := groups[key]
	if !has_old && order != nil {
		append(order, key)
	}
	m, has_ad := mod_find(g, "ad")
	if !has_ad || !has_old {
		groups[key] = g
		return
	}
	at := len(old.children)
	if m.num != 0 {
		at = clamp(int(m.num) - 1, 0, len(old.children))
	}
	both := new(Node)
	both^ = old^
	both.children = make([dynamic]^Node)
	append(&both.children, ..old.children[:at])
	append(&both.children, ..g.children[:])
	append(&both.children, ..old.children[at:])
	groups[key] = both
}

// conds_lint warns (never stops) when two conditions can't both hold: the
// same data, different values.
conds_lint :: proc(n: ^Node, w: Warn) {
	norm :: proc(v: string) -> string {return "0" if v == "" else v}
	for id in ([]string{"hd", "ht", "of"}) {
		clash := false
		for a in n.mods {
			for b in n.mods {
				same := a.id == id && b.id == id && a.src != "" && a.src == b.src
				if same && a.has_val && b.has_val && norm(a.val) != norm(b.val) {
					clash = true
				}
			}
		}
		if clash {
			warn_add(w, fmt.aprintf("line %d: the \"%s\" conditions can never all hold", n.line, id))
		}
	}
}

node_lint :: proc(n: ^Node, groups: map[string]^Node, w: Warn) {
	conds_lint(n, w)
	if nav, ok := n.nav.?; ok && nav.type != "<" && n.title_ref == "" {
		to := nav.to if nav.to != "" else n.title
		if strings.to_lower(to) not_in groups {
			warn_add(w, fmt.aprintf("line %d: no group named \"%s\"", n.line, to))
		}
	}
	fns_lint(n, w)
	for c in n.parts {
		node_lint(c, groups, w)
	}
	for c in n.bar_parts {
		node_lint(c, groups, w)
	}
	for c in n.children {
		node_lint(c, groups, w)
	}
}

// fns_lint: "@lower" is a function; data is CAPS. A toggle can also run a
// function when its row is tapped.
fns_lint :: proc(n: ^Node, w: Warn) {
	lower := make([dynamic]string, context.temp_allocator)
	for r in n.refs {
		if fn_ref_is(r) {
			append(&lower, r)
		}
	}
	if len(lower) > 0 && n.input != "" && n.input != "b" && n.input != "x" {
		msg := "line %d: %s is lowercase, so it is a function. Data is CAPS, like %s"
		warn_add(w, fmt.aprintf(msg, n.line, lower[0], strings.to_upper(lower[0])))
	}
	if len(lower) > 1 {
		all := strings.join(lower[:], " ")
		warn_add(w, fmt.aprintf("line %d: more than one function (%s)", n.line, all))
	}
}
