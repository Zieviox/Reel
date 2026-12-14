// Package text is the SDL3_ttf wrapper: measure and draw text and icons.
package text

import "core:c"
import "core:strings"
import sdl "vendor:sdl3"
import ttf "vendor:sdl3/ttf"

Face :: enum u8 {
	Body, // Noto Sans
	Icons, // Material Symbols: draw an icon by its codepoint
}

Font_Key :: struct {
	face: Face,
	px:   int,
}

Text :: struct {
	engine: ^ttf.TextEngine,
	paths:  [Face]cstring,
	fonts:  map[Font_Key]^ttf.Font,
}

text_open :: proc(renderer: rawptr, body_path, icon_path: string) -> (Text, bool) {
	if !ttf.Init() {
		return {}, false
	}
	t := Text{engine = ttf.CreateRendererTextEngine((^sdl.Renderer)(renderer))}
	t.paths[.Body] = strings.clone_to_cstring(body_path)
	t.paths[.Icons] = strings.clone_to_cstring(icon_path)
	return t, t.engine != nil
}

text_close :: proc(t: ^Text) {
	for _, f in t.fonts {
		ttf.CloseFont(f)
	}
	delete(t.fonts)
	ttf.DestroyRendererTextEngine(t.engine)
	delete(t.paths[.Body])
	delete(t.paths[.Icons])
	ttf.Quit()
	t^ = {}
}

font_get :: proc(t: ^Text, face: Face, px: int) -> ^ttf.Font {
	key := Font_Key{face, max(px, 1)}
	if f, ok := t.fonts[key]; ok {
		return f
	}
	f := ttf.OpenFont(t.paths[face], f32(key.px))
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

// text_draw draws s with its top left at x, y. wrap > 0 breaks lines at
// that width. It gives back the size it used.
text_draw :: proc(t: ^Text, face: Face, px: int, s: string, x, y: f32, color: [4]f32, wrap: f32 = 0) -> (w, h: f32) {
	f := font_get(t, face, px)
	if f == nil || len(s) == 0 {
		return 0, 0
	}
	tx := ttf.CreateText(t.engine, f, raw_data(s), c.size_t(len(s)))
	defer ttf.DestroyText(tx)
	ttf.SetTextColorFloat(tx, color.r, color.g, color.b, color.a)
	if wrap > 0 {
		ttf.SetTextWrapWidth(tx, c.int(wrap))
	}
	ttf.DrawRendererText(tx, x, y)
	iw, ih: c.int
	ttf.GetTextSize(tx, &iw, &ih)
	return f32(iw), f32(ih)
}

// text_size_wrapped gives the size of s when lines break at `wrap` pixels.
text_size_wrapped :: proc(t: ^Text, face: Face, px: int, s: string, wrap: f32) -> (w, h: f32) {
	f := font_get(t, face, px)
	if f == nil || len(s) == 0 {
		return 0, 0
	}
	tx := ttf.CreateText(t.engine, f, raw_data(s), c.size_t(len(s)))
	defer ttf.DestroyText(tx)
	ttf.SetTextWrapWidth(tx, c.int(wrap))
	iw, ih: c.int
	ttf.GetTextSize(tx, &iw, &ih)
	return f32(iw), f32(ih)
}
