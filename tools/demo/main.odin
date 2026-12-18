// Demo: makes a small animatic to try Reel without your own pictures.
// Run: odin run tools/demo -- <empty folder>     then: reel <that folder>
// Three layers with parallax (sky, hills, a character), a camera pan, zoom
// and roll, an image swap (eyes close), subtitles, a rain sound, and one
// clip of two cuts.
package demo

import "core:bytes"
import "core:encoding/endian"
import "core:math/rand"
import "core:fmt"
import "core:image"
import "core:image/tga"
import "core:math"
import "core:os"
import "core:path/filepath"
import core "../../core"
import store "../../store"

W :: 1280
H :: 720

Paint :: #type proc(x, y, w, h: int, arg: int) -> [4]u8

picture_write :: proc(dir, name: string, w, h: int, paint: Paint, arg := 0) {
	im := image.Image{width = w, height = h, channels = 4, depth = 8}
	bytes.buffer_init_allocator(&im.pixels, w * h * 4, w * h * 4)
	buf := im.pixels.buf[:]
	for y in 0 ..< h {
		for x in 0 ..< w {
			c := paint(x, y, w, h, arg)
			copy(buf[(y * w + x) * 4:][:4], c[:])
		}
	}
	path, _ := filepath.join({dir, name}, context.temp_allocator)
	if err := tga.save_to_file(path, &im); err != nil {
		fmt.eprintln("cannot write", path, err)
	}
	bytes.buffer_destroy(&im.pixels)
}

sky_paint :: proc(x, y, w, h: int, _: int) -> [4]u8 {
	t := f32(y) / f32(h)
	sun := math.sqrt(f32((x - w * 2 / 3) * (x - w * 2 / 3) + (y - h / 3) * (y - h / 3))) < 70
	if sun {
		return {255, 236, 170, 255}
	}
	return {u8(40 + 150 * t), u8(70 + 110 * t), u8(140 + 60 * t), 255}
}

hills_paint :: proc(x, y, w, h: int, _: int) -> [4]u8 {
	top := f32(h) * 0.45 + 60 * math.sin(f32(x) / 140) + 25 * math.sin(f32(x) / 37)
	if f32(y) < top {
		return {0, 0, 0, 0}
	}
	return {u8(40 + y % 7), 92, 60, 255}
}

// face_paint draws the character: arg 0 = eyes open, 1 = eyes closed.
face_paint :: proc(x, y, w, h: int, arg: int) -> [4]u8 {
	dx, dy := f32(x - w / 2), f32(y - h / 2)
	if dx * dx + dy * dy > f32(w * w) / 4.2 {
		return {0, 0, 0, 0}
	}
	for ex in ([2]f32{-0.18, 0.18}) {
		ux, uy := dx / f32(w) - ex, dy / f32(h) + 0.08
		open := ux * ux + uy * uy < 0.004
		closed := abs(uy) < 0.012 && abs(ux) < 0.07
		if (arg == 0 && open) || (arg == 1 && closed) {
			return {30, 30, 40, 255}
		}
	}
	return {236, 170, 120, 255}
}

pictures_write :: proc(dir: string) {
	picture_write(dir, "1-sky.tga", 1600, 900, sky_paint)
	picture_write(dir, "2-hills.tga", 1800, 500, hills_paint)
	picture_write(dir, "3-face-open.tga", 320, 320, face_paint, 0)
	picture_write(dir, "4-face-closed.tga", 320, 320, face_paint, 1)
}

layers_add :: proc(p: ^core.Project) {
	sky := core.layer_create(10, W / 2, H / 2)
	sky.name, sky.depth = "Sky", 0.3
	hills := core.layer_create(11, W / 2, H - 200)
	hills.name, hills.depth = "Hills", 0.6
	face := core.layer_create(12, W / 2 + 120, H / 2 + 60)
	face.name = "Mira"
	append(&p.layers, sky, hills, face)
}

media_add :: proc(p: ^core.Project) {
	append(&p.media, core.Media{id = 1, kind = .Image, name = "sky", path = "1-sky.tga", w = 1600, h = 900})
	append(&p.media, core.Media{id = 2, kind = .Image, name = "hills", path = "2-hills.tga", w = 1800, h = 500})
	append(&p.media, core.Media{id = 3, kind = .Image, name = "mira-open", path = "3-face-open.tga", w = 320, h = 320})
	append(&p.media, core.Media{id = 4, kind = .Image, name = "mira-shut", path = "4-face-closed.tga", w = 320, h = 320})
	append(&p.media, core.Media{id = 5, kind = .Sound, name = "rain", path = "5-rain.wav"})
}

