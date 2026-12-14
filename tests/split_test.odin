package tests

import "core:slice"
import "core:testing"
import core "../core"

// split_project_build: cut 3 with a camera move across frame 4, a swap at 6,
// a subtitle 2..8 and a sound at 5.
split_project_build :: proc() -> core.Project {
	p := project_build()
	append(&p.keys, core.Key{id = 50, cut = 3, prop = .Cam_X, rel = 0, value = 50, ease = .Linear})
	append(&p.keys, core.Key{id = 51, cut = 3, prop = .Cam_X, rel = 8, value = 58, ease = .Linear})
	append(&p.swaps, core.Swap{id = 52, cut = 3, layer = 2, rel = 6, image = 9})
	append(&p.subtitles, core.Subtitle{id = 53, cut = 3, rel_in = 2, rel_out = 8, text = "Hi"})
	append(&p.sounds, core.Sound{id = 54, cut = 3, media = 20, rel = 5, length = 3, gain = 1})
	return p
}

Look :: struct {
	cam_x: f32,
	image: core.Id,
	text:  string,
}

look_get :: proc(p: ^core.Project, at: f64) -> Look {
	f := core.frame_build(p, at, context.temp_allocator)
	text := ""
	for s in p.subtitles {
		if s.id == f.subtitle {
			text = s.text
		}
	}
	return Look{cam_x = f.camera.x, image = f.layers[0].image, text = text}
}

@(test)
cut_add_keeps_look_test :: proc(t: ^testing.T) {
	p := split_project_build()
	defer core.project_delete(&p)
	before: [30]Look
	for i in 0 ..< 30 {
		before[i] = look_get(&p, f64(i))
	}
	core.ops_apply(&p, core.cut_add(&p, 4, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.cuts), 4)
	testing.expect_value(t, p.cuts[0].length, 4)
	testing.expect_value(t, p.cuts[1].length, 6)
	for i in 0 ..< 30 {
		a := look_get(&p, f64(i))
		ok := near(a.cam_x, before[i].cam_x) && a.image == before[i].image && a.text == before[i].text
		testing.expectf(t, ok, "frame %d: %v, was %v", i, a, before[i])
	}
	sounds := core.sounds_find(&p, 6, context.temp_allocator)
	testing.expect(t, len(sounds) == 1 && sounds[0].offset == 1, "sound moved with the cut")
}

@(test)
cut_add_undo_test :: proc(t: ^testing.T) {
	p := split_project_build()
	defer core.project_delete(&p)
	keys := slice.clone(p.keys[:], context.temp_allocator)
	cuts := slice.clone(p.cuts[:], context.temp_allocator)
	subs := slice.clone(p.subtitles[:], context.temp_allocator)
	h: core.History
	defer core.history_delete(&h)
	core.edit_apply(&p, &h, core.cut_add(&p, 4))
	testing.expect(t, core.undo_apply(&p, &h), "undo works")
	testing.expect(t, slice.equal(p.keys[:], keys), "keys restored")
	testing.expect(t, slice.equal(p.cuts[:], cuts), "cuts restored")
	testing.expect(t, slice.equal(p.subtitles[:], subs), "subtitles restored")
	testing.expect(t, core.redo_apply(&p, &h), "redo works")
	testing.expect_value(t, len(p.cuts), 4)
}

@(test)
cut_add_edges_test :: proc(t: ^testing.T) {
	p := split_project_build()
	defer core.project_delete(&p)
	testing.expect_value(t, len(core.cut_add(&p, 0, context.temp_allocator)), 0)
	testing.expect_value(t, len(core.cut_add(&p, 10, context.temp_allocator)), 0)
}
