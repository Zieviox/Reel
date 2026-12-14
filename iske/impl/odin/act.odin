package iske

import "base:runtime"
import "core:strings"

// act: one action in; the store changes and effects come out
// (impl/js/src/act.js). Around the reducer it applies the rules that span
// lines: tooltip mode, toast buttons, menus that close, and following a
// list's end. Effects are in the scratch allocator.

// TAPS: what tooltip mode turns into explanations.
TAPS := []string{"go", "run", "press", "set", "pick", "chip", "open", "sel", "selMode", "move", "moveAcross"}

act :: proc(app: ^App, store: ^Store, action: Value, env := Env{}, scratch := context.temp_allocator) -> Effects {
	fx := make(Effects, scratch)
	before := view(app, store, env, scratch)
	a := intercept(store, action, scratch)
	t := act_str(a, "t")
	if word_in(t, TAPS) && off_is(before, a) {
		append(&fx, log_build("off: the line is turned off"))
		return fx
	}
	reduce(app, store, a, env, &fx)
	ignored := make(Effects, scratch)
	if then := act_str(a, "then"); then != "" {
		reduce(app, store, obj("t", then), env, &ignored)
	}
	if note := note_of(a); note != "" {
		note_close(store, note, 0)
	}
	// A tap that carries close (a dropdown's menu action) also folds that menu.
	if close := act_str(a, "close"); close != "" && store.state.open[close] {
		store.state.open[close] = false
	}
	settle(app, store, before, env, scratch, &fx)
	return fx
}

// intercept: in tooltip mode a tap shows the line's rich tooltip; "Do it"
// then runs what was tapped.
intercept :: proc(store: ^Store, a: Value, scratch: runtime.Allocator) -> Value {
	context.allocator = scratch
	t := act_str(a, "t")
	from := act_str(a, "from")
	if store.state.tip_mode && word_in(t, TAPS) && from != "" && !act_bool(a, "pass") {
		inner := obj_copy(a.(Obj))
		obj_set(&inner, "pass", true)
		return obj("t", "tip", "k", from, "rich", true, "act", inner)
	}
	if t != "doIt" {
		return a
	}
	tip, ok := store.state.tip.?
	if !ok || tip.act == nil {
		return obj("t", "hideTip")
	}
	inner := obj_copy(value_clone(tip.act).(Obj))
	obj_set(&inner, "pass", true)
	obj_set(&inner, "then", "hideTip")
	return inner
}

// off_is: a tap from an off line ("-- of") does nothing, whoever sends it.
off_is :: proc(before: View, a: Value) -> bool {
	node, ok := before.out.by_key[act_str(a, "from")]
	return ok && obj_truthy(node, "off")
}

// note_of: a tap on a toast's or banner's button also closes it.
note_of :: proc(a: Value) -> string {
	from := act_str(a, "from")
	if !word_in(act_str(a, "t"), TAPS) || !strings.has_prefix(from, "note:") {
		return ""
	}
	rest := from[5:]
	bar := strings.index_byte(rest, '|')
	return rest[:bar] if bar > 0 else ""
}

// settle: "L -- ab": a list seen for the first time goes to its end; new rows
// follow only when the reader was at the end, otherwise they count as unseen.
settle :: proc(app: ^App, store: ^Store, before: View, env: Env, scratch: runtime.Allocator, fx: ^Effects) {
	after := view(app, store, env, scratch)
	follow := &store.state.follow
	for seen in after.out.follows {
		f, known := follow[seen.k]
		fresh := !known || !follows_has(before.out.follows[:], seen.k)
		grew := known && seen.n > f.n
		if fresh || (grew && f.low) {
			append(fx, obj("type", "scroll", "k", seen.k, "to", "end"))
		}
		next := Follow{seen.n, 0, true}
		if !fresh {
			next = {seen.n, f.unseen + (seen.n - f.n if grew && !f.low else 0), f.low}
		}
		key := seen.k if known else strings.clone(seen.k, store.alloc)
		follow[key] = next
	}
}

follows_has :: proc(list: []Follow_Seen, k: string) -> bool {
	for x in list {
		if x.k == k {
			return true
		}
	}
	return false
}
