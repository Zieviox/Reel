package app

import "core:fmt"
import "core:os"

// Desktop entry: reel <project folder> [fonts folder]
// A folder without project.reel becomes a new project: one cut per image.
main :: proc() {
	dir := len(os.args) > 1 ? os.args[1] : "."
	fonts := len(os.args) > 2 ? os.args[2] : "assets/fonts"
	a: App
	if !app_open(&a, dir, fonts) {
		fmt.eprintln("Reel cannot open a window. Check that SDL3 and SDL3_ttf are installed.")
		os.exit(1)
	}
	if a.error.code != .None {
		fmt.eprintln(a.error.message, a.error.fix)
	}
	for app_step(&a) {
	}
	app_close(&a)
}
