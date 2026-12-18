package app

import "core:encoding/json"
import "core:fmt"
import "core:strconv"
import "../core"
import pf "../platform"
import tx "../text"
import "../ui"

// camera_ops_build: camera keys at the playhead that keep the world point
// under pose.from under pose.to, zoomed and rolled by the pose.
camera_ops_build :: proc(a: ^App, ps: Pose) -> []core.Op {
	cur := cursor_get(a)
	if !cur.ok {
		return nil
	}
	c := [2]f32{f32(a.project.width) / 2, f32(a.project.height) / 2}
	g := a.ed.grab
	w := camera_point_get(g.cam, ps.from, c)
	cam := g.cam
	cam.zoom = clamp(g.cam.zoom * ps.scale, 0.05, 50)
	cam.rot = g.cam.rot - ps.turn // the picture turns with the fingers
	off := camera_point_get({0, 0, cam.zoom, cam.rot}, ps.to, c)
	cam.x, cam.y = w.x - off.x, w.y - off.y
	return core.camera_set(&a.project, cur.cut, cur.rel, cam)
}

// camera_point_get: the world point at frame point f (the inverse of
// core.view_build at depth 1).
camera_point_get :: proc(cam: core.Camera, f, c: [2]f32) -> [2]f32 {
	r := core.affine_point_apply(core.rotation_build(cam.rot), f.x - c.x, f.y - c.y)
	return {cam.x + r.x / cam.zoom, cam.y + r.y / cam.zoom}
}

// layer_ops_build: the layer moves with the fingers (through the camera
// at its depth), scales and rolls about its centre.
layer_ops_build :: proc(a: ^App, ps: Pose) -> []core.Op {
	g := a.ed.grab
	l := g.layer
	inv := core.affine_invert(core.view_build(&a.project, g.cam, l.depth))
	p0 := core.affine_point_apply(inv, ps.from.x, ps.from.y)
	p1 := core.affine_point_apply(inv, ps.to.x, ps.to.y)
	x, y := l.x + p1.x - p0.x, l.y + p1.y - p0.y
	return core.layer_place_set(&a.project, l.id, x, y, l.scale * ps.scale, l.rot + ps.turn)
}

// stage_chip_draw: what Stage gestures change, at the Stage's top left
// (M3 assist chip: 32 dp high, 8 dp corners, 16 dp side padding, label
// large 14 sp; inverse surface so it reads over any picture).
stage_chip_draw :: proc(a: ^App, box: pf.Rect) {
	name: string
	#partial switch a.ed.sel.kind {
	case .Camera:
		name = "Camera"
	case .Layer:
		name = layer_name_get(a, a.ed.sel.id)
	}
	if name == "" {
		return
	}
	_, _, dp := pf.size_get(&a.plat)
	px := int(14 * dp)
	w, h := tx.text_measure(&a.text, .Medium, px, name)
	r := [4]f32{box.x + 8 * dp, box.y + 8 * dp, w + 32 * dp, 32 * dp}
	corners := [4]f32{8 * dp, 8 * dp, 8 * dp, 8 * dp}
	pf.shape_fill(&a.plat, ui.rounded_points(r, corners, 0), ui.ui_colour_get(&a.ed.ui, "inverse-surface", 0.9))
	tx.text_draw(&a.text, .Medium, px, name, r[0] + 16 * dp, r[1] + (r[3] - h) / 2, ui.ui_colour_get(&a.ed.ui, "inverse-on-surface"))
}

// Place_At: what the Place sheet's fields show; they are filled again
// when it changes (the person's typing stays until then).
Place_At :: struct {
	sel:   Selection,
	t:     int,
	steps: int,
}

Place_Fields :: struct {
	name: string `json:"PL_NAME"`,
	x:    string `json:"PL_X"`,
	y:    string `json:"PL_Y"`,
	size: string `json:"PL_SIZE"`,
	roll: string `json:"PL_ROLL"`,
}

// place_fields_refresh: the Place sheet (number fields: the one-pointer
// way to place the camera or a layer, WCAG 2.5.1) shows the values now.
place_fields_refresh :: proc(a: ^App) {
	at := Place_At{a.ed.sel, int(a.play.t), len(a.history.undo)}
	if a.play.playing || at == a.ed.place_at {
		return
	}
	a.ed.place_at = at
	n :: proc(v: f32) -> string {return fmt.tprintf("%.6g", v)}
	f: Place_Fields
	#partial switch a.ed.sel.kind {
	case .Camera:
		c := core.frame_build(&a.project, a.play.t, context.temp_allocator).camera
		f = {"", n(c.x), n(c.y), n(c.zoom), n(c.rot)}
	case .Layer:
		l := a.ed.grab.layer
		if i := core.table_index_find(a.project.layers[:], a.ed.sel.id); i >= 0 {
			l = a.project.layers[i]
		}
		f = {l.name, n(l.x), n(l.y), n(l.scale), n(l.rot)}
	}
	out, err := json.marshal(f, allocator = context.temp_allocator)
	if err == nil {
		ui.ui_data_merge(&a.ed.ui, string(out))
	}
}

// place_run: Done on the Place sheet writes the fields (a field that is
// not a number keeps its value).
place_run :: proc(a: ^App) {
	num :: proc(a: ^App, key: string, old: f32) -> f32 {
		v, ok := strconv.parse_f32(ui.ui_text_get(&a.ed.ui, key))
		return v if ok else old
	}
	i := core.table_index_find(a.project.layers[:], a.ed.sel.id)
	if a.ed.sel.kind == .Layer && i >= 0 {
		l := a.project.layers[i]
		l.x, l.y = num(a, "PL_X", l.x), num(a, "PL_Y", l.y)
		l.scale, l.rot = max(num(a, "PL_SIZE", l.scale), 0.01), num(a, "PL_ROLL", l.rot)
		if name := ui.ui_text_get(&a.ed.ui, "PL_NAME"); name != "" {
			l.name = project_string(a, name)
		}
		edit_run(a, core.record_set(l))
	} else if cur := cursor_get(a); a.ed.sel.kind == .Camera && cur.ok {
		c := core.frame_build(&a.project, a.play.t, context.temp_allocator).camera
		c = {num(a, "PL_X", c.x), num(a, "PL_Y", c.y), max(num(a, "PL_SIZE", c.zoom), 0.05), num(a, "PL_ROLL", c.rot)}
		edit_run(a, core.camera_set(&a.project, cur.cut, cur.rel, c))
	}
	a.ed.place_at = {}
}
