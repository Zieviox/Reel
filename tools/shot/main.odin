// Shot: draws Reel headless (no screen) at given frames and saves TGA files.
// Run: odin run tools/shot -- <project folder> <out folder> <w> <h> <frame>...
// Used to check the look without a device; measures draw time too.
package shot

import "core:bytes"
import "core:fmt"
import "core:image"
import "core:image/tga"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:time"
import app "../../app"
import pf "../../platform"

shot_save :: proc(a: ^app.App, path: string) {
	px, w, h := pf.pixels_read(&a.plat, context.temp_allocator)
	im := image.Image{width = w, height = h, channels = 4, depth = 8}
	bytes.buffer_init(&im.pixels, px)
	if err := tga.save_to_file(path, &im); err != nil {
		fmt.eprintln("cannot write", path, err)
	}
	bytes.buffer_destroy(&im.pixels)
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
	for arg, i in os.args[5:] {
		f, _ := strconv.parse_f64(arg)
		a.play.t = f
		a.play.waiting = i % 2 == 1
		start := time.tick_now()
		app.screen_draw(&a)
		ms := time.duration_milliseconds(time.tick_since(start))
		out, _ := filepath.join({os.args[2], fmt.tprintf("shot-%d.tga", i)}, context.temp_allocator)
		shot_save(&a, out)
		fmt.printfln("frame %v: drawn in %.2f ms (software renderer) -> %s", f, ms, out)
	}
	app.app_close(&a)
}
