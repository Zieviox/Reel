package app

import "core:strconv"
import "core:strings"
import core "../core"
import pf "../platform"
import ui "../ui"

// The layout's custom elements (~stage, ~timeline, ~board) and its
// pictures (library images in rows), drawn by the app.

custom_draw :: proc(data: rawptr, c: ui.Custom) {
	a := (^App)(data)
	box := ui.rect_cut(c.clip, c.box) if c.clip != {} else c.box
	if box.w <= 0 || box.h <= 0 {
		return
	}
	pf.clip_set(&a.plat, box)
	switch c.name {
	case "":
		picture_draw(a, c.picture, c.box)
	case "stage":
		pf.rect_fill(&a.plat, c.box, BACK)
		stage_draw(a, c.box)
		pf.clip_set(&a.plat, box)
		stage_chip_draw(a, c.box)
	case "timeline":
		timeline_draw(a, c.box)
	case "board":
		board_draw(a, c.box)
	}
}

// picture_draw: a library image ("file:" + its path) filling the box,
// cut to it (the middle shows).
picture_draw :: proc(a: ^App, address: string, box: pf.Rect) {
	path := strings.trim_prefix(address, "file:")
	for m in a.project.media {
		if m.path != path || m.w <= 0 || m.h <= 0 {
			continue
		}
		t, ok := texture_get(a, m.id)
		if !ok {
			return
		}
		s := max(box.w / f32(m.w), box.h / f32(m.h))
		x := box.x + (box.w - f32(m.w) * s) / 2
		y := box.y + (box.h - f32(m.h) * s) / 2
		pf.quad_draw(&a.plat, t, core.affine_apply(core.translation_build(x, y), core.scaling_build(s)), 1)
		return
	}
}

// at_index: the item's place from a run's data path ("MEDIA,3" is 3).
at_index :: proc(at: string) -> int {
	i := strings.last_index_byte(at, ',')
	n, ok := strconv.parse_int(at[i + 1:])
	return n if ok && i >= 0 else -1
}

// image_nth: the n-th image of the library (the Images sheet's order).
image_nth :: proc(p: ^core.Project, n: int) -> (core.Media, bool) {
	count := 0
	for m in p.media {
		if m.kind != .Image {
			continue
		}
		if count == n {
			return m, true
		}
		count += 1
	}
	return {}, false
}

// swap_run: a tap on an image in the Images sheet: with a layer selected,
// the layer shows it from the playhead on; else it becomes a new layer.
swap_run :: proc(a: ^App, cur: Cursor, at: string) {
	m, ok := image_nth(&a.project, at_index(at))
	if !ok || !cur.ok {
		return
	}
	if a.ed.sel.kind == .Layer {
		edit_run(a, core.swap_set(&a.project, cur.cut, a.ed.sel.id, cur.rel, m.id))
		return
	}
	id := a.project.next_id
	edit_run(a, core.layer_add(&a.project, m.id, cur.cut, cur.rel, project_string(a, m.name)))
	a.ed.sel = {.Layer, id}
}

// layer_select_run: a tap on a row of the Layers sheet (top layer first).
layer_select_run :: proc(a: ^App, at: string) {
	n := len(a.project.layers) - 1 - at_index(at)
	if n >= 0 && n < len(a.project.layers) {
		a.ed.sel = {.Layer, a.project.layers[n].id}
	}
}

// shown_image_get: the image the selected layer shows at the playhead.
shown_image_get :: proc(a: ^App) -> core.Id {
	cur := cursor_get(a)
	if a.ed.sel.kind != .Layer || !cur.ok {
		return 0
	}
	return core.image_get(&a.project, cur.cut, a.ed.sel.id, cur.rel)
}
