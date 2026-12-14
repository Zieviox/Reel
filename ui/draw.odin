package ui

import "core:math"
import "core:strconv"
import "core:strings"
import "core:unicode/utf8"
import ic "../iske/wrappers/odin/clay"
import pf "../platform"
import tx "../text"

// CORNER_STEPS: points on each rounded corner (rings need the same number
// inside and outside).
CORNER_STEPS :: 8

draws_draw :: proc(u: ^Ui, draws: []ic.Draw) {
	clips := make([dynamic]pf.Rect, context.temp_allocator)
	for d in draws {
		switch d.kind {
		case .Rect:
			pf.shape_fill(u.plat, rounded_points(d.box, d.radius, 0), color_of(d.color))
			scrim_mark(u, d)
		case .Border:
			border_draw(u, d)
		case .Text:
			text_draw(u, d)
		case .Custom, .Picture:
			clip := clips[len(clips) - 1] if len(clips) > 0 else pf.Rect{}
			custom_draw(u, d, clip)
			pf.clip_set(u.plat, clip) // the app may have cut it
		case .Clip_Start:
			r := rect_of(d.box)
			append(&clips, rect_cut(clips[len(clips) - 1], r) if len(clips) > 0 else r)
			pf.clip_set(u.plat, clips[len(clips) - 1])
		case .Clip_End:
			pop(&clips)
			pf.clip_set(u.plat, clips[len(clips) - 1] if len(clips) > 0 else {})
		}
	}
}

// scrim_mark: when texts are seen, a see-through layer over the whole
// window (a scrim) is noted: what comes after it is a pop-up.
scrim_mark :: proc(u: ^Ui, d: ic.Draw) {
	if u.seen != nil && d.box[0] <= 0 && d.box[1] <= 0 && d.color[3] < 255 && d.box[2] >= u.clay.size.x && d.box[3] >= u.clay.size.y {
		append(u.seen, Seen{text = "<scrim>"})
	}
}

custom_draw :: proc(u: ^Ui, d: ic.Draw, clip: pf.Rect) {
	if u.custom_draw == nil {
		return
	}
	if d.kind == .Picture {
		u.custom_draw(u.custom_data, {picture = d.text, box = rect_of(d.box), clip = clip})
	} else {
		u.custom_draw(u.custom_data, {d.text, d.key, "", rect_of(d.box), clip})
	}
}

// border_draw: one width all round is a ring that follows the corners;
// different widths are straight strips per side.
border_draw :: proc(u: ^Ui, d: ic.Draw) {
	w, c := d.widths, color_of(d.color)
	if w[0] == w[1] && w[1] == w[2] && w[2] == w[3] {
		pf.band_fill(u.plat, rounded_points(d.box, d.radius, 0), rounded_points(d.box, d.radius, w[0]), c)
		return
	}
	x, y, bw, bh := d.box[0], d.box[1], d.box[2], d.box[3]
	pf.rect_fill(u.plat, {x, y, w[0], bh}, c)
	pf.rect_fill(u.plat, {x + bw - w[1], y, w[1], bh}, c)
	pf.rect_fill(u.plat, {x, y, bw, w[2]}, c)
	pf.rect_fill(u.plat, {x, y + bh - w[3], bw, w[3]}, c)
}

// text_draw: Clay gives a line's box (line height high); the glyphs are
// centred in it.
text_draw :: proc(u: ^Ui, d: ic.Draw) {
	face, s := face_get(u, d.text, d.style)
	px := int(d.style.size + 0.5)
	_, h := tx.text_measure(u.text, face, px, s)
	tx.text_draw(u.text, face, px, s, d.box[0], d.box[1] + (d.box[3] - h) / 2, color_of(d.color))
	if u.seen != nil {
		append(u.seen, Seen{d.text, rect_of(d.box), d.style.size, d.style.weight, d.style.icon, d.color})
	}
}

// face_get: the font face of a style, and the text to set (an icon's name
// becomes its character).
face_get :: proc(u: ^Ui, text: string, st: ic.Text_Style) -> (tx.Face, string) {
	if st.icon {
		return .Icons, u.icons[text]
	}
	switch {
	case st.weight >= 600:
		return .Semibold, text
	case st.weight >= 500:
		return .Medium, text
	}
	return .Body, text
}

// text_measure_on: Clay asks a text's size in px.
text_measure_on :: proc(text: string, st: ic.Text_Style, data: rawptr) -> [2]f32 {
	u := (^Ui)(data)
	face, s := face_get(u, text, st)
	w, _ := tx.text_measure(u.text, face, int(st.size + 0.5), s)
	return {w, st.line} // the line box, as CSS: glyphs are centred in it
}

// rounded_points: the outline of a box with rounded corners (top left, top
// right, bottom left, bottom right), clockwise, moved in by inset.
rounded_points :: proc(box, radius: [4]f32, inset: f32) -> [][2]f32 {
	x, y := box[0] + inset, box[1] + inset
	w, h := box[2] - 2 * inset, box[3] - 2 * inset
	lim := max(min(w, h) / 2, 0)
	r := [4]f32{radius[0], radius[1], radius[3], radius[2]} // clockwise
	centres := [4][2]f32{{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	pts := make([][2]f32, 4 * CORNER_STEPS, context.temp_allocator)
	for k in 0 ..< 4 {
		rk := clamp(r[k] - inset, 0, lim)
		cx := x + rk + centres[k].x * (w - 2 * rk)
		cy := y + rk + centres[k].y * (h - 2 * rk)
		for i in 0 ..< CORNER_STEPS {
			ang := math.PI * (1 + f32(k) / 2 + f32(i) / f32(2 * (CORNER_STEPS - 1)))
			pts[k * CORNER_STEPS + i] = {cx + rk * math.cos(ang), cy + rk * math.sin(ang)}
		}
	}
	return pts
}

color_of :: proc(c: [4]u8) -> pf.Color {
	return {f32(c[0]) / 255, f32(c[1]) / 255, f32(c[2]) / 255, f32(c[3]) / 255}
}

rect_of :: proc(b: [4]f32) -> pf.Rect {
	return {b[0], b[1], b[2], b[3]}
}

// rect_cut: the part of b inside a.
rect_cut :: proc(a, b: pf.Rect) -> pf.Rect {
	x0, y0 := max(a.x, b.x), max(a.y, b.y)
	x1, y1 := min(a.x + a.w, b.x + b.w), min(a.y + a.h, b.y + b.h)
	return {x0, y0, max(x1 - x0, 0), max(y1 - y0, 0)}
}

// icons_load reads "name hex" lines (assets/fonts/icons.codepoints).
icons_load :: proc(path: string) -> map[string]string {
	out := make(map[string]string)
	text := file_read(path)
	for line in strings.split_lines_iterator(&text) {
		name, _, hex := strings.partition(strings.trim_space(line), " ")
		code, ok := strconv.parse_uint(hex, 16)
		if ok && name != "" {
			buf, n := utf8.encode_rune(rune(code))
			out[name] = strings.clone(string(buf[:n]))
		}
	}
	return out
}
