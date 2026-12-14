// Package iske_clay draws an Iske view tree with Clay (layout only). It makes
// no choices: what shows and what a tap does come from the tree. Out comes a
// plain draw list (rects, borders, texts, custom boxes, clips) for the host
// to draw, and the actions that pointer and keys send back. Clay's types never
// leave this package.
package iske_clay

import "base:runtime"
import "core:strings"
import clay "clay"
import iske "../../../impl/odin"

// Text_Style: a text's size and line height in px, and its weight.
Text_Style :: struct {
	size:   f32,
	line:   f32,
	weight: int, // 400, 500, 600 ...
	icon:   bool, // a Material Symbol by name
}

// Host: what the wrapper needs from the app.
Host :: struct {
	measure: proc(text: string, style: Text_Style, data: rawptr) -> [2]f32,
	data:    rawptr,
	dp:      f32, // px per dp
	dark:    bool,
	customs: []string, // the custom elements (~name) the host draws
}

Draw_Kind :: enum u8 {
	Rect,
	Border,
	Text,
	Custom,
	Picture, // a picture to draw in the box (text: its address)
	Clip_Start,
	Clip_End,
}

// Draw: one thing to draw, in px. Colours are sRGB with alpha.
Draw :: struct {
	kind:   Draw_Kind,
	box:    [4]f32, // x, y, w, h
	color:  [4]u8,
	radius: [4]f32, // top left, top right, bottom left, bottom right
	widths: [4]f32, // border widths: left, right, top, bottom
	text:   string, // the text, or a custom element's name
	style:  Text_Style,
	key:    string, // a custom element's node key
}

Pop_Kind :: enum u8 {
	None,
	Drawer, // sheets and side drawers: M3 navigation drawer items
	Dialog,
}

// Hit: what a tappable element sends.
Hit :: struct {
	k:      string,
	tap:    iske.Value,
	hold:   iske.Value,
	custom: string, // a custom element's name: its presses are the host's
}

Ui :: struct {
	host:     Host,
	memory:   []u8,
	ctx:      ^clay.Context,
	app:      ^iske.App,
	scale:    f32, // px per dp, with the app's size factor
	text:     f32, // px per sp, with the app's text factor
	size:     [2]f32, // the window, px
	clock:    f64, // seconds drawn (motion)
	in_row:   bool, // laying out the lines inside a list row
	pop:      Pop_Kind, // laying out a pop-up's lines
	under:    clay.Color, // the colour under the row being laid out
	z:        i16, // the layer being laid out (floating parts go over it)
	dialog:   string, // the open dialog's key (its field takes the focus once)
	hits:     map[u32]Hit,
	customs:  [dynamic]Draw,
	pointer:  Pointer,
	fields:   Fields,
	scratch:  runtime.Allocator, // this frame's tree, draws and actions
	alloc:    runtime.Allocator, // the wrapper's own memory
}

ui_create :: proc(app: ^iske.App, host: Host) -> ^Ui {
	u := new(Ui)
	u.app, u.host, u.alloc = app, host, context.allocator
	u.fields.text = make([dynamic]u8)
	u.hits = make(map[u32]Hit)
	u.customs = make([dynamic]Draw)
	size := clay.MinMemorySize()
	u.memory = make([]u8, size)
	arena := clay.CreateArenaWithCapacityAndMemory(uint(size), raw_data(u.memory))
	u.ctx = clay.Initialize(arena, {1, 1}, {handler = clay_error_on})
	clay.SetMeasureTextFunction(text_measure_on, u)
	return u
}

ui_destroy :: proc(u: ^Ui) {
	context.allocator = u.alloc
	delete(u.memory)
	delete(u.hits)
	delete(u.customs)
	focus_end(u)
	delete(u.fields.text)
	delete(u.dialog)
	free(u)
}

clay_error_on :: proc "c" (e: clay.ErrorData) {
	context = runtime.default_context()
	runtime.print_string(strings.string_from_ptr(e.errorText.chars, int(e.errorText.length)))
	runtime.print_string("\n")
}

// text_measure_on: Clay asks the size of a text; the host measures it.
text_measure_on :: proc "c" (s: clay.StringSlice, config: ^clay.TextElementConfig, data: rawptr) -> clay.Dimensions {
	context = runtime.default_context()
	u := (^Ui)(data)
	text := strings.string_from_ptr(s.chars, int(s.length))
	size := u.host.measure(text, style_from(config^), u.host.data)
	return {size.x, size.y}
}

// frame_build lays the tree out at w x h px and gives what to draw. Keep the
// tree (and scratch) alive until the next frame_build: the draw list points
// into it, and taps send the actions in it.
frame_build :: proc(u: ^Ui, root: iske.Value, w, h: f32, dt: f32, scratch := context.temp_allocator) -> []Draw {
	context.allocator = scratch
	u.scratch = scratch
	u.scale = u.host.dp * f32(u.app.sizing.u)
	u.text = u.host.dp * f32(u.app.sizing.t)
	clay.SetCurrentContext(u.ctx)
	u.size = {w, h}
	u.clock += f64(dt)
	clay.SetLayoutDimensions({w, h})
	clay.SetPointerState(u.pointer.pos, u.pointer.down)
	clay.UpdateScrollContainers(!u.pointer.capture && !u.pointer.host, u.pointer.wheel, dt)
	u.pointer.wheel = {}
	clear(&u.hits)
	clear(&u.customs)
	clay.BeginLayout()
	app_layout(u, root)
	cmds := clay.EndLayout(dt)
	return draws_build(u, cmds)
}
