package core

// cut_add splits the cut under frame t into two cuts at t. The new boundary
// is a click point (one clip per cut is the default). Children at or after
// t move to the new cut; the new cut starts with the state at t.
cut_add :: proc(p: ^Project, t: int, allocator := context.allocator) -> []Op {
	ci, start, ok := cut_find(p, t)
	rel := t - start
	if !ok || rel <= 0 || rel >= p.cuts[ci].length {
		return nil
	}
	old := p.cuts[ci]
	ids := p.next_id
	tail := Cut{id = id_create(&ids), length = old.length - rel, wait = old.wait}
	head := old
	head.length = rel
	head.wait = true
	ops := make([dynamic]Op, 0, 16, allocator)
	append(&ops, set_op_build(head), set_op_build(tail, ci + 1))
	end_keys_build(p, &ops, old.id, rel, &ids)
	state_copy_build(p, &ops, {old.id, f32(rel), rel}, tail.id, &ids)
	rel_children_move(p.keys[:], &ops, old.id, tail.id, rel)
	rel_children_move(p.swaps[:], &ops, old.id, tail.id, rel)
	rel_children_move(p.sounds[:], &ops, old.id, tail.id, rel)
	subtitles_split_build(p, &ops, old.id, tail.id, rel, &ids)
	return ops[:]
}

// cut_create adds a new cut after cut `after` (-1 = first). It starts with
// the end state of cut `after`, so only what differs needs a change.
cut_create :: proc(p: ^Project, after: int, allocator := context.allocator) -> []Op {
	ids := p.next_id
	c := Cut{id = id_create(&ids), length = CUT_SECONDS_DEFAULT * p.fps, wait = true}
	ops := make([dynamic]Op, 0, 8, allocator)
	append(&ops, set_op_build(c, after + 1))
	if after >= 0 {
		from := p.cuts[after]
		last := max(from.length - 1, 0)
		state_copy_build(p, &ops, {from.id, f32(last), -1}, c.id, &ids)
	}
	return ops[:]
}

id_create :: proc(ids: ^Id) -> Id {
	id := ids^
	ids^ += 1
	return id
}

// State_Source says where a new cut takes its start state from.
// skip_rel: keys and swaps exactly at this rel move instead (-1 = none).
State_Source :: struct {
	cut:      Id,
	rel:      f32,
	skip_rel: int,
}

state_copy_build :: proc(p: ^Project, ops: ^[dynamic]Op, src: State_Source, to: Id, ids: ^Id) {
	for q in key_queries_list(p, src.cut, context.temp_allocator) {
		if key_at_find(p, q, src.skip_rel) >= 0 {
			continue
		}
		keys := keys_list(p, q, context.temp_allocator)
		before, _ := keys_around_find(keys, src.rel)
		ease := before >= 0 ? keys[before].ease : Ease.Ease_In_Out
		v := keys_value_get(keys, src.rel, 0)
		k := Key{id = id_create(ids), cut = to, target = q.target, prop = q.prop, value = v, ease = ease}
		append(ops, set_op_build(k))
	}
	for l in p.layers {
		img := image_get(p, src.cut, l.id, int(src.rel))
		if img == EMPTY || swap_at_find(p, src.cut, l.id, src.skip_rel) >= 0 {
			continue
		}
		append(ops, set_op_build(Swap{id = id_create(ids), cut = to, layer = l.id, image = img}))
	}
}

// end_keys_build keeps motion that crosses the split point: the first part
// gets a key at its end with the value it had there.
end_keys_build :: proc(p: ^Project, ops: ^[dynamic]Op, cut: Id, rel: int, ids: ^Id) {
	for q in key_queries_list(p, cut, context.temp_allocator) {
		keys := keys_list(p, q, context.temp_allocator)
		before, after := keys_around_find(keys, f32(rel) - 0.5)
		if before < 0 || after < 0 {
			continue
		}
		v := keys_value_get(keys, f32(rel), 0)
		k := Key{id = id_create(ids), cut = cut, target = q.target, prop = q.prop, rel = rel, value = v}
		append(ops, set_op_build(k))
	}
}

// rel_children_move moves records (Key, Swap, Sound) at or after rel.
rel_children_move :: proc(table: []$T, ops: ^[dynamic]Op, from, to: Id, rel: int) {
	for r in table {
		if r.cut != from || r.rel < rel {
			continue
		}
		m := r
		m.cut = to
		m.rel -= rel
		append(ops, set_op_build(m))
	}
}

// subtitles_split_build moves subtitles after rel; one that spans rel is
// split in two, so the line shows on both sides of the new cut.
subtitles_split_build :: proc(p: ^Project, ops: ^[dynamic]Op, from, to: Id, rel: int, ids: ^Id) {
	for s in p.subtitles {
		if s.cut != from || s.rel_out <= rel {
			continue
		}
		m := s
		m.cut = to
		m.rel_in = max(s.rel_in - rel, 0)
		m.rel_out = s.rel_out - rel
		if s.rel_in < rel {
			m.id = id_create(ids)
			head := s
			head.rel_out = rel
			append(ops, set_op_build(head))
		}
		append(ops, set_op_build(m))
	}
}

key_queries_list :: proc(p: ^Project, cut: Id, allocator := context.allocator) -> []Key_Query {
	seen := make(map[Key_Query]bool, 16, context.temp_allocator)
	out := make([dynamic]Key_Query, 0, 8, allocator)
	for k in p.keys {
		q := Key_Query{k.cut, k.target, k.prop}
		if k.cut == cut && !seen[q] {
			seen[q] = true
			append(&out, q)
		}
	}
	return out[:]
}

key_at_find :: proc(p: ^Project, q: Key_Query, rel: int) -> int {
	for k, i in p.keys {
		if k.cut == q.cut && k.target == q.target && k.prop == q.prop && k.rel == rel {
			return i
		}
	}
	return -1
}

swap_at_find :: proc(p: ^Project, cut, layer: Id, rel: int) -> int {
	for s, i in p.swaps {
		if s.cut == cut && s.layer == layer && s.rel == rel {
			return i
		}
	}
	return -1
}
