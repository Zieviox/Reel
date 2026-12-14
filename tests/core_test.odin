package tests

import "core:testing"
import core "../core"

// project_build: 3 cuts of 10 frames at 10 fps, a 100x50 frame,
// two 20x10 images (ids 1, 9), a sound (id 20), one layer (id 2) in the middle.
project_build :: proc() -> core.Project {
	p := core.project_create(10, 100, 50)
	append(&p.media, core.Media{id = 1, kind = .Image, name = "a", path = "a.png", w = 20, h = 10})
	append(&p.media, core.Media{id = 9, kind = .Image, name = "b", path = "b.png", w = 20, h = 10})
	append(&p.media, core.Media{id = 20, kind = .Sound, name = "rain", path = "rain.ogg"})
	hero := core.layer_create(2, 50, 25)
	hero.name = "Hero"
	append(&p.layers, hero)
	for id in 3 ..= 5 {
		append(&p.cuts, core.Cut{id = core.Id(id), length = 10, wait = true})
	}
	for id in 3 ..= 5 {
		append(&p.swaps, core.Swap{id = core.Id(id + 10), cut = core.Id(id), layer = 2, image = 1})
	}
	p.next_id = 100
	return p
}

near :: proc(a, b: f32) -> bool {
	return abs(a - b) < 1e-3
}

@(test)
ease_ends_test :: proc(t: ^testing.T) {
	for e in core.Ease {
		if e == .Hold {
			continue
		}
		testing.expect(t, near(core.ease_apply(e, 0), 0), "starts at 0")
		testing.expect(t, near(core.ease_apply(e, 1), 1), "ends at 1")
	}
	testing.expect(t, near(core.ease_apply(.Ease_In_Out, 0.5), 0.5), "in-out is symmetric")
	testing.expect(t, near(core.ease_apply(.Hold, 0.99), 0), "hold keeps the start value")
}

@(test)
ease_monotonic_test :: proc(t: ^testing.T) {
	for e in core.Ease {
		prev: f32 = -1
		for i in 0 ..= 200 {
			v := core.ease_apply(e, f32(i) / 200)
			testing.expectf(t, v >= prev - 1e-4, "%v goes back at step %d", e, i)
			prev = v
		}
	}
}

@(test)
clips_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	clips := core.clips_get(&p, context.temp_allocator)
	testing.expect_value(t, len(clips), 3)
	p.cuts[0].wait = false
	p.cuts[2].wait = false
	clips = core.clips_get(&p, context.temp_allocator)
	testing.expect_value(t, len(clips), 2)
	testing.expect_value(t, clips[0].count, 2)
	testing.expect_value(t, clips[0].end, 20)
	testing.expect_value(t, clips[1].end, 30)
}

@(test)
frame_rest_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	f := core.frame_build(&p, 0, context.temp_allocator)
	testing.expect_value(t, len(f.layers), 1)
	a := core.affine_point_apply(f.layers[0].place, 0, 0)
	b := core.affine_point_apply(f.layers[0].place, 20, 10)
	testing.expect(t, near(a.x, 40) && near(a.y, 20), "top left at 40,20")
	testing.expect(t, near(b.x, 60) && near(b.y, 30), "bottom right at 60,30")
}

@(test)
camera_depth_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	append(&p.keys, core.Key{id = 50, cut = 3, prop = .Cam_X, rel = 0, value = 50, ease = .Linear})
	append(&p.keys, core.Key{id = 51, cut = 3, prop = .Cam_X, rel = 10, value = 60, ease = .Linear})
	depths := [3]f32{1, 0.5, 0}
	shifts := [3]f32{-5, -2.5, 0}
	for d, i in depths {
		p.layers[0].depth = d
		f := core.frame_build(&p, 5, context.temp_allocator)
		testing.expect(t, near(f.camera.x, 55), "camera halfway")
		a := core.affine_point_apply(f.layers[0].place, 10, 5)
		testing.expectf(t, near(a.x, 50 + shifts[i]), "depth %v: x %v", d, a.x)
	}
}

