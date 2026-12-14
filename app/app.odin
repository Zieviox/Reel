// Package app is the shell: it owns the state, reads input, runs the core,
// and draws through the wrappers. It never imports a library directly.
package app

import "core:mem/virtual"
import "core:path/filepath"
import core "../core"
import img "../img"
import pf "../platform"
import store "../store"
import tx "../text"

Slot :: struct {
	tex:   pf.Texture,
	stamp: i64,
	ok:    bool,
}

Drag :: enum u8 {
	None,
	Stage,
	Track,
}

App :: struct {
	plat:     pf.Platform,
	text:     tx.Text,
	project:  core.Project,
	arena:    virtual.Arena, // project strings
	history:  core.History,
	play:     core.Play_State,
	dir:      string,
	textures: map[core.Id]Slot,
	events:   [dynamic]pf.Event,
	drag:     Drag,
	last:     f64,
	scanned:  f64,
	error:    store.Error,
	running:  bool,
}

SCAN_SECONDS :: 2

// app_open opens the window and the project in dir (new if there is none).
app_open :: proc(a: ^App, dir, fonts: string, headless := false) -> bool {
	ok: bool
	a.plat, ok = pf.platform_open("Reel", 1280, 800, headless)
	if !ok {
		return false
	}
	body, _ := filepath.join({fonts, "NotoSans.ttf"}, context.temp_allocator)
	icons, _ := filepath.join({fonts, "MaterialSymbolsOutlined.ttf"}, context.temp_allocator)
	a.text, ok = tx.text_open(pf.renderer_handle_get(&a.plat), body, icons)
	if !ok {
		return false
	}
	a.dir = dir
	project_open(a)
	a.last = pf.time_get()
	a.running = true
	return true
}

app_close :: proc(a: ^App) {
	if a.error.code == .None {
		_ = store.project_save(&a.project, a.dir)
	}
	for _, s in a.textures {
		pf.texture_delete(s.tex)
	}
	delete(a.textures)
	delete(a.events)
	core.history_delete(&a.history)
	core.project_delete(&a.project)
	virtual.arena_destroy(&a.arena)
	tx.text_close(&a.text)
	pf.platform_close(&a.plat)
}

// project_open loads the project, or makes one from the folder's images.
project_open :: proc(a: ^App) {
	p, err := store.project_load(a.dir, virtual.arena_allocator(&a.arena))
	if err.code == .None {
		a.project = p
		return
	}
	if err.code != .Not_Found {
		a.error = err
		return
	}
	a.project = core.project_create(24, 1920, 1080)
	a.project.folder = a.dir
	folder_sync(a)
	ids := make([]core.Id, len(a.project.images), context.temp_allocator)
	for im, i in a.project.images {
		ids[i] = im.id
	}
	if len(a.project.images) > 0 {
		a.project.width, a.project.height = a.project.images[0].w, a.project.images[0].h
	}
	core.ops_apply(&a.project, core.cuts_from_images_create(&a.project, ids, context.temp_allocator), context.temp_allocator)
	_ = store.project_save(&a.project, a.dir)
}

// folder_sync adds new images of the live folder and updates changed ones.
folder_sync :: proc(a: ^App) -> bool {
	if a.project.folder == "" {
		return false
	}
	files := store.folder_scan(a.project.folder, context.temp_allocator)
	for i in core.library_stale_list(&a.project, files, context.temp_allocator) {
		path := image_path_get(a, files[i].path)
		files[i].w, files[i].h, _ = img.size_read(path)
	}
	ops := core.library_sync_build(&a.project, files, context.temp_allocator, virtual.arena_allocator(&a.arena))
	core.ops_apply(&a.project, ops, context.temp_allocator)
	return len(ops) > 0
}

image_path_get :: proc(a: ^App, path: string) -> string {
	if filepath.is_abs(path) {
		return path
	}
	base := a.project.folder != "" ? a.project.folder : a.dir
	full, _ := filepath.join({base, path}, context.temp_allocator)
	return full
}

// app_step runs one frame: input, time, live folder, draw.
app_step :: proc(a: ^App) -> bool {
	clear(&a.events)
	pf.events_poll(&a.plat, &a.events)
	for e in a.events {
		input_apply(a, e)
	}
	now := pf.time_get()
	a.play = core.play_apply(&a.project, a.play, {dt = now - a.last})
	a.last = now
	if now - a.scanned > SCAN_SECONDS {
		a.scanned = now
		if folder_sync(a) {
			_ = store.project_save(&a.project, a.dir)
		}
	}
	screen_draw(a)
	free_all(context.temp_allocator)
	return a.running
}
