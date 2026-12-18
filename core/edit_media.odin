package core

// Edit builders for library files: images as layers, sounds, removing
// what no cut uses.

// layers_from_images_create is "Add images, as layers": one new layer per
// image (the last one on top), each showing its image from rel in the cut.
layers_from_images_create :: proc(p: ^Project, images: []Id, names: []string, cut: Id, rel: int, allocator := context.allocator) -> []Op {
	ops := make([dynamic]Op, 0, 2 * len(images), allocator)
	ids := p.next_id
	for img, i in images {
		l := layer_create(id_create(&ids), f32(p.width) / 2, f32(p.height) / 2)
		l.name = names[i]
		append(&ops, set_op_build(l))
		append(&ops, set_op_build(Swap{id = id_create(&ids), cut = cut, layer = l.id, rel = rel, image = img}))
	}
	return ops[:]
}

// sound_add: a sound that starts at rel in the cut, at full gain.
sound_add :: proc(p: ^Project, media, cut: Id, rel, length: int, allocator := context.allocator) -> []Op {
	s := Sound{id = p.next_id, cut = cut, media = media, rel = rel, length = max(length, 1), gain = 1}
	return slice_build(set_op_build(s), allocator)
}

// media_unused_list: library items no swap and no sound names.
media_unused_list :: proc(p: ^Project, allocator := context.allocator) -> []Media {
	used := make(map[Id]bool, len(p.swaps) + len(p.sounds), context.temp_allocator)
	for s in p.swaps {
		used[s.image] = true
	}
	for s in p.sounds {
		used[s.media] = true
	}
	out := make([dynamic]Media, 0, len(p.media), allocator)
	for m in p.media {
		if !used[m.id] {
			append(&out, m)
		}
	}
	return out[:]
}

// records_delete: the records go. Library items: their files stay (the
// shell moves them out of the live folder first, or the next scan adds
// them again).
records_delete :: proc(items: []$T, allocator := context.allocator) -> []Op {
	ops := make([]Op, len(items), allocator)
	for m, i in items {
		ops[i] = Op{kind = .Delete, rec = m}
	}
	return ops
}
