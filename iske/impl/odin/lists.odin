package iske

import "core:fmt"

// Lists, folding groups, reusable pieces, U inputs and "A | B" splits
// (impl/js/src/lists.js).

// Item: one row of a list: a line of the layout, or an item of the data.
Item :: struct {
	node:      ^Node,
	item:      Value,
	i:         int,
	id:        Value,
	item_path: []Step,
}

// List_Cx: what every row of one list needs.
List_Cx :: struct {
	k:          string,
	sel:        List,
	selectable: bool,
	selecting:  bool,
	movable:    bool,
	lift:       bool,
	arrows:     bool,
	pick:       Maybe(Pick),
}

// item_id: an object item is known by its JSON, a missing one by its place.
item_id :: proc(item: Value, i: int) -> Value {
	#partial switch x in item {
	case Obj, List:
		return json_format(x)
	case nil:
		return "null"
	}
	return value_string(item)
}

// items_list: a list repeats per item when its title is data (@BLOCKS L),
// otherwise its children are the rows.
items_list :: proc(n: ^Node, cx: Cx) -> (items: []Item, path: []Step) {
	if n.title_ref == "" {
		items = make([]Item, len(n.children))
		for c, i in n.children {
			items[i] = {node = c, i = i, id = f64(i)}
		}
		return
	}
	r := cx_ref(cx, n.title_ref)
	arr, ok := ref_value(r, cx).(List)
	if !ok {
		cx_warn(cx, fmt.aprintf("line %d: %s is not a list in the data", n.line, n.title_ref))
		return
	}
	if x, has := r.?; has && !x.is_value {
		path = x.path
	}
	items = make([]Item, len(arr))
	for v, i in arr {
		items[i] = {item = v, i = i, id = item_id(v, i)}
		items[i].item_path = path_join(path, i) if path != nil else nil
	}
	return
}

list_order :: proc(n: ^Node, k: string, count: int, cx: Cx) -> []int {
	if saved, ok := cx.state.order[k]; ok && n.title_ref == "" && len(saved) == count {
		return saved
	}
	out := make([]int, count)
	for i in 0 ..< count {
		out[i] = i
	}
	return out
}

// tree_mark: an expandable that is itself a list's item (a folder in a list
// of folders) is a tree item, not a section header.
tree_mark :: proc(v: Value) -> Value {
	o, ok := v.(Obj)
	if !ok {
		return v
	}
	if obj_str(o, "t") == "expand" {
		out := obj_copy(o)
		obj_set(&out, "tree", true)
		return out
	}
	kids, _ := obj_get(o, "kids")
	cap, _ := obj_get(o, "cap")
	if l, is_l := kids.(List); obj_str(o, "t") == "group" && !truthy(cap) && is_l && len(l) == 1 {
		out := obj_copy(o)
		obj_set(&out, "kids", List_of(tree_mark(l[0])))
		return out
	}
	return v
}

List_of :: proc(vals: ..Value) -> List {
	out := make(List, len(vals))
	copy(out[:], vals)
	return out
}

row_build :: proc(n: ^Node, cx: Cx, it: Item, L: List_Cx, pos: int) -> Value {
	cx2 := cx
	if n.title_ref != "" {
		cx2.scope = Scope{params = cx.scope.params, item_path = it.item_path}
	}
	cx2.key = fmt.aprintf("%s|%d", L.k, it.i)
	cx2.part, cx2.head_parts, cx2.pick = -1, nil, L.pick
	cx2.inh = n if n.inh_input != "" else nil
	kids := make(List)
	for c in row_lines(n, it) {
		if v := tree_mark(render(c, cx2)); v != nil {
			append(&kids, v)
		}
	}
	row := obj("k", cx2.key, "card", L.selectable || L.movable, "id", it.id, "check", check_build(L, it)).(Obj)
	move: Value = nil
	if L.movable {
		move = obj("pos", pos, "buttons", L.selecting || L.arrows, "handle", !L.selecting)
	}
	obj_set(&row, "move", move)
	lift_apply(&row, L, pos, kids)
	return row
}

