package app

import core "../core"
import pf "../platform"
import tx "../text"

// bar_draw: the tucked-mode bar. Play/pause, time, seek bar with clip
// marks and small key marks, Auto toggle (filled when on, M3 toggle style).
bar_draw :: proc(a: ^App, l: Layout, dp: f32) {
	pf.rect_fill(&a.plat, l.bar, SURFACE)
	playing := a.play.playing && !a.play.waiting
	icon_draw(a, playing ? ICON_PAUSE : ICON_PLAY, l.play, dp, ON_SURFACE)
	length := core.project_length_get(&a.project)
	label := time_format(int(a.play.t), a.project.fps)
	px := int(LABEL_DP * dp)
	_, th := tx.text_measure(&a.text, .Body, px, label)
	tx.text_draw(&a.text, .Body, px, label, l.time.x + 4 * dp, l.time.y + (l.time.h - th) / 2, ON_VARIANT)
	track_draw(a, l.track, dp, length)
	if a.play.auto {
		circle_fill(a, l.auto.x + l.auto.w / 2, l.auto.y + l.auto.h / 2, 20 * dp, PRIMARY)
	}
	icon_draw(a, ICON_AUTO, l.auto, dp, a.play.auto ? ON_PRIMARY : ON_SURFACE)
	if !a.player {
		icon_draw(a, ICON_BACK, l.back, dp, ON_SURFACE)
	}
}

// track_draw follows the M3 slider: 16 dp track, 4 x 44 dp handle.
track_draw :: proc(a: ^App, r: pf.Rect, dp: f32, length: int) {
	th := TRACK_DP * dp
	cy := r.y + r.h / 2
	x := track_x_get(r, a.play.t, length)
	pf.rect_fill(&a.plat, {r.x, cy - th / 2, r.w, th}, TRACK_OFF)
	pf.rect_fill(&a.plat, {r.x, cy - th / 2, x - r.x, th}, PRIMARY)
	clip_marks_draw(a, r, dp, length)
	key_marks_draw(a, r, dp, length)
	hw, hh := HANDLE_W_DP * dp, HANDLE_H_DP * dp
	pf.rect_fill(&a.plat, {x - hw / 2, cy - hh / 2, hw, hh}, PRIMARY)
}

// clip_marks_draw: a gap in the track at each click point (clip end).
clip_marks_draw :: proc(a: ^App, r: pf.Rect, dp: f32, length: int) {
	clips := core.clips_get(&a.project, context.temp_allocator)
	th := TRACK_DP * dp
	for c, i in clips {
		if i == len(clips) - 1 {
			break
		}
		x := track_x_get(r, f64(c.end), length)
		pf.rect_fill(&a.plat, {x - dp, r.y + r.h / 2 - th / 2, 2 * dp, th}, SURFACE)
	}
}

// key_marks_draw: a small diamond for every key and swap, one per pixel
// column at most, so a long animatic stays cheap to draw.
key_marks_draw :: proc(a: ^App, r: pf.Rect, dp: f32, length: int) {
	starts := core.cut_starts_build(&a.project, context.temp_allocator)
	used := make([]bool, int(r.w) + 1, context.temp_allocator)
	for k in a.project.keys {
		key_mark_draw(a, r, dp, length, f64(starts[k.cut] + k.rel), used)
	}
	for s in a.project.swaps {
		if s.rel > 0 {
			key_mark_draw(a, r, dp, length, f64(starts[s.cut] + s.rel), used)
		}
	}
}

key_mark_draw :: proc(a: ^App, r: pf.Rect, dp: f32, length: int, frame: f64, used: []bool) {
	x := track_x_get(r, frame, length)
	col := clamp(int(x - r.x), 0, len(used) - 1)
	if used[col] {
		return
	}
	used[col] = true
	s := 3 * dp
	cy := r.y + r.h / 2
	pf.shape_fill(&a.plat, [][2]f32{{x, cy - s}, {x + s, cy}, {x, cy + s}, {x - s, cy}}, ON_SURFACE)
}
