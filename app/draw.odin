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
	p := &a.project
	if p.width <= 0 || p.height <= 0 {
		return
	}
	scale, area := frame_fit_get(stage, p.width, p.height)
	fit := core.affine_apply(core.translation_build(area.x, area.y), core.scaling_build(scale))
	f := core.frame_build(p, a.play.t, context.temp_allocator)
	pf.clip_set(&a.plat, area)
	for d in f.layers {
		if t, ok := texture_get(a, d.image); ok {
			pf.quad_draw(&a.plat, t, core.affine_apply(fit, d.place), d.opacity)
		}
	}
	subtitle_draw(a, f.subtitle, area)
	if a.play.waiting {
		continue_mark_draw(a, area)
	}
	pf.clip_set(&a.plat, {})
}

// subtitle_draw: box behind the text (contrast stays above 4.5:1 on any
// picture), at the bottom of the frame, text 1/22 of the frame height.
subtitle_draw :: proc(a: ^App, id: core.Id, area: pf.Rect) {
	s, ok := subtitle_get(&a.project, id)
	if !ok {
		return
	}
	px := int(area.h / 22)
	pad := f32(px) * 0.5
	wrap := area.w * 0.86
	tw, th := tx.text_size_wrapped(&a.text, .Body, px, s.text, wrap)
	nh: f32 = s.speaker != "" ? f32(px) * 1.3 : 0
	bw, bh := max(tw, wrap * 0.3) + 2 * pad, th + nh + 2 * pad
	box := pf.Rect{area.x + (area.w - bw) / 2, area.y + area.h - bh - f32(px), bw, bh}
	pf.rect_fill(&a.plat, box, {0, 0, 0, 0.75})
	if nh > 0 {
		tx.text_draw(&a.text, .Body, px, s.speaker, box.x + pad, box.y + pad, PRIMARY)
	}
	tx.text_draw(&a.text, .Body, px, s.text, box.x + pad, box.y + pad + nh, {1, 1, 1, 1}, wrap)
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
