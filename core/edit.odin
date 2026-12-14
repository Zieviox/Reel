package core

// Edit builders read the project and return the Ops for one user action.
// Nothing changes until the shell gives the Ops to edit_apply.

// New cuts last 2 seconds (a setting later; Gtex accepted 2 s).
CUT_SECONDS_DEFAULT :: 2

key_set :: proc(p: ^Project, q: Key_Query, rel: int, value: f32, allocator := context.allocator) -> []Op {
	i := key_at_find(p, q, rel)
	if i >= 0 {
		k := p.keys[i]
		k.value = value
		return slice_build(set_op_build(k), allocator)
	}
	k := Key{id = p.next_id, cut = q.cut, target = q.target, prop = q.prop, rel = rel, value = value}
	return slice_build(set_op_build(k), allocator)
}

swap_set :: proc(p: ^Project, cut, layer: Id, rel: int, image: Id, allocator := context.allocator) -> []Op {
	i := swap_at_find(p, cut, layer, rel)
	if i >= 0 {
		s := p.swaps[i]
		s.image = image
		return slice_build(set_op_build(s), allocator)
	}
	s := Swap{id = p.next_id, cut = cut, layer = layer, rel = rel, image = image}
	return slice_build(set_op_build(s), allocator)
}

cut_wait_set :: proc(p: ^Project, index: int, wait: bool, allocator := context.allocator) -> []Op {
	c := p.cuts[index]
	c.wait = wait
	return slice_build(set_op_build(c), allocator)
}

cut_length_set :: proc(p: ^Project, index, length: int, allocator := context.allocator) -> []Op {
	c := p.cuts[index]
	c.length = max(length, 1)
	return slice_build(set_op_build(c), allocator)
}

cut_move :: proc(p: ^Project, from, to: int, allocator := context.allocator) -> []Op {
	return slice_build(set_op_build(p.cuts[from], to), allocator)
}

// clip_end_set moves the end handle of the clip that starts at cut `first`
// to the end of cut `last`: the cuts between stop waiting, `last` waits.
clip_end_set :: proc(p: ^Project, first, last: int, allocator := context.allocator) -> []Op {
	ops := make([dynamic]Op, 0, last - first + 1, allocator)
	for i in first ..= last {
		c := p.cuts[i]
		wait := i == last
		if c.wait != wait {
			c.wait = wait
			append(&ops, set_op_build(c))
		}
	}
	return ops[:]
}

slice_build :: proc(op: Op, allocator := context.allocator) -> []Op {
	ops := make([]Op, 1, allocator)
	ops[0] = op
	return ops
}

// cuts_from_images_create is "Add images, as cuts": one cut per image, all
// on one layer in the middle of the frame. New projects take the size of
// the first image (set by the shell before this call).
cuts_from_images_create :: proc(p: ^Project, images: []Id, allocator := context.allocator) -> []Op {
	ops := make([dynamic]Op, 0, 2 * len(images) + 1, allocator)
	ids := p.next_id
	layer := Id(0)
	if len(p.layers) > 0 {
		layer = p.layers[len(p.layers) - 1].id
	} else {
		layer = id_create(&ids)
		l := layer_create(layer, f32(p.width) / 2, f32(p.height) / 2)
		l.name = "Picture"
		append(&ops, set_op_build(l))
	}
	for img in images {
		cut := Cut{id = id_create(&ids), length = CUT_SECONDS_DEFAULT * p.fps, wait = true}
		append(&ops, set_op_build(cut))
		append(&ops, set_op_build(Swap{id = id_create(&ids), cut = cut.id, layer = layer, image = img}))
	}
	return ops[:]
}
