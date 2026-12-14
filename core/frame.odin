package core

import "core:math"

Camera :: struct {
	x:    f32, // world point at the centre of the frame
	y:    f32,
	zoom: f32,
	rot:  f32, // degrees
}

// Layer_Draw is one layer to draw: map the image rectangle (0,0)-(w,h)
// through `place` to get frame pixels.
Layer_Draw :: struct {
	layer:   Id,
	image:   Id,
	place:   Affine,
	opacity: f32,
}

// Frame is everything the screen, the export and the player need at time t.
Frame :: struct {
	cut:      Id,
	rel:      f64,
	camera:   Camera,
	layers:   []Layer_Draw,
	subtitle: Id, // 0 = none
}

Key_Query :: struct {
	cut:    Id,
	target: Id,
	prop:   Prop,
}

// Lookup holds one cut's keys by property, its swaps by layer, and where
// each image sits, so a frame costs one pass over the tables.
Lookup :: struct {
	cut:    Id,
	keys:   map[Key_Query][dynamic]Key,
	swaps:  map[Id][dynamic]Swap,
	images: map[Id]int,
}

// frame_build evaluates the project at time t (frames, may be fractional).
// TODO(perf): it reads every key and swap once; an index of children by cut
// would make it read only its own cut (design/0-proposal.md section 14).
frame_build :: proc(p: ^Project, t: f64, allocator := context.allocator) -> Frame {
	ci, start, ok := cut_find(p, int(math.floor(t)))
	if !ok {
		return Frame{}
	}
	look := lookup_build(p, p.cuts[ci].id, context.temp_allocator)
	rel := f32(t) - f32(start)
	cam := camera_get(p, look, rel)
	draws := make([dynamic]Layer_Draw, 0, len(p.layers), allocator)
	for l in p.layers {
		d, visible := layer_draw_build(p, look, l, rel, cam)
		if visible {
			append(&draws, d)
		}
	}
	sub := subtitle_find(p, look.cut, int(rel))
	return Frame{cut = look.cut, rel = f64(rel), camera = cam, layers = draws[:], subtitle = sub}
}

lookup_build :: proc(p: ^Project, cut: Id, allocator := context.allocator) -> Lookup {
	context.allocator = allocator
	look := Lookup {
		cut    = cut,
		keys   = make(map[Key_Query][dynamic]Key, 16, allocator),
		swaps  = make(map[Id][dynamic]Swap, 16, allocator),
		images = make(map[Id]int, len(p.images), allocator),
	}
	for k in p.keys {
		if k.cut == cut {
			q := Key_Query{k.cut, k.target, k.prop}
			list := look.keys[q]
			append(&list, k)
			look.keys[q] = list
		}
	}
	for s in p.swaps {
		if s.cut == cut {
			list := look.swaps[s.layer]
			append(&list, s)
			look.swaps[s.layer] = list
		}
	}
	for img, i in p.images {
		look.images[img.id] = i
	}
	return look
}

camera_get :: proc(p: ^Project, look: Lookup, rel: f32) -> Camera {
	c := look.cut
	return Camera {
		x = keys_value_get(look.keys[{c, CAMERA, .Cam_X}][:], rel, f32(p.width) / 2),
		y = keys_value_get(look.keys[{c, CAMERA, .Cam_Y}][:], rel, f32(p.height) / 2),
		zoom = keys_value_get(look.keys[{c, CAMERA, .Cam_Zoom}][:], rel, 1),
		rot = keys_value_get(look.keys[{c, CAMERA, .Cam_Rot}][:], rel, 0),
	}
}

layer_draw_build :: proc(p: ^Project, look: Lookup, l: Layer, rel: f32, cam: Camera) -> (Layer_Draw, bool) {
	img := swaps_image_get(look.swaps[l.id][:], int(rel))
	idx, found := look.images[img]
	if l.hidden || img == EMPTY || !found {
		return {}, false
	}
	op := keys_value_get(look.keys[{look.cut, l.id, .Opacity}][:], rel, l.opacity)
	place := affine_apply(view_build(p, cam, l.depth), local_build(l, p.images[idx]))
	return Layer_Draw{layer = l.id, image = img, place = place, opacity = op}, op > 0
}

