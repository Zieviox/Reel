package app

import core "../core"
import pf "../platform"
import tx "../text"

// CHAR_EM: mean width of a Noto Sans character in em, measured on
// 42-character English lines (0.46-0.48). It turns `chars` into pixels.
CHAR_EM :: 0.48

// NAME_SCALE: the speaker's name is set smaller than the line it names.
NAME_SCALE :: 0.8

// Sub is one subtitle set in one picture area, in pixels.
Sub :: struct {
	st:      core.Subtitle_Style,
	text:    string,
	name:    string,
	px:      int, // text size
	name_px: int,
	edge:    int, // edge size
	wrap:    f32,
	lines:   []tx.Rect, // from the top left of the text
	w, h:    f32, // the text
	name_w:  f32,
	name_h:  f32,
}

subtitle_draw :: proc(a: ^App, id: core.Id, area: pf.Rect) {
	s, ok := subtitle_get(&a.project, id)
	if !ok || s.text == "" {
		return
	}
	b := sub_build(a, s, area)
	switch b.st.look {
	case .Box:
		sub_box_draw(a, b, area)
	case .Movie:
		sub_movie_draw(a, b, area)
	case .Bar:
		sub_bar_draw(a, b, area)
	}
}

sub_build :: proc(a: ^App, s: core.Subtitle, area: pf.Rect) -> Sub {
	st := a.project.subtitle_style
	px := max(int(st.size / 100 * min(area.w, area.h)), 1)
	b := Sub{st = st, text = s.text, px = px, name_px = max(int(f32(px) * NAME_SCALE), 1)}
	if st.edge != .None {
		b.edge = max(int(st.edge_size / 100 * f32(px) + 0.5), 1)
	}
	b.wrap = min(f32(st.chars) * CHAR_EM * f32(px), area.w * 0.9)
	b.lines = tx.text_lines_get(&a.text, .Body, px, s.text, {wrap = b.wrap, center = true})
	for r in b.lines {
		b.w, b.h = max(b.w, r.x + r.w), max(b.h, r.y + r.h)
	}
	if st.name && s.speaker != "" {
		b.name = s.speaker
		b.name_w, b.name_h = tx.text_measure(&a.text, .Body, b.name_px, b.name)
	}
	return b
}

// sub_box_draw: a box behind each line, half an em wider each side (BBC:
// background on each line, about half a character of padding).
sub_box_draw :: proc(a: ^App, b: Sub, area: pf.Rect) {
	x := area.x + (area.w - b.w) / 2
	y := area.y + area.h * (1 - b.st.margin / 100) - b.h
	pad := f32(b.px) / 2
	for r in b.lines {
		pf.rect_fill(&a.plat, {x + r.x - pad, y + r.y, r.w + 2 * pad, r.h}, rgba_color(b.st.bg))
	}
	if b.name != "" {
		nx := area.x + (area.w - b.name_w) / 2
		pf.rect_fill(&a.plat, {nx - pad, y - b.name_h, b.name_w + 2 * pad, b.name_h}, rgba_color(b.st.bg))
		sub_text_draw(a, b, b.name, b.name_px, nx, y - b.name_h, b.st.name_fg)
	}
	sub_text_draw(a, b, b.text, b.px, x, y, b.st.fg, b.wrap)
}

// sub_movie_draw: only the text and its edge.
sub_movie_draw :: proc(a: ^App, b: Sub, area: pf.Rect) {
	x := area.x + (area.w - b.w) / 2
	y := area.y + area.h * (1 - b.st.margin / 100) - b.h
	if b.name != "" {
		nx := area.x + (area.w - b.name_w) / 2
		sub_text_draw(a, b, b.name, b.name_px, nx, y - b.name_h, b.st.name_fg)
	}
	sub_text_draw(a, b, b.text, b.px, x, y, b.st.fg, b.wrap)
}

// sub_bar_draw: one bar across the picture. It always fits the name and
// two lines (the most Netflix and BBC allow), so its size never jumps.
sub_bar_draw :: proc(a: ^App, b: Sub, area: pf.Rect) {
	_, line := tx.text_measure(&a.text, .Body, b.px, "M")
	name: f32 = 0
	if b.st.name {
		_, name = tx.text_measure(&a.text, .Body, b.name_px, "M")
	}
	pad := f32(b.px) / 2
	h := 2 * pad + name + 2 * line
	pf.rect_fill(&a.plat, {area.x, area.y + area.h - h, area.w, h}, rgba_color(b.st.bg))
	y := area.y + area.h - h + pad + (name + 2 * line - b.name_h - b.h) / 2
	if b.name != "" {
		nx := area.x + (area.w - b.name_w) / 2
		sub_text_draw(a, b, b.name, b.name_px, nx, y, b.st.name_fg)
	}
	x := area.x + (area.w - b.w) / 2
	sub_text_draw(a, b, b.text, b.px, x, y + b.name_h, b.st.fg, b.wrap)
}

// sub_text_draw draws a text with the style's edge under it (CEA-708 edge
// types: uniform = Outline, drop shadow = Shadow). Measured on SDL_ttf
// 3.2.2: a text with outline e drawn at x, y has its glyphs e right and
// down of the plain text at x, y, and e fatter on each side; so it is
// drawn at x - 2e, y - 2e to sit evenly round the plain text.
sub_text_draw :: proc(a: ^App, b: Sub, s: string, px: int, x, y: f32, fg: core.Rgba, wrap: f32 = 0) {
	l := tx.Layout{wrap = wrap, center = true}
	e := f32(b.edge)
	switch b.st.edge {
	case .Outline:
		edge := tx.Layout{wrap = wrap, center = true, outline = b.edge}
		tx.text_draw(&a.text, .Body, px, s, x - 2 * e, y - 2 * e, rgba_color(b.st.edge_fg), edge)
	case .Shadow:
		tx.text_draw(&a.text, .Body, px, s, x + e, y + e, rgba_color(b.st.edge_fg), l)
	case .None:
	}
	tx.text_draw(&a.text, .Body, px, s, x, y, rgba_color(fg), l)
}
