package app

import "core:fmt"
import "core:os"
import "core:strings"
import "../store"

// Desktop: reel <project folder or .reelpack> [fonts folder]
// A folder without project.reel becomes a new project: one cut per image.
// A .reelpack (or any content:// address) opens in the player only.

// Android starts in android/entry (SDL_main), which calls reel_run.
main :: proc() {
	dir := os.args[1] if len(os.args) > 1 else "."
	fonts := os.args[2] if len(os.args) > 2 else "assets/fonts"
	os.exit(reel_run(dir, fonts))
}

// reel_run opens a project folder (or a pack, player only) and runs
// until the window closes.
reel_run :: proc(dir, fonts: string) -> int {
	dir := dir
	player := strings.has_suffix(dir, store.PACK_EXT) || strings.has_prefix(dir, "content://")
	if player {
		err: store.Error
		if dir, err = pack_unpack(dir); err.code != .None {
			fmt.eprintln(err.message, err.fix)
			return 1
		}
	}
	a: App
	a.player = player
	if !app_open(&a, dir, fonts) {
		fmt.eprintln("Reel cannot open a window. Check that SDL3 and SDL3_ttf are installed.")
		return 1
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
	return 0
}
