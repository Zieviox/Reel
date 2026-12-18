package platform

import "base:runtime"
import "core:c"
import "core:os"
import "core:strings"
import "core:sync"
import sdl "vendor:sdl3"

// Files: the system's open dialog, and reading files that may be APK
// assets or content:// addresses (Android) as well as plain paths.

Pick_Filter :: enum u8 {
	Images,
	Sounds,
}

Picks :: struct {
	mutex: sync.Mutex,
	done:  [dynamic][]string, // heap copies until events_poll takes them
}

// file_pick opens the system's open dialog. The answer comes later as a
// Files event.
file_pick :: proc(p: ^Platform, filter: Pick_Filter, many: bool) {
	@(static) images := [1]sdl.DialogFileFilter{{"Images", "png;jpg;jpeg;bmp;tga;gif;psd"}}
	@(static) sounds := [1]sdl.DialogFileFilter{{"Sounds", "wav;ogg"}}
	f := &images if filter == .Images else &sounds
	sdl.ShowOpenFileDialog(picked_on, p.picks, p.window, raw_data(f[:]), 1, nil, many)
}

// picked_on: SDL's callback (filelist nil = error, empty = cancelled).
picked_on :: proc "c" (userdata: rawptr, filelist: [^]cstring, filter: c.int) {
	context = runtime.default_context()
	picks := (^Picks)(userdata)
	paths := make([dynamic]string)
	for i := 0; filelist != nil && filelist[i] != nil; i += 1 {
		append(&paths, strings.clone_from_cstring(filelist[i]))
	}
	sync.lock(&picks.mutex)
	append(&picks.done, paths[:])
	sync.unlock(&picks.mutex)
}

// picks_take turns the dialog answers into Files events.
picks_take :: proc(p: ^Platform, out: ^[dynamic]Event) {
	sync.lock(&p.picks.mutex)
	defer sync.unlock(&p.picks.mutex)
	for paths in p.picks.done {
		files := make([]string, len(paths), context.temp_allocator)
		for path, i in paths {
			files[i] = strings.clone(path, context.temp_allocator)
			delete(path)
		}
		delete(paths)
		append(out, Event{kind = .Files, files = files})
	}
	clear(&p.picks.done)
}

// file_load reads a whole file: a path, an APK asset (Android) or a
// content:// address.
file_load :: proc(path: string, allocator := context.allocator) -> ([]u8, bool) {
	size: c.size_t
	data := sdl.LoadFile(strings.clone_to_cstring(path, context.temp_allocator), &size)
	if data == nil {
		return nil, false
	}
	defer sdl.free(data)
	out := make([]u8, int(size), allocator)
	copy(out, ([^]u8)(data)[:size])
	return out, true
}

// file_copy copies from (any address file_load reads) to a plain path.
file_copy :: proc(from, to: string) -> bool {
	data, ok := file_load(from, context.temp_allocator)
	return ok && os.write_entire_file(to, data) == nil
}

// pref_path_get: a folder only Reel writes (Android: the app's own
// storage), ending in a separator.
pref_path_get :: proc(allocator := context.allocator) -> string {
	p := sdl.GetPrefPath("Reel", "Reel")
	if p == nil {
		return ""
	}
	defer sdl.free(rawptr(p))
	return strings.clone_from_cstring(cstring(p), allocator)
}

// url_open opens an address (a file:// folder shows in the file manager).
url_open :: proc(url: string) -> bool {
	return sdl.OpenURL(strings.clone_to_cstring(url, context.temp_allocator))
}