// cut_fill gives a cut its three pictures at rel 0.
cut_fill :: proc(p: ^core.Project, cut: core.Id, next: ^core.Id) {
	for pair in ([3][2]core.Id{{10, 1}, {11, 2}, {12, 3}}) {
		append(&p.swaps, core.Swap{id = next^, cut = cut, layer = pair[0], image = pair[1]})
		next^ += 1
	}
}

key_add :: proc(p: ^core.Project, next: ^core.Id, cut: core.Id, prop: core.Prop, rel: int, v: f32) {
	append(&p.keys, core.Key{id = next^, cut = cut, prop = prop, rel = rel, value = v})
	next^ += 1
}

cuts_add :: proc(p: ^core.Project, next: ^core.Id) {
	append(&p.cuts, core.Cut{id = 20, length = 72, name = "Pan"}) // wait false: one clip with cut 21
	append(&p.cuts, core.Cut{id = 21, length = 48, wait = true, name = "Push in"})
	append(&p.cuts, core.Cut{id = 22, length = 72, wait = true, name = "Roll"})
	for c in ([3]core.Id{20, 21, 22}) {
		cut_fill(p, c, next)
	}
	key_add(p, next, 20, .Cam_X, 0, 520)
	key_add(p, next, 20, .Cam_X, 71, 760)
	key_add(p, next, 21, .Cam_Zoom, 0, 1)
	key_add(p, next, 21, .Cam_Zoom, 47, 1.35)
	key_add(p, next, 22, .Cam_Rot, 0, -3)
	key_add(p, next, 22, .Cam_Rot, 71, 3)
	append(&p.swaps, core.Swap{id = next^, cut = 20, layer = 12, rel = 40, image = 4})
	append(&p.swaps, core.Swap{id = next^ + 1, cut = 20, layer = 12, rel = 46, image = 3})
	next^ += 2
}

// rain_write: 4 s of soft noise (one-pole low pass), 16-bit mono WAV.
rain_write :: proc(dir: string) {
	RATE :: 48000
	n := 4 * RATE
	buf := make([]u8, 44 + 2 * n)
	copy(buf, "RIFF")
	endian.put_u32(buf[4:], .Little, u32(36 + 2 * n))
	copy(buf[8:], "WAVEfmt ")
	endian.put_u32(buf[16:], .Little, 16)
	endian.put_u16(buf[20:], .Little, 1) // PCM
	endian.put_u16(buf[22:], .Little, 1) // mono
	endian.put_u32(buf[24:], .Little, RATE)
	endian.put_u32(buf[28:], .Little, 2 * RATE)
	endian.put_u16(buf[32:], .Little, 2)
	endian.put_u16(buf[34:], .Little, 16)
	copy(buf[36:], "data")
	endian.put_u32(buf[40:], .Little, u32(2 * n))
	v: f32
	for i in 0 ..< n {
		v += (rand.float32_range(-1, 1) - v) * 0.2
		fade := min(f32(i), f32(n - i), RATE / 2) / (RATE / 2)
		endian.put_i16(buf[44 + 2 * i:], .Little, i16(v * 9000 * fade))
	}
	path, _ := filepath.join({dir, "5-rain.wav"}, context.temp_allocator)
	_ = os.write_entire_file(path, buf)
}

subtitles_add :: proc(p: ^core.Project, next: ^core.Id) {
	lines := [3]string{"The tide is coming in.", "Look. The lights are back. I told you they would come back tonight.", "Then we go tonight."}
	cuts := [3]core.Id{20, 21, 22}
	ends := [3]int{72, 48, 72}
	for i in 0 ..< 3 {
		s := core.Subtitle{id = next^, cut = cuts[i], rel_in = 6, rel_out = ends[i], text = lines[i], speaker = "Mira"}
		append(&p.subtitles, s)
		next^ += 1
	}
}

main :: proc() {
	if len(os.args) < 2 {
		fmt.eprintln("Usage: odin run tools/demo -- <empty folder>")
		os.exit(1)
	}
	dir := os.args[1]
	_ = os.make_directory_all(dir)
	pictures_write(dir)
	rain_write(dir)
	p := core.project_create(24, W, H)
	next := core.Id(100)
	media_add(&p)
	layers_add(&p)
	cuts_add(&p, &next)
	subtitles_add(&p, &next)
	append(&p.sounds, core.Sound{id = next, cut = 20, media = 5, rel = 0, length = 96, gain = 0.6})
	p.next_id = next + 1
	if err := store.project_save(&p, dir); err.code != .None {
		fmt.eprintln(err.message, err.fix)
		os.exit(1)
	}
	fmt.println("Demo project written to", dir)
}
