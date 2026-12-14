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
	warnings: []store.Warning, // text file lines Reel kept without understanding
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
	a.text, ok = tx.text_open(pf.renderer_handle_get(&a.plat), font_paths_get(fonts))
	if !ok {
		return false
	}
	a.dir = dir
	project_open(a)
	a.last = pf.time_get()
	a.running = true
	return true
}

font_paths_get :: proc(fonts: string) -> [tx.Face]string {
	names := [tx.Face]string {
		.Body   = "NotoSans.ttf",
		.Medium = "NotoSans-Medium.ttf",
		.Semibold = "NotoSans-SemiBold.ttf",
		.Icons  = "MaterialSymbolsOutlined.ttf",
	}
	out: [tx.Face]string
	for name, face in names {
		out[face], _ = filepath.join({fonts, name}, context.temp_allocator)
	}
	return out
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
	p, err, warnings := store.project_load(a.dir, virtual.arena_allocator(&a.arena))
	if err.code == .None {
		a.project, a.warnings = p, warnings
		folder_sync(a)
		return
	}
	if err.code != .Not_Found {
		a.error = err
		return
	}
	a.project = core.project_create(24, 1920, 1080)
	a.project.folder = "."
	folder_sync(a)
	ids := make([dynamic]core.Id, 0, len(a.project.media), context.temp_allocator)
	for m in a.project.media {
		if m.kind == .Image {
			append(&ids, m.id)
		}
	}
	if len(ids) > 0 {
		first := a.project.media[core.media_index_find(&a.project, ids[0])]
		a.project.width, a.project.height = first.w, first.h
	}
	core.ops_apply(&a.project, core.cuts_from_images_create(&a.project, ids[:], context.temp_allocator), context.temp_allocator)
	_ = store.project_save(&a.project, a.dir)
}

// folder_sync adds new files of the live folder, and checks every library
// file for a change or a loss (stamp 0 = missing).
folder_sync :: proc(a: ^App) -> bool {
	files: [dynamic]core.Folder_File
	files.allocator = context.temp_allocator
	if a.project.folder != "" {
		found := store.folder_scan(media_path_get(a, a.project.folder), a.project.folder, context.temp_allocator)
		append(&files, ..found)
	}
	unseen := core.library_unseen_list(&a.project, files[:], context.temp_allocator)
	for path in unseen {
		append(&files, store.file_stat(media_path_get(a, path), path))
	}
	for i in core.library_stale_list(&a.project, files[:], context.temp_allocator) {
		files[i].w, files[i].h, _ = img.size_read(media_path_get(a, files[i].path))
	}
	ops := core.library_sync_build(&a.project, files[:], context.temp_allocator, virtual.arena_allocator(&a.arena))
	core.ops_apply(&a.project, ops, context.temp_allocator)
	return len(ops) > 0
}

// media_path_get turns a library path (relative to the project folder,
// or absolute) into a path to open.
media_path_get :: proc(a: ^App, path: string) -> string {
	if filepath.is_abs(path) {
		return path
	}
	full, _ := filepath.join({a.dir, path}, context.temp_allocator)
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
