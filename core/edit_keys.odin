package core

// Edit builders for a key the person picked on the Timeline. A key is
// shown as one diamond for all the target's props at that time (the
// camera has four), so each builder changes the whole group.

// key_group_list: the keys with the same cut, target and rel as key id.
key_group_list :: proc(p: ^Project, id: Id, allocator := context.allocator) -> []Key {
	i := table_index_find(p.keys[:], id)
	if i < 0 {
		return nil
	}
	k := p.keys[i]
	out := make([dynamic]Key, 0, 4, allocator)
	for o in p.keys {
		if o.cut == k.cut && o.target == k.target && o.rel == k.rel {
			append(&out, o)
		}
	}
	return out[:]
}

key_ease_set :: proc(p: ^Project, id: Id, ease: Ease, allocator := context.allocator) -> []Op {
	group := key_group_list(p, id, context.temp_allocator)
	ops := make([]Op, len(group), allocator)
	for k, i in group {
		n := k
		n.ease = ease
		ops[i] = set_op_build(n)
	}
	return ops
}

// key_group_move: the group by frames, inside its cut; nothing when a
// key of the target is already there.
key_group_move :: proc(p: ^Project, id: Id, by: int, allocator := context.allocator) -> []Op {
	group := key_group_list(p, id, context.temp_allocator)
	if len(group) == 0 {
		return nil
	}
	k := group[0]
	c := cut_index_find(p, k.cut)
	to := k.rel + by
	if c < 0 || to < 0 || to >= p.cuts[c].length || key_at_find(p, {k.cut, k.target, k.prop}, to) >= 0 {
		return nil
	}
	ops := make([]Op, len(group), allocator)
	for g, i in group {
		n := g
		n.rel = to
		ops[i] = set_op_build(n)
	}
	return ops
}
