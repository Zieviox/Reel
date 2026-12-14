package tests

import "core:testing"
import core "../core"

@(test)
subtitle_add_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	ops := core.subtitle_add(&p, 4, 3, "Hello", "Ann", context.temp_allocator)
	core.ops_apply(&p, ops, context.temp_allocator)
	testing.expect_value(t, len(p.subtitles), 1)
	s := p.subtitles[0]
	testing.expect(t, s.cut == 4 && s.rel_in == 3 && s.rel_out == 10, "from rel to the cut end")
	testing.expect_value(t, s.speaker, "Ann")
}

@(test)
layer_add_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	core.ops_apply(&p, core.layer_add(&p, 9, 3, 0, "Face", context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.layers), 2)
	l := p.layers[1]
	testing.expect(t, l.name == "Face" && l.x == 50 && l.y == 25, "named, in the middle")
	testing.expect_value(t, core.image_get(&p, 3, l.id, 5), core.Id(9))
}

@(test)
key_toggle_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	core.ops_apply(&p, core.key_toggle(&p, 3, core.CAMERA, 4, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.keys), 4)
	zoom := core.value_get(&p, {3, core.CAMERA, .Cam_Zoom}, 4, 0)
	testing.expect(t, near(zoom, 1), "a new key keeps the value now")
	core.ops_apply(&p, core.key_toggle(&p, 3, core.CAMERA, 4, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.keys), 0)
	core.ops_apply(&p, core.key_toggle(&p, 3, 2, 4, context.temp_allocator), context.temp_allocator)
	testing.expect(t, len(p.keys) == 1 && p.keys[0].prop == .Opacity, "a layer key is opacity")
}

@(test)
cut_delete_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	core.ops_apply(&p, core.subtitle_add(&p, 4, 0, "x", "", context.temp_allocator), context.temp_allocator)
	h: core.History
	defer core.history_delete(&h)
	core.edit_apply(&p, &h, core.cut_delete(&p, 1))
	testing.expect_value(t, len(p.cuts), 2)
	testing.expect(t, len(p.subtitles) == 0 && len(p.swaps) == 2, "its children go too")
	core.undo_apply(&p, &h)
	testing.expect(t, len(p.cuts) == 3 && len(p.subtitles) == 1 && len(p.swaps) == 3, "undo brings all back")
	testing.expect_value(t, p.cuts[1].id, core.Id(4))
}

@(test)
affine_invert_test :: proc(t: ^testing.T) {
	m := core.affine_apply(core.translation_build(5, -3), core.affine_apply(core.rotation_build(30), core.scaling_build(2)))
	q := core.affine_point_apply(m, 7, 11)
	back := core.affine_point_apply(core.affine_invert(m), q.x, q.y)
	testing.expect(t, near(back.x, 7) && near(back.y, 11), "invert undoes the transform")
}
