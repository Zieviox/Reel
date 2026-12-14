package iske

import "core:fmt"
import "core:strings"

// Going between screens, pop-ups, toasts and banners (impl/js/src/state.js).

drawer_find :: proc(g: ^Node) -> (Mod, bool) {
	if g == nil {
		return {}, false
	}
	for m in g.mods {
		if drawer_is(m.id) {
			return m, true
		}
	}
	return {}, false
}

// note_kind: "-- ts" toast (M3 snackbar), "-- bn" banner, or "".
note_kind :: proc(g: ^Node) -> string {
	if g == nil {
		return ""
	}
	return "toast" if mod_has(g, "ts") else "banner" if mod_has(g, "bn") else ""
}

// told: in controlled mode a tap that goes somewhere only tells the app.
told :: proc(a: Value, fx: ^Effects) {
	nav, ok := act_get(a, "nav")
	if !ok || nav == nil {
		nav = obj("type", "<")
	}
	from, has_from := act_get(a, "from")
	append(fx, obj("type", "nav", "nav", nav, "label", act_str(a, "label"), "from", from if has_from else nil))
}

go_act :: proc(app: ^App, store: ^Store, a: Value, env: Env, fx: ^Effects) {
	if env.controlled {
		told(a, fx)
		return
	}
	nav, _ := act_get(a, "nav")
	if act_str(nav, "type") == "<" {
		back_act(app, store, a, env, fx)
		return
	}
	name := act_str(nav, "to")
	if name == "" {
		name = act_str(a, "label")
	}
	to := strings.to_lower(name)
	g, found := app.groups[to]
	if !found {
		append(fx, log_build(fmt.aprintf("no group named \"%s\"", name)))
		return
	}
	go_to(store, g, keep(store, to), act_str(nav, "type") == ">>", fx)
}

go_to :: proc(store: ^Store, g: ^Node, to: string, pop: bool, fx: ^Effects) {
	s := &store.state
	_, drawer := drawer_find(g)
	if note_kind(g) != "" {
		note_show(store, g, to, fx)
	} else if pop || drawer {
		if !list_has(s.pops, to) {
			append(&s.pops, to)
		}
	} else {
		// Switching screen from a drawer or pop-up closes it (M3: a drawer
		// closes on pick).
		clear(&s.pops)
		append(&s.stack, s.page)
		s.page = to
	}
}

back_act :: proc(app: ^App, store: ^Store, a: Value, env: Env, fx: ^Effects) {
	s := &store.state
	switch {
	case s.full != "":
		s.full = ""
	case env.controlled:
		b := obj_copy(a.(Obj) or_else obj_make())
		obj_set(&b, "nav", obj("type", "<"))
		told(b, fx)
	case len(s.pops) > 0:
		pop(&s.pops)
	case len(s.stack) > 0:
		s.page = pop(&s.stack)
	}
}

// note_show: a toast closes after "ts4" seconds; with no number after 4 s, or
// never if it has a button (Compose SnackbarDuration Short 4000 ms,
// Indefinite with an action).
note_show :: proc(store: ^Store, g: ^Node, p: string, fx: ^Effects) {
	s := &store.state
	if note_kind(g) == "banner" {
		if !list_has(s.banners, p) {
			append(&s.banners, p)
		}
		return
	}
	s.seq += 1
	s.toast = p
	m, _ := mod_find(g, "ts")
	ms := m.num * 1000 if m.num != 0 else 0 if len(g.children) > 0 else 4000
	if ms != 0 {
		close := obj("t", "closeNote", "p", p, "id", s.seq)
		append(fx, obj("type", "timer", "ms", ms, "action", close))
	}
}

note_close :: proc(store: ^Store, p: string, id: f64) {
	s := &store.state
	if s.toast == p && (id == 0 || int(id) == s.seq) {
		s.toast = ""
	}
	list_drop(&s.banners, p)
}

// nav_act: the app says where it is (controlled mode): screen, stack,
// pop-ups, banners, toast.
nav_act :: proc(app: ^App, store: ^Store, a: Value) {
	s := &store.state
	if page := strings.to_lower(act_str(a, "page")); page in app.groups {
		s.page = keep(store, page)
	}
	if v, ok := act_get(a, "stack"); ok && v != nil {
		names_keep(store, app, &s.stack, v)
	}
	pops, _ := act_get(a, "pops")
	names_keep(store, app, &s.pops, pops)
	if v, ok := act_get(a, "banners"); ok && v != nil {
		names_keep(store, app, &s.banners, v)
	}
	if _, ok := act_get(a, "toast"); ok {
		toast := strings.to_lower(act_str(a, "toast"))
		s.toast = keep(store, toast) if toast in app.groups else ""
	}
}

// names_keep: a list of group names, lower case, only those that exist.
names_keep :: proc(store: ^Store, app: ^App, into: ^[dynamic]string, v: Value) {
	clear(into)
	l, _ := v.(List)
	for x in l {
		name := strings.to_lower(value_string(x))
		if name in app.groups {
			append(into, keep(store, name))
		}
	}
}
