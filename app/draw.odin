package app

import "core:math"
import core "../core"
import pf "../platform"
import tx "../text"

// Dark neutral look (design/0-ux-plan.md section 15); Iske default seeds.
BACK :: pf.Color{0, 0, 0, 1}
SURFACE :: pf.Color{0.090, 0.094, 0.114, 1} // #17181d
ON_SURFACE :: pf.Color{0.90, 0.89, 0.88, 1}
ON_VARIANT :: pf.Color{0.56, 0.55, 0.52, 1} // #8f8b85
TRACK_OFF :: pf.Color{0.24, 0.24, 0.27, 1}
PRIMARY :: pf.Color{0.941, 0.627, 0.408, 1} // #f0a068
ON_PRIMARY :: pf.Color{0.20, 0.10, 0.02, 1}

ICON_PLAY :: ""
ICON_PAUSE :: ""
ICON_BACK :: "\ue5ce" // expand_less: back to the editor
ICON_AUTO :: ""

screen_draw :: proc(a: ^App) {
	w, h, dp := pf.size_get(&a.plat)
	l := layout_build(w, h, dp)
	pf.frame_begin(&a.plat, BACK)
	stage_draw(a, l.stage)
	bar_draw(a, l, dp)
	pf.frame_end(&a.plat)
}

stage_draw :: proc(a: ^App, stage: pf.Rect) {
	f, area, ok := frame_draw(a, stage, a.play.t)
	if !ok {
		return
	}
	subtitle_draw(a, f.subtitle, area)
	if a.play.waiting {
		continue_mark_draw(a, area)
	}
	pf.clip_set(&a.plat, {})
}

// frame_draw: the picture at frame t, fitted whole in box (clipped to it).
frame_draw :: proc(a: ^App, box: pf.Rect, t: f64) -> (f: core.Frame, area: pf.Rect, ok: bool) {
	p := &a.project
	if p.width <= 0 || p.height <= 0 {
		return
	}
	scale: f32
	scale, area = frame_fit_get(box, p.width, p.height)
	fit := core.affine_apply(core.translation_build(area.x, area.y), core.scaling_build(scale))
	f = core.frame_build(p, t, context.temp_allocator)
	pf.clip_set(&a.plat, area)
	for d in f.layers {
		if tex, has := texture_get(a, d.image); has {
			pf.quad_draw(&a.plat, tex, core.affine_apply(fit, d.place), d.opacity)
		} else {
			missing_draw(a, core.affine_apply(fit, d.place), d)
		}
	}
	return f, area, true
}

CHECKER :: 64 // px; 8 px squares

// missing_draw: a picture whose file is missing shows as a checker
// pattern of its size (512 px square when Reel never read it), with its
// name in the middle.
missing_draw :: proc(a: ^App, place: core.Affine, d: core.Layer_Draw) {
	i := core.media_index_find(&a.project, d.image)
	if i < 0 {
		return
	}
	med := a.project.media[i]
	w, h := f32(med.w), f32(med.h)
	m := place
	if med.w <= 0 || med.h <= 0 {
		w, h = 512, 512
		m = core.affine_apply(place, core.translation_build(-256, -256))
	}
	if !a.checker.ok {
		a.checker = checker_create(a)
	}
	stretch := core.Affine{w / CHECKER, 0, 0, h / CHECKER, 0, 0}
	pf.quad_draw(&a.plat, a.checker.tex, core.affine_apply(m, stretch), d.opacity)
	_, _, dp := pf.size_get(&a.plat)
	px := int(14 * dp)
	tw, th := tx.text_measure(&a.text, .Medium, px, med.name)
	c := core.affine_point_apply(m, w / 2, h / 2)
	tx.text_draw(&a.text, .Medium, px, med.name, c.x - tw / 2, c.y - th / 2, {0, 0, 0, 1})
}

checker_create :: proc(a: ^App) -> Slot {
	px := make([]u8, CHECKER * CHECKER * 4, context.temp_allocator)
	for y in 0 ..< CHECKER {
		for x in 0 ..< CHECKER {
			v := u8(176 if (x / 8 + y / 8) % 2 == 0 else 128)
			i := (y * CHECKER + x) * 4
			px[i], px[i + 1], px[i + 2], px[i + 3] = v, v, v, 255
		}
	}
	tex, ok := pf.texture_create(&a.plat, px, CHECKER, CHECKER)
	return {tex = tex, ok = ok}
}

subtitle_get :: proc(p: ^core.Project, id: core.Id) -> (core.Subtitle, bool) {
	if id == 0 {
		return {}, false
	}
	for s in p.subtitles {
		if s.id == id {
			return s, true
		}
	}
	return {}, false
}

rgba_color :: proc(c: core.Rgba) -> pf.Color {
	return {f32(c.r) / 255, f32(c.g) / 255, f32(c.b) / 255, f32(c.a) / 255}
}

// continue_mark_draw: the visual novel "click to continue" mark, pulsing.
continue_mark_draw :: proc(a: ^App, area: pf.Rect) {
	s := area.h / 30
	pulse := 0.6 + 0.4 * f32(math.sin(pf.time_get() * 4))
	x, y := area.x + area.w - 2 * s, area.y + area.h - 2 * s
	tri := [][2]f32{{x - s, y - s * 0.6}, {x + s, y - s * 0.6}, {x, y + s * 0.6}}
	pf.shape_fill(&a.plat, tri, {1, 1, 1, pulse})
}

circle_fill :: proc(a: ^App, cx, cy, r: f32, color: pf.Color) {
	pts := make([][2]f32, 32, context.temp_allocator)
	for &pt, i in pts {
		ang := f32(i) / 32 * 2 * math.PI
		pt = {cx + r * math.cos(ang), cy + r * math.sin(ang)}
	}
	pf.shape_fill(&a.plat, pts, color)
}

// icon_draw centres a 24 dp icon in a touch rectangle.
icon_draw :: proc(a: ^App, icon: string, r: pf.Rect, dp: f32, color: pf.Color) {
	px := int(ICON_DP * dp)
	w, h := tx.text_measure(&a.text, .Icons, px, icon)
	tx.text_draw(&a.text, .Icons, px, icon, r.x + (r.w - w) / 2, r.y + (r.h - h) / 2, color)
}
