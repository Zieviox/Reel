package reel_android

import "base:runtime"
import "core:os"
import app "../../app"

// SDL's Java side (SDLActivity) loads libmain.so and calls the
// function ReelActivity names: reel_main (the vendor bindings already
// declare SDL_main).
// The one argument is a pack the person opened (a content:// address),
// else there is none and Reel opens PROJECT_DIR (made if missing; an
// empty folder is a new project).
// Fonts and layouts come from the APK's assets (SDL reads relative
// paths there).

// PROJECT_DIR: projects live in /sdcard/Reel (All files access).
PROJECT_DIR :: "/sdcard/Reel/Demo"

// android_main starts Odin's runtime as its own entry point does
// (base:runtime entry_unix), then runs Reel.
@(export, link_name = "reel_main")
android_main :: proc "c" (argc: i32, argv: [^]cstring) -> i32 {
	runtime.args__ = argv[:argc]
	context = runtime.default_context()
	runtime._startup_runtime()
	dir := os.args[1] if len(os.args) > 1 else PROJECT_DIR
	_ = os.make_directory_all(PROJECT_DIR)
	code := app.reel_run(dir, "fonts")
	runtime._cleanup_runtime()
	return i32(code)
}
