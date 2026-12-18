// Package platform is the SDL3 wrapper: window, input, 2D drawing.
// Nothing outside this package imports SDL3 (text, a separate wrapper,
// uses the renderer through renderer_handle_get).
package platform

import "core:c"
import "core:strings"
import sdl "vendor:sdl3"
import core "../core"

Platform :: struct {
	window:   ^sdl.Window,
	renderer: ^sdl.Renderer,
	software: bool, // SDL's software renderer: big triangles must be split
	dp:       f32, // when > 0: px per dp, for headless shots of a phone
	picks:    ^Picks, // open dialog answers (SDL calls back, maybe on another thread)
}

// Texture is a handle: only this package looks inside.
Texture :: struct {
	handle: rawptr,
	w:      int,
	h:      int,
}

Rect :: struct {
	x, y, w, h: f32,
}

Color :: [4]f32 // r, g, b, a in 0..1

// platform_open opens a window. headless = true uses SDL's offscreen
// driver and the software renderer (tests and screenshots, no screen).
platform_open :: proc(title: string, w, h: int, headless := false) -> (Platform, bool) {
	if headless {
		sdl.SetHint(sdl.HINT_VIDEO_DRIVER, "offscreen")
		sdl.SetHint(sdl.HINT_RENDER_DRIVER, "software")
	}
	sdl.SetHint(sdl.HINT_TOUCH_MOUSE_EVENTS, "0")
	sdl.SetHint(sdl.HINT_MOUSE_TOUCH_EVENTS, "0")
	if !sdl.Init({.VIDEO}) {
		return {}, false
	}
	p: Platform
	ctitle := strings.clone_to_cstring(title, context.temp_allocator)
	flags := sdl.WindowFlags{.RESIZABLE, .HIGH_PIXEL_DENSITY}
	if !sdl.CreateWindowAndRenderer(ctitle, c.int(w), c.int(h), flags, &p.window, &p.renderer) {
		return {}, false
	}
	sdl.SetRenderVSync(p.renderer, 1)
	sdl.SetRenderDrawBlendMode(p.renderer, {.BLEND})
	p.software = sdl.GetRendererName(p.renderer) == sdl.SOFTWARE_RENDERER
	p.picks = new(Picks)
	return p, true
}

platform_close :: proc(p: ^Platform) {
	free(p.picks)
	sdl.DestroyRenderer(p.renderer)
	sdl.DestroyWindow(p.window)
	sdl.Quit()
	p^ = {}
}

renderer_handle_get :: proc(p: ^Platform) -> rawptr {
	return p.renderer
}

// size_get gives the drawing size in pixels and pixels per dp.
size_get :: proc(p: ^Platform) -> (w, h: f32, dp: f32) {
	iw, ih: c.int
	sdl.GetRenderOutputSize(p.renderer, &iw, &ih)
	dp = p.dp if p.dp > 0 else sdl.GetWindowDisplayScale(p.window)
	return f32(iw), f32(ih), dp > 0 ? dp : 1
}

time_get :: proc() -> f64 {
	return f64(sdl.GetTicksNS()) / 1e9
}

// texture_create makes a texture from RGBA8 pixels (row by row, no padding).
// texture_create: on SDL's software renderer a STATIC texture is RLE
// encoded at its first unscaled blit, and a later triangle draw of it
// crashes in SDL_SW_BlitTriangle (seen with SDL 3.4.2). STREAMING
// textures are never RLE encoded, so the software renderer gets those.
texture_create :: proc(p: ^Platform, pixels: []u8, w, h: int) -> (Texture, bool) {
	access := sdl.TextureAccess.STREAMING if p.software else .STATIC
	tex := sdl.CreateTexture(p.renderer, .RGBA32, access, c.int(w), c.int(h))
	if tex == nil {
		return {}, false
	}
	sdl.UpdateTexture(tex, nil, raw_data(pixels), c.int(w * 4))
	sdl.SetTextureScaleMode(tex, .LINEAR)
	sdl.SetTextureBlendMode(tex, {.BLEND})
	return Texture{handle = tex, w = w, h = h}, true
}

texture_delete :: proc(t: Texture) {
	sdl.DestroyTexture((^sdl.Texture)(t.handle))
}

frame_begin :: proc(p: ^Platform, color: Color) {
	sdl.SetRenderClipRect(p.renderer, nil)
	sdl.SetRenderDrawColorFloat(p.renderer, color.r, color.g, color.b, color.a)
	sdl.RenderClear(p.renderer)
}

frame_end :: proc(p: ^Platform) {
	sdl.RenderPresent(p.renderer)
}

// clip_set limits drawing to r; a zero rect removes the limit.
clip_set :: proc(p: ^Platform, r: Rect) {
	if r.w <= 0 || r.h <= 0 {
		sdl.SetRenderClipRect(p.renderer, nil)
		return
	}
	ir := sdl.Rect{c.int(r.x), c.int(r.y), c.int(r.w + 0.5), c.int(r.h + 0.5)}
	sdl.SetRenderClipRect(p.renderer, &ir)
}

rect_fill :: proc(p: ^Platform, r: Rect, color: Color) {
	sdl.SetRenderDrawColorFloat(p.renderer, color.r, color.g, color.b, color.a)
	fr := sdl.FRect{r.x, r.y, r.w, r.h}
	sdl.RenderFillRect(p.renderer, &fr)
}