// view_build maps world to frame pixels. depth scales every camera effect:
// pan by depth, zoom by zoom^depth, roll by rot*depth. Depth 0 = no camera.
view_build :: proc(p: ^Project, cam: Camera, depth: f32) -> Affine {
	cx, cy := f32(p.width) / 2, f32(p.height) / 2
	px := cx + (cam.x - cx) * depth
	py := cy + (cam.y - cy) * depth
	zoom := math.pow(max(cam.zoom, 1e-6), depth)
	m := affine_apply(translation_build(cx, cy), scaling_build(zoom))
	m = affine_apply(m, rotation_build(-cam.rot * depth))
	return affine_apply(m, translation_build(-px, -py))
}

// local_build places the image centre at the layer position.
local_build :: proc(l: Layer, img: Image) -> Affine {
	m := affine_apply(translation_build(l.x, l.y), rotation_build(l.rot))
	m = affine_apply(m, scaling_build(l.scale))
	return affine_apply(m, translation_build(-f32(img.w) / 2, -f32(img.h) / 2))
}

// keys_value_get interpolates one property's keys (any order) at rel.
keys_value_get :: proc(keys: []Key, rel: f32, fallback: f32) -> f32 {
	a, b := keys_around_find(keys, rel)
	if a < 0 && b < 0 {
		return fallback
	}
	if a < 0 {
		return keys[b].value
	}
	if b < 0 {
		return keys[a].value
	}
	ka, kb := keys[a], keys[b]
	u := ease_apply(ka.ease, (rel - f32(ka.rel)) / f32(kb.rel - ka.rel))
	if ka.prop == .Cam_Zoom {
		return zoom_between_get(ka.value, kb.value, u)
	}
	return ka.value + (kb.value - ka.value) * u
}

// zoom_between_get interpolates in log space: equal time gives equal zoom ratio.
zoom_between_get :: proc(a, b, u: f32) -> f32 {
	la, lb := math.ln(max(a, 1e-6)), math.ln(max(b, 1e-6))
	return math.exp(la + (lb - la) * u)
}

// keys_around_find gives the last key at or before rel and the first after.
keys_around_find :: proc(keys: []Key, rel: f32) -> (before, after: int) {
	before, after = -1, -1
	for k, i in keys {
		if f32(k.rel) <= rel {
			if before < 0 || k.rel > keys[before].rel {
				before = i
			}
		} else if after < 0 || k.rel < keys[after].rel {
			after = i
		}
	}
	return
}

// swaps_image_get gives the image shown at rel: the last swap at or before it.
swaps_image_get :: proc(swaps: []Swap, rel: int) -> Id {
	best := -1
	for s, i in swaps {
		if s.rel <= rel && (best < 0 || s.rel >= swaps[best].rel) {
			best = i
		}
	}
	return best < 0 ? EMPTY : swaps[best].image
}

// keys_list gives one property's keys. For edits, not for every frame.
keys_list :: proc(p: ^Project, q: Key_Query, allocator := context.allocator) -> []Key {
	out := make([dynamic]Key, 0, 4, allocator)
	for k in p.keys {
		if k.cut == q.cut && k.target == q.target && k.prop == q.prop {
			append(&out, k)
		}
	}
	return out[:]
}

value_get :: proc(p: ^Project, q: Key_Query, rel: f32, fallback: f32) -> f32 {
	return keys_value_get(keys_list(p, q, context.temp_allocator), rel, fallback)
}

image_get :: proc(p: ^Project, cut, layer: Id, rel: int) -> Id {
	swaps := make([dynamic]Swap, 0, 4, context.temp_allocator)
	for s in p.swaps {
		if s.cut == cut && s.layer == layer {
			append(&swaps, s)
		}
	}
	return swaps_image_get(swaps[:], rel)
}

subtitle_find :: proc(p: ^Project, cut: Id, rel: int) -> Id {
	for s in p.subtitles {
		if s.cut == cut && s.rel_in <= rel && rel < s.rel_out {
			return s.id
		}
	}
	return 0
}

image_index_find :: proc(p: ^Project, id: Id) -> int {
	if id == EMPTY {
		return -1
	}
	for img, i in p.images {
		if img.id == id {
			return i
		}
	}
	return -1
}