// row_lines: the lines of one row: the line itself, the lines under a data
// list, or (a data list with none) a line titled by the item.
row_lines :: proc(n: ^Node, it: Item) -> []^Node {
	if n.title_ref != "" && len(n.children) > 0 {
		return n.children[:]
	}
	out := make([]^Node, 1)
	out[0] = it.node
	if n.title_ref != "" {
		out[0] = node_new(n.line)
		out[0].title = value_string(it.item)
	}
	return out
}

check_build :: proc(L: List_Cx, it: Item) -> Value {
	if !L.selecting {
		return nil
	}
	on := false
	for id in L.sel {
		on = on || value_equal(id, it.id)
	}
	return obj("on", on, "change", obj("t", "sel", "k", L.k, "id", it.id))
}

// lift_apply: any "m" list drags on press and hold. The row's own hold action
// (U hold, or its tooltip) moves to the row: it runs when the hold lets go
// without moving.
lift_apply :: proc(row: ^Obj, L: List_Cx, pos: int, kids: List) {
	if !L.lift || len(kids) == 0 {
		obj_set(row, "kids", kids)
		if L.lift {
			obj_set(row, "lift", obj("pos", pos))
		}
		return
	}
	top := kids[0].(Obj) or_else {}
	first, lone := lone_get(top)
	on := obj_sub(first, "on")
	hold, has_hold := obj_get(on, "hold")
	if !has_hold || hold == nil {
		obj_set(row, "kids", kids)
		obj_set(row, "lift", obj("pos", pos))
		return
	}
	obj_delete(&on, "hold")
	bare := obj_copy(first)
	obj_set(&bare, "on", on)
	new_top: Obj = bare
	if lone {
		new_top = obj_copy(top)
		obj_set(&new_top, "kids", List_of(bare))
	}
	out := List_of(new_top)
	append(&out, ..kids[1:])
	obj_set(row, "kids", out)
	obj_set(row, "lift", obj("pos", pos, "hold", hold, "from", obj_str(first, "k")))
}

// lone_get: a reusable piece's group of one line counts as that line.
lone_get :: proc(top: Obj) -> (first: Obj, lone: bool) {
	inner, _ := obj_get(top, "kids")
	list, _ := inner.(List)
	lone = obj_str(top, "t") == "group" && !obj_truthy(top, "cap") && len(list) == 1
	first = top
	if lone {
		first = list[0].(Obj) or_else {}
	}
	return
}

obj_truthy :: proc(o: Obj, key: string) -> bool {
	v, _ := obj_get(o, key)
	return truthy(v)
}

// flow_set: which way a list scrolls: "-- sv" down (the default), "-- sh"
// across, "-- shv" a grid filled across first, "-- svh" down first.
flow_set :: proc(o: ^Obj, n: ^Node) {
	switch {
	case mod_has(n, "shv"):
		obj_set(o, "flow", "grid")
	case mod_has(n, "svh"):
		obj_set(o, "flow", "grid down")
	case mod_has(n, "sh"):
		obj_set(o, "flow", "across")
	}
}


list_body :: proc(n: ^Node, cx: Cx, k: string) -> Obj {
	items, path := items_list(n, cx)
	order := list_order(n, k, len(items), cx)
	L := list_cx_build(n, cx, k, items)
	m: Mod
	for x in n.mods {
		if x.id == "m" && x.num != 0 && m.id == "" {
			m = x
		}
	}
	group := number_format(m.num) if m.id != "" && path != nil else ""
	cx.out.lists[k] = {path, order, group}
	o := obj("t", "list", "k", k, "look", look_build(cx, n.k_s, n.line, "L"), "drop", str_or_nil(group)).(Obj)
	flow_set(&o, n)
	select: Value = nil
	if L.selectable {
		select = obj("selecting", L.selecting, "count", len(L.sel), "toggle", obj("t", "selMode", "k", k))
	}
	obj_set(&o, "select", select)
	rows := make(List, len(order))
	for ii, pos in order {
		rows[pos] = row_build(n, cx, items[ii], L, pos)
	}
	obj_set(&o, "rows", rows)
	return o
}

