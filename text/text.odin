// Package text is the SDL3_ttf wrapper: measure and draw text and icons.
package text

import "core:c"
import "core:strings"
import sdl "vendor:sdl3"
import ttf "vendor:sdl3/ttf"

Face :: enum u8 {
	Body, // Noto Sans
	Medium, // Noto Sans, weight 500 (M3 labels)
	Semibold, // Noto Sans, weight 600 (titles)
	Icons, // Material Symbols: draw an icon by its codepoint
}

Font_Key :: struct {
	face:    Face,
	px:      int,
	outline: int,
}

// Layout says how to set a text: wrap > 0 breaks lines at that width,
// center centres each line, outline > 0 draws the glyphs that many pixels
// fatter (for a text edge: draw it at x - outline, y - outline).
Layout :: struct {
	wrap:    f32,
	center:  bool,
	outline: int,
}

// Rect is a line's place, from the top left of the text.
Rect :: struct {
	x, y, w, h: f32,
}

Text :: struct {
	engine: ^ttf.TextEngine,
	paths:  [Face]cstring,
	fonts:  map[Font_Key]^ttf.Font,
}

// text_open: paths gives each face's font file.
text_open :: proc(renderer: rawptr, paths: [Face]string) -> (Text, bool) {
	if !ttf.Init() {
		return {}, false
	}
	t := Text{engine = ttf.CreateRendererTextEngine((^sdl.Renderer)(renderer))}
	for path, face in paths {
		t.paths[face] = strings.clone_to_cstring(path)
	}
	return t, t.engine != nil
}

text_close :: proc(t: ^Text) {
	for _, f in t.fonts {
		ttf.CloseFont(f)
	}
	delete(t.fonts)
	ttf.DestroyRendererTextEngine(t.engine)
	for path in t.paths {
		delete(path)
	}
	ttf.Quit()
	t^ = {}
}

@(private)
font_get :: proc(t: ^Text, face: Face, px: int, outline := 0) -> ^ttf.Font {
	key := Font_Key{face, max(px, 1), max(outline, 0)}
	if f, ok := t.fonts[key]; ok {
		return f
	}
	f := ttf.OpenFont(t.paths[face], f32(key.px))
	// Light hinting with subpixel advances: the widths browsers and the
	// platforms' own text give (full hinting rounds each advance).
	if f != nil {
		ttf.SetFontHinting(f, .LIGHT_SUBPIXEL)
	}
	if f != nil && key.outline > 0 {
		_ = ttf.SetFontOutline(f, c.int(key.outline))
	}
	t.fonts[key] = f
	return f
}

// text_measure gives the size in pixels of s on one line.
text_measure :: proc(t: ^Text, face: Face, px: int, s: string) -> (w, h: f32) {
	f := font_get(t, face, px)
	if f == nil || len(s) == 0 {
		return 0, f32(px)
	}
	iw, ih: c.int
	ttf.GetStringSize(f, raw_data(s), c.size_t(len(s)), &iw, &ih)
	return f32(iw), f32(ih)
}

// text_draw draws s with its top left at x, y and gives back its size.
text_draw :: proc(t: ^Text, face: Face, px: int, s: string, x, y: f32, color: [4]f32, l: Layout = {}) -> (w, h: f32) {
	tx := text_create(t, face, px, s, l)
	if tx == nil {
		return 0, 0
	}
	defer ttf.DestroyText(tx)
	ttf.SetTextColorFloat(tx, color.r, color.g, color.b, color.a)
	ttf.DrawRendererText(tx, x, y)
	iw, ih: c.int
	ttf.GetTextSize(tx, &iw, &ih)
	return f32(iw), f32(ih)
}

// text_lines_get gives the place of each line of s (temp memory).
text_lines_get :: proc(t: ^Text, face: Face, px: int, s: string, l: Layout) -> []Rect {
	tx := text_create(t, face, px, s, l)
	if tx == nil {
		return nil
	}
	defer ttf.DestroyText(tx)
	_ = ttf.UpdateText(tx)
	lines := make([]Rect, tx.num_lines, context.temp_allocator)
	for &r, i in lines {
		sub: ttf.SubString
		_ = ttf.GetTextSubStringForLine(tx, c.int(i), &sub)
		r = {f32(sub.rect.x), f32(sub.rect.y), f32(sub.rect.w), f32(sub.rect.h)}
	}
	return lines
}

@(private)
text_create :: proc(t: ^Text, face: Face, px: int, s: string, l: Layout) -> ^ttf.Text {
	f := font_get(t, face, px, l.outline)
	if f == nil || len(s) == 0 {
		return nil
	}
	ttf.SetFontWrapAlignment(f, .CENTER if l.center else .LEFT)
	tx := ttf.CreateText(t.engine, f, raw_data(s), c.size_t(len(s)))
	if tx != nil && l.wrap > 0 {
		ttf.SetTextWrapWidth(tx, c.int(l.wrap) + 2 * c.int(l.outline))
	}
	return tx
}
