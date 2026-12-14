// Package img is the image decoder wrapper (Odin core:image: PNG, JPEG,
// BMP, TGA, QOI). Pure Odin, so it builds the same on every platform.
package img

import "core:bytes"
import "core:image"
import _ "core:image/bmp"
import _ "core:image/jpeg"
import _ "core:image/png"
import _ "core:image/qoi"
import "core:image/tga"

// Pixels is RGBA8, row by row, no padding.
Pixels :: struct {
	data: []u8,
	w:    int,
	h:    int,
}

pixels_load :: proc(path: string, allocator := context.allocator) -> (Pixels, bool) {
	im, err := image.load_from_file(path, {.alpha_add_if_missing}, context.temp_allocator)
	if err != nil || im.depth != 8 || im.channels != 4 {
		return {}, false
	}
	data := make([]u8, len(im.pixels.buf), allocator)
	copy(data, im.pixels.buf[:])
	return Pixels{data = data, w = im.width, h = im.height}, true
}

pixels_delete :: proc(p: Pixels) {
	delete(p.data)
}

// pixels_save writes RGBA8 pixels as a TGA file (for headless shots).
pixels_save :: proc(path: string, p: Pixels) -> bool {
	im := image.Image{width = p.w, height = p.h, channels = 4, depth = 8}
	bytes.buffer_init(&im.pixels, p.data)
	defer bytes.buffer_destroy(&im.pixels)
	return tga.save_to_file(path, &im) == nil
}

// size_read gives the size of an image file (for the library).
size_read :: proc(path: string) -> (w, h: int, ok: bool) {
	im, err := image.load_from_file(path, {.info}, context.temp_allocator)
	if err != nil || im == nil {
		return 0, 0, false
	}
	if im.width == 0 {
		full, ferr := image.load_from_file(path, {}, context.temp_allocator)
		if ferr != nil {
			return 0, 0, false
		}
		return full.width, full.height, true
	}
	return im.width, im.height, true
}