// list_cx_build: selection (-- k), moving (-- m, "m@DATA" only while the data
// holds) and pick-one (-- c). Plain m: arrows always (WCAG 2.5.7).
list_cx_build :: proc(n: ^Node, cx: Cx, k: string, items: []Item) -> List_Cx {
	L := List_Cx{k = k, selectable = mod_has(n, "k"), lift = mod_has(n, "m")}
	L.sel = make(List)
	chosen := cx.state.sel[k]
	for id in chosen {
		for it in items {
			if value_equal(it.id, id) {
				append(&L.sel, id)
				break
			}
		}
	}
	L.selecting = L.selectable && cx.state.sel_mode[k]
	L.movable = L.lift && all_hold(n, "m", cx.scope, cx_data(cx))
	special := false
	for x in n.mods {
		special = special || (x.id == "m" && (x.num != 0 || x.src != ""))
	}
	L.arrows = L.movable && !L.selectable && !special
	if mod_has(n, "c") {
		pr := cx_ref(cx, n.refs[len(n.refs) - 1]) if len(n.refs) > 0 else nil
		L.pick = Pick{k, pr, n.dir}
	}
	return L
}

str_or_nil :: proc(s: string) -> Value {
	return s if s != "" else nil
}

list_render :: proc(n: ^Node, cx: Cx) -> Value {
	k := key_build(n, cx)
	if mod_has(n, "ct") {
		return tabs_render(n, cx, k, "tabs")
	}
	if mod_has(n, "cd") {
		return dropdown_render(n, cx, k)
	}
	cap := refs_fill(n.title, cx) if n.title_ref != "" else label_get(n, cx)
	cx2 := cx
	cx2.head_parts = nil
	if !mod_has(n, "e") && !mod_has(n, "ec") {
		tools := head_parts_render(cx)
		body := list_body(n, cx2, k)
		obj_set(&body, "cap", str_or_nil(cap))
		if len(tools) > 0 {
			obj_set(&body, "capTools", tools)
		}
		return body
	}
	return list_folding_render(n, cx, cx2, k, cap)
}

// list_folding_render: an expandable list: its header row folds the rows;
// they play "expand" as they show.
list_folding_render :: proc(n: ^Node, cx, cx2: Cx, k, cap: string) -> Value {
	ex := expand_build(n, cx, cap, nil, cx)
	open := obj_truthy(ex, "open")
	body: Obj
	if open {
		body = list_body(n, cx2, k)
	} else {
		body = obj("t", "list", "k", k, "look", nil, "drop", nil, "select", nil, "rows", make(List)).(Obj)
	}
	rows, _ := obj_get(body, "rows")
	moving := make(List)
	for r in rows.(List) {
		x := obj_copy(r.(Obj))
		obj_set(&x, "motion", obj("enter", "expand", "exit", "expand"))
		append(&moving, x)
	}
	obj_set(&body, "rows", moving)
	head := obj_make()
	for key in ([]string{"label", "iconOnly", "open", "tools", "toggle"}) {
		v, _ := obj_get(ex, key)
		obj_set(&head, key, v)
	}
	obj_set(&body, "head", head)
	return body
}

// head_parts_render: the "|" parts after a caption or a header line, as
// parts 1, 2 ... of that line.
head_parts_render :: proc(cx: Cx) -> List {
	out := make(List)
	for p, i in cx.head_parts {
		cx2 := cx
		cx2.head_parts, cx2.part = nil, i + 1
		if v := render(p, cx2); v != nil {
			append(&out, v)
		}
	}
	return out
}
