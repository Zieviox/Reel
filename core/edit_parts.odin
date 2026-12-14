package core

// Edit builders for the editor's toolbar: subtitles, layers, keys, deletes.

CAMERA_PROPS :: [4]Prop{.Cam_X, .Cam_Y, .Cam_Zoom, .Cam_Rot}

// subtitle_add: a subtitle from rel to the end of the cut (visible at the
// click; design/0-ux-plan.md section 10).
subtitle_add :: proc(p: ^Project, cut: Id, rel: int, text, speaker: string, allocator := context.allocator) -> []Op {
	i := cut_index_find(p, cut)
	if i < 0 {
		return nil
	}
	rel_out := max(p.cuts[i].length, rel + 1)
	s := Subtitle{id = p.next_id, cut = cut, rel_in = rel, rel_out = rel_out, text = text, speaker = speaker}
	return slice_build(set_op_build(s), allocator)
}

// layer_add: a new top layer in the middle of the frame that shows image
// from rel in the cut on.
layer_add :: proc(p: ^Project, image, cut: Id, rel: int, name: string, allocator := context.allocator) -> []Op {
	ids := p.next_id
	l := layer_create(id_create(&ids), f32(p.width) / 2, f32(p.height) / 2)
	l.name = name
	s := Swap{id = id_create(&ids), cut = cut, layer = l.id, rel = rel, image = image}
	ops := make([]Op, 2, allocator)
	ops[0], ops[1] = set_op_build(l), set_op_build(s)
	return ops
}

// key_toggle: a key at rel on target: with a key there (any prop), all of
// the target's keys at rel go; else a key for each prop with its value now.
key_toggle :: proc(p: ^Project, cut, target: Id, rel: int, allocator := context.allocator) -> []Op {
	props := target_props_get(target)
	ops := make([dynamic]Op, 0, len(props), allocator)
	for prop in props {
		if i := key_at_find(p, {cut, target, prop}, rel); i >= 0 {
			append(&ops, Op{kind = .Delete, rec = p.keys[i]})
		}
	}
	if len(ops) > 0 {
		return ops[:]
	}
	ids := p.next_id
	for prop in props {
		q := Key_Query{cut, target, prop}
		v := value_get(p, q, f32(rel), prop_default_get(p, target, prop))
		append(&ops, set_op_build(Key{id = id_create(&ids), cut = cut, target = target, prop = prop, rel = rel, value = v, ease = .Ease_In_Out}))
	}
	return ops[:]
}

target_props_get :: proc(target: Id) -> []Prop {
	@(static) cam := CAMERA_PROPS
	@(static) layer := [1]Prop{.Opacity}
	return cam[:] if target == CAMERA else layer[:]
}

// prop_default_get: a prop's value without keys: the camera at the frame
// centre, zoom 1, no roll; a layer's own opacity.
prop_default_get :: proc(p: ^Project, target: Id, prop: Prop) -> f32 {
	switch prop {
	case .Cam_X:
		return f32(p.width) / 2
	case .Cam_Y:
		return f32(p.height) / 2
	case .Cam_Zoom:
		return 1
	case .Cam_Rot:
		return 0
	case .Opacity:
		if i := table_index_find(p.layers[:], target); i >= 0 {
			return p.layers[i].opacity
		}
	}
	return 1
}

// cut_delete: the cut and everything it owns (keys, swaps, subtitles,
// sounds). The last cut stays (a project has at least one).
cut_delete :: proc(p: ^Project, index: int, allocator := context.allocator) -> []Op {
	if len(p.cuts) <= 1 {
		return nil
	}
	id := p.cuts[index].id
	ops := make([dynamic]Op, allocator)
	children_delete_build(p.keys[:], id, &ops)
	children_delete_build(p.swaps[:], id, &ops)
	children_delete_build(p.subtitles[:], id, &ops)
	children_delete_build(p.sounds[:], id, &ops)
	append(&ops, Op{kind = .Delete, rec = p.cuts[index]})
	return ops[:]
}

children_delete_build :: proc(table: []$T, cut: Id, ops: ^[dynamic]Op) {
	for r in table {
		if r.cut == cut {
			append(ops, Op{kind = .Delete, rec = r})
		}
	}
}
