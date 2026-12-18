package app

import "core:fmt"
import "core:os"
import "core:strings"
import "../store"

// Desktop entry: reel <project folder or .reelpack> [fonts folder]
// A folder without project.reel becomes a new project: one cut per image.
// A .reelpack opens in the player only.
main :: proc() {
	dir := len(os.args) > 1 ? os.args[1] : "."
	fonts := len(os.args) > 2 ? os.args[2] : "assets/fonts"
	player := strings.has_suffix(dir, store.PACK_EXT)
	if player {
		err: store.Error
		if dir, err = pack_unpack(dir); err.code != .None {
			fmt.eprintln(err.message, err.fix)
			os.exit(1)
		}
	}
	a: App
	a.player = player
	if !app_open(&a, dir, fonts) {
		fmt.eprintln("Reel cannot open a window. Check that SDL3 and SDL3_ttf are installed.")
		os.exit(1)
	}
	if a.error.code != .None {
		fmt.eprintln(a.error.message, a.error.fix)
	}
	if a.player {
		a.ed.on = false
		a.play = {playing = true}
	}
	for app_step(&a) {
	}
	app_close(&a)
}