// quad_draw draws a texture through an affine map with an opacity.
quad_draw :: proc(p: ^Platform, t: Texture, m: core.Affine, opacity: f32) {
	nx, ny := 1, 1
	if p.software {
		nx, ny = grid_size_get(t, m)
	}
	verts := make([]sdl.Vertex, (nx + 1) * (ny + 1), context.temp_allocator)
	for j in 0 ..= ny {
		for i in 0 ..= nx {
			u, v := f32(i) / f32(nx), f32(j) / f32(ny)
			pt := core.affine_point_apply(m, u * f32(t.w), v * f32(t.h))
			verts[j * (nx + 1) + i] = sdl.Vertex{{pt.x, pt.y}, {1, 1, 1, opacity}, {u, v}}
		}
	}
	idx := grid_indices_build(nx, ny)
	n := c.int(len(idx))
	sdl.RenderGeometry(p.renderer, (^sdl.Texture)(t.handle), &verts[0], c.int(len(verts)), &idx[0], n)
}

// grid_size_get: SDL's software rasterizer refuses triangles whose screen
// area times texture size passes 2^31 ("triangle area overflow"), so on
// that renderer a quad is split into cells of about 128 screen pixels.
// At least 2 across: see grid_indices_build.
grid_size_get :: proc(t: Texture, m: core.Affine) -> (nx, ny: int) {
	o := core.affine_point_apply(m, 0, 0)
	r := core.affine_point_apply(m, f32(t.w), 0)
	d := core.affine_point_apply(m, 0, f32(t.h))
	sw := abs(r.x - o.x) + abs(r.y - o.y)
	sh := abs(d.x - o.x) + abs(d.y - o.y)
	return clamp(int(sw / 128) + 1, 2, 64), clamp(int(sh / 128) + 1, 1, 64)
}

// grid_indices_build lists all upper triangles, then all lower ones. Two
// triangles in a row then never make a cell, so SDL's software renderer
// does not draw cells as rects (SDL_SW_RenderGeometryRaw rounds rects to
// whole pixels: gaps between cells, black edges on clipped cells).
grid_indices_build :: proc(nx, ny: int) -> []c.int {
	idx := make([]c.int, 6 * nx * ny, context.temp_allocator)
	half := 3 * nx * ny
	k := 0
	for j in 0 ..< ny {
		for i in 0 ..< nx {
			a := c.int(j * (nx + 1) + i)
			b := a + c.int(nx + 1)
			copy(idx[k:], []c.int{a, a + 1, b + 1})
			copy(idx[half + k:], []c.int{a, b + 1, b})
			k += 3
		}
	}
	return idx
}

// shape_fill fills a convex polygon (icons, key marks, rounded parts).
shape_fill :: proc(p: ^Platform, points: [][2]f32, color: Color) {
	n := len(points)
	if n < 3 {
		return
	}
	verts := make([]sdl.Vertex, n, context.temp_allocator)
	for pt, i in points {
		verts[i] = sdl.Vertex{{pt.x, pt.y}, {color.r, color.g, color.b, color.a}, {}}
	}
	idx := make([]c.int, 3 * (n - 2), context.temp_allocator)
	for i in 0 ..< n - 2 {
		idx[3 * i], idx[3 * i + 1], idx[3 * i + 2] = 0, c.int(i + 1), c.int(i + 2)
	}
	sdl.RenderGeometry(p.renderer, nil, &verts[0], c.int(n), &idx[0], c.int(len(idx)))
}

// band_fill fills the band between two closed contours with the same number
// of points (rings, rounded borders). All first triangles, then all second
// ones: see grid_indices_build.
band_fill :: proc(p: ^Platform, outer, inner: [][2]f32, color: Color) {
	n := len(outer)
	if n < 3 || len(inner) != n {
		return
	}
	verts := make([]sdl.Vertex, 2 * n, context.temp_allocator)
	for i in 0 ..< n {
		verts[i] = sdl.Vertex{{outer[i].x, outer[i].y}, {color.r, color.g, color.b, color.a}, {}}
		verts[n + i] = sdl.Vertex{{inner[i].x, inner[i].y}, {color.r, color.g, color.b, color.a}, {}}
	}
	idx := make([]c.int, 6 * n, context.temp_allocator)
	for i in 0 ..< n {
		a, b := c.int(i), c.int((i + 1) % n)
		copy(idx[3 * i:], []c.int{a, b, c.int(n) + b})
		copy(idx[3 * (n + i):], []c.int{a, c.int(n) + b, c.int(n) + a})
	}
	sdl.RenderGeometry(p.renderer, nil, &verts[0], c.int(2 * n), &idx[0], c.int(len(idx)))
}

// pixels_read copies the drawn frame as RGBA8 (screenshots, tests, export).
pixels_read :: proc(p: ^Platform, allocator := context.allocator) -> (pixels: []u8, w, h: int) {
	s := sdl.RenderReadPixels(p.renderer, nil)
	if s == nil {
		return nil, 0, 0
	}
	defer sdl.DestroySurface(s)
	rgba := sdl.ConvertSurface(s, .RGBA32)
	defer sdl.DestroySurface(rgba)
	w, h = int(rgba.w), int(rgba.h)
	pixels = make([]u8, w * h * 4, allocator)
	for y in 0 ..< h {
		row := ([^]u8)(rgba.pixels)[y * int(rgba.pitch):][:w * 4]
		copy(pixels[y * w * 4:], row)
	}
	return
}


// window_size_set changes the window size (tests and screenshots).
window_size_set :: proc(p: ^Platform, w, h: int) {
	sdl.SetWindowSize(p.window, c.int(w), c.int(h))
	sdl.SyncWindow(p.window)
}
