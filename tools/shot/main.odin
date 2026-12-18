// Shot: draws Reel headless (no screen) at given frames and saves TGA files.
// Run: odin run tools/shot -- <project folder> <out folder> <w> <h> <frame>...
// A frame can name a subtitle look first: box:100, movie:100, bar:100;
// or edit:100 (the editor with the Timeline) or board:100 (with the Board);
// cam:100 and layer:100 = the editor with the camera or the top layer
// selected.
// SHOT_DP=2 draws at 2 px per dp (a phone).
// Used to check the look without a device; measures draw time too.
package shot

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import "core:time"
import app "../../app"
import core "../../core"
import img "../../img"
import pf "../../platform"

shot_save :: proc(a: ^app.App, path: string) {
	px, w, h := pf.pixels_read(&a.plat, context.temp_allocator)
	if !img.pixels_save(path, {px, w, h}) {
		fmt.eprintln("cannot write", path)
	}
}

// shot_draw draws one "[look:]frame" argument and saves it as shot-<i>.tga.
shot_draw :: proc(a: ^app.App, arg: string, i: int, dir: string) {
	frame := arg
	if look, sep, rest := strings.partition(arg, ":"); sep != "" {
		for st in core.SUBTITLE_STYLES {
			if strings.equal_fold(fmt.tprint(st.look), look) {
				a.project.subtitle_style = st
			}
		}
		frame = rest
	}
	f, _ := strconv.parse_f64(frame)
	a.play.t = f
	a.play.waiting = i % 2 == 1 && !strings.contains(arg, "edit") && !strings.contains(arg, "board") && !strings.contains(arg, ":")
	start := time.tick_now()
	editor_draw(a, arg)
	ms := time.duration_milliseconds(time.tick_since(start))
	out, _ := filepath.join({dir, fmt.tprintf("shot-%d.tga", i)}, context.temp_allocator)
	shot_save(a, out)
	fmt.printfln("%s: drawn in %.2f ms (software renderer) -> %s", arg, ms, out)
}

// editor_draw: "edit:" and "board:" draw the editor (twice: the second
// frame has the layout's scroll sizes); else the player.
editor_draw :: proc(a: ^app.App, arg: string) {
	look, _, _ := strings.partition(arg, ":")
	a.ed.on = look == "edit" || look == "board" || look == "cam" || look == "layer"
	a.ed.board = look == "board"
	a.ed.sel = {}
	if look == "cam" {
		a.ed.sel = {.Camera, 0}
	} else if n := len(a.project.layers); look == "layer" && n > 0 {
		a.ed.sel = {.Layer, a.project.layers[n - 1].id}
	}
	if !a.ed.on {
		app.screen_draw(a)
		return
	}
	for _ in 0 ..< 2 {
		a.ed.dirty = true
		app.editor_frame(a, 0.016)
	}
}

main :: proc() {
	if len(os.args) < 6 {
		fmt.eprintln("Usage: shot <project> <out> <w> <h> <frame>...")
		os.exit(1)
	}
	a: app.App
	if !app.app_open(&a, os.args[1], "assets/fonts", headless = true) {
		fmt.eprintln("cannot open headless")
		os.exit(1)
	}
	w, _ := strconv.parse_int(os.args[3])
	h, _ := strconv.parse_int(os.args[4])
	pf.window_size_set(&a.plat, w, h)
	a.plat.dp, _ = strconv.parse_f32(os.get_env("SHOT_DP", context.temp_allocator))
	for arg, i in os.args[5:] {
		shot_draw(&a, arg, i, os.args[2])
	}
	app.app_close(&a)
}