@(test)
zoom_log_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	append(&p.keys, core.Key{id = 50, cut = 3, prop = .Cam_Zoom, rel = 0, value = 1, ease = .Linear})
	append(&p.keys, core.Key{id = 51, cut = 3, prop = .Cam_Zoom, rel = 10, value = 4, ease = .Linear})
	f := core.frame_build(&p, 5, context.temp_allocator)
	testing.expect(t, near(f.camera.zoom, 2), "half time = half the zoom ratio")
}

@(test)
swap_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	core.ops_apply(&p, core.swap_set(&p, 3, 2, 5, 9, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, core.frame_build(&p, 4, context.temp_allocator).layers[0].image, core.Id(1))
	testing.expect_value(t, core.frame_build(&p, 5, context.temp_allocator).layers[0].image, core.Id(9))
	core.ops_apply(&p, core.swap_set(&p, 3, 2, 5, core.EMPTY, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.swaps), 4)
	testing.expect_value(t, len(core.frame_build(&p, 5, context.temp_allocator).layers), 0)
}

@(test)
play_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	s := core.Play_State{playing = true}
	s = core.play_apply(&p, s, {dt = 0.5})
	testing.expect(t, s.t == 5 && s.playing, "plays on")
	s = core.play_apply(&p, s, {dt = 1})
	testing.expect(t, s.t == 9 && s.waiting, "waits on the last frame of clip 1")
	s = core.play_apply(&p, s, {dt = 1})
	testing.expect(t, s.t == 9, "a wait does not move")
	s = core.play_apply(&p, s, {click = true})
	testing.expect(t, s.t == 10 && s.playing, "click goes to clip 2")
	s = core.play_apply(&p, s, {back = true})
	testing.expect(t, s.t == 0, "back goes to clip 1")
	s.auto = true
	s = core.play_apply(&p, s, {dt = 2.5})
	testing.expect(t, s.t == 25 && s.playing, "auto plays through the click point")
	s = core.play_apply(&p, s, {dt = 1})
	testing.expect(t, s.t == 29 && s.finished, "finished at the end")
}

@(test)
sounds_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	append(&p.sounds, core.Sound{id = 60, cut = 0, rel = 0, length = 30, gain = 1})
	append(&p.sounds, core.Sound{id = 61, cut = 4, rel = 2, length = 20, gain = 1})
	got := core.sounds_find(&p, 15, context.temp_allocator)
	testing.expect_value(t, len(got), 2)
	testing.expect_value(t, got[0].offset, 15)
	testing.expect_value(t, got[1].offset, 3)
	testing.expect_value(t, len(core.sounds_find(&p, 11, context.temp_allocator)), 1)
}

@(test)
clip_end_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	h: core.History
	defer core.history_delete(&h)
	core.edit_apply(&p, &h, core.clip_end_set(&p, 0, 2))
	testing.expect_value(t, len(core.clips_get(&p, context.temp_allocator)), 1)
	core.edit_apply(&p, &h, core.clip_end_set(&p, 0, 0))
	testing.expect_value(t, len(core.clips_get(&p, context.temp_allocator)), 2)
	core.undo_apply(&p, &h)
	core.undo_apply(&p, &h)
	testing.expect_value(t, len(core.clips_get(&p, context.temp_allocator)), 3)
}

@(test)
cut_create_test :: proc(t: ^testing.T) {
	p := project_build()
	defer core.project_delete(&p)
	append(&p.keys, core.Key{id = 50, cut = 5, prop = .Cam_Zoom, rel = 3, value = 2})
	core.ops_apply(&p, core.swap_set(&p, 5, 2, 6, 9, context.temp_allocator), context.temp_allocator)
	core.ops_apply(&p, core.cut_create(&p, 2, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.cuts), 4)
	testing.expect_value(t, p.cuts[3].length, 20)
	f := core.frame_build(&p, 30, context.temp_allocator)
	testing.expect(t, near(f.camera.zoom, 2), "new cut keeps the zoom")
	testing.expect_value(t, f.layers[0].image, core.Id(9))
}

