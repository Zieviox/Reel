// Package core holds Reel's records and pure procs: no I/O, no libraries.
// Time is in frames at Project.fps. A child's time (`rel`) is relative to
// the start of its cut, so moving a cut never edits its children.
package core

// Id names a record. 0 means "none".
Id :: distinct u32

// CAMERA is the Key.target value for the camera (layer ids start at 1).
CAMERA :: Id(0)

// EMPTY is the Swap.image value that shows nothing.
EMPTY :: Id(0)

FORMAT :: 1

Prop :: enum u8 {
	Cam_X,
	Cam_Y,
	Cam_Zoom,
	Cam_Rot,
	Opacity,
}

Project :: struct {
	format:         int,
	fps:            int,
	width:          int,
	height:         int,
	folder:         string, // the live folder: its images join the library at once
	next_id:        Id,
	images:         [dynamic]Image,
	layers:         [dynamic]Layer, // draw order: first = back
	cuts:           [dynamic]Cut, // play order
	keys:           [dynamic]Key,
	swaps:          [dynamic]Swap,
	subtitles:      [dynamic]Subtitle,
	sounds:         [dynamic]Sound,
	subtitle_style: Subtitle_Style,
}

// Image is a library item. path is relative to the live folder when it is
// inside it. stamp changes when the file changes (a texture must reload).
Image :: struct {
	id:    Id,
	path:  string,
	w:     int,
	h:     int,
	stamp: i64,
}

Layer :: struct {
	id:      Id,
	name:    string,
	x:       f32,
	y:       f32,
	scale:   f32,
	rot:     f32, // degrees
	depth:   f32, // 1 = fixed in the world, 0 = fixed to the screen
	opacity: f32,
	hidden:  bool,
}

// Cut is one shot. wait = true: playback stops at its end until a click.
Cut :: struct {
	id:     Id,
	length: int,
	wait:   bool,
	name:   string,
}

Key :: struct {
	id:     Id,
	cut:    Id,
	target: Id, // CAMERA or a layer id
	prop:   Prop,
	rel:    int,
	value:  f32,
	ease:   Ease, // shapes the segment from this key to the next one
}

Swap :: struct {
	id:    Id,
	cut:   Id,
	layer: Id,
	rel:   int,
	image: Id, // EMPTY shows nothing
}

Subtitle :: struct {
	id:      Id,
	cut:     Id,
	rel_in:  int,
	rel_out: int,
	text:    string,
	speaker: string,
}

// Sound with cut = 0 is a music bed of the whole animatic: rel is from frame 0.
Sound :: struct {
	id:     Id,
	cut:    Id,
	file:   string,
	rel:    int,
	length: int,
	gain:   f32,
}

project_create :: proc(fps, width, height: int) -> Project {
	p := Project{format = FORMAT, fps = fps, width = width, height = height, next_id = 1}
	p.subtitle_style = SUBTITLE_STYLES[.Box]
	return p
}

project_delete :: proc(p: ^Project) {
	delete(p.images)
	delete(p.layers)
	delete(p.cuts)
	delete(p.keys)
	delete(p.swaps)
	delete(p.subtitles)
	delete(p.sounds)
	p^ = {}
}

layer_create :: proc(id: Id, x, y: f32) -> Layer {
	return Layer{id = id, x = x, y = y, scale = 1, depth = 1, opacity = 1}
}
