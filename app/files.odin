package app

import "core:fmt"
import "core:path/filepath"
import "core:strings"
import "../core"
import pf "../platform"
import "../store"
import "../ui"

// Library files (journeys J1, J6, J9 in design/0-ux-plan.md): pick
// images or a sound, replace a file everywhere, find missing files, set
// unused ones aside. Picked files are copied into the live folder, so the
// project stays one folder (and content:// addresses on Android become
// files).

Pick_For :: enum u8 {
	None,
	Images,
	Sound,
	Music, // a music bed: plays from the animatic's start (Sound.cut 0)
	Replace,
	Relink,
}

// Pick: what the open dialog's answer is for.
Pick :: struct {
	purpose: Pick_For,
	media:   core.Id,
}

// file_command_run: the library's commands; false when c is none of them.
file_command_run :: proc(a: ^App, c: ui.Command) -> bool {
	switch c.fn {
	case "media_add":
		file_pick_start(a, {.Images, 0}, .Images, true)
	case "sound_add", "music_add":
		file_pick_start(a, {.Sound if c.fn == "sound_add" else .Music, 0}, .Sounds, false)
	case "media_replace":
		if m, ok := image_nth(&a.project, at_index(c.at)); ok {
			file_pick_start(a, {.Replace, m.id}, .Images, false)
		}
	case "relink":
		if m, ok := missing_nth(a, at_index(c.at)); ok {
			file_pick_start(a, {.Relink, m.id}, .Images if m.kind == .Image else .Sounds, false)
		}
	case "media_remove_unused":
		unused_remove(a)
	case "add_cuts", "add_layers":
		added_place(a, c.fn == "add_cuts")
	case:
		return false
	}
	return true
}

file_pick_start :: proc(a: ^App, pick: Pick, filter: pf.Pick_Filter, many: bool) {
	a.ed.pick = pick
	pf.file_pick(&a.plat, filter, many)
}

// files_apply: the open dialog's answer (no files: cancelled).
files_apply :: proc(a: ^App, files: []string) {
	pick := a.ed.pick
	a.ed.pick = {}
	if len(files) == 0 {
		return
	}
	switch pick.purpose {
	case .None:
	case .Images:
		images_take(a, files)
	case .Sound, .Music:
		sound_take(a, files[0], pick.purpose == .Music)
	case .Replace:
		replace_take(a, pick.media, files[0])
	case .Relink:
		relink_take(a, pick.media, files[0])
	}
	a.ed.dirty = true
}

// file_take: a picked file as a library path: a file inside the project
// folder stays; any other is copied into the live folder.
file_take :: proc(a: ^App, from: string) -> (string, bool) {
	if rel, ok := project_rel_get(a, from); ok {
		return rel, true
	}
	data, ok := pf.file_load(from, context.temp_allocator)
	if !ok {
		return "", false
	}
	folder := a.project.folder if a.project.folder != "" else "."
	name := core.file_name_build(from, data[:min(len(data), 16)], context.temp_allocator)
	written, err := store.media_file_write(media_path_get(a, folder), name, data, context.temp_allocator)
	if err.code != .None {
		a.error = err
		return "", false
	}
	path, _ := filepath.join({folder, written}, context.temp_allocator)
	return project_string(a, path), true
}

// project_rel_get: path relative to the project folder, when inside it.
project_rel_get :: proc(a: ^App, path: string) -> (string, bool) {
	if strings.has_prefix(path, "content://") || !filepath.is_abs(path) {
		return "", false
	}
	dir, _ := filepath.abs(a.dir, context.temp_allocator)
	rel, err := filepath.rel(dir, path, context.temp_allocator)
	if err != .None || strings.has_prefix(rel, "..") {
		return "", false
	}
	return project_string(a, rel), true
}

// media_by_path_find: the library item of a path (after folder_sync).
media_by_path_find :: proc(a: ^App, path: string) -> (core.Media, bool) {
	for m in a.project.media {
		if m.path == path {
			return m, true
		}
	}
	return {}, false
}

missing_nth :: proc(a: ^App, n: int) -> (core.Media, bool) {
	i := 0
	for m in a.project.media {
		if m.stamp == 0 {
			if i == n {
				return m, true
			}
			i += 1
		}
	}
	return {}, false
}

// missing_sheet_open: after load, the Missing sheet opens by itself
// when files are missing (decided 2026-12-14).
missing_sheet_open :: proc(a: ^App) {
	for m in a.project.media {
		if m.stamp == 0 {
			ui.ui_actions_run(&a.ed.ui, `[{"t":"go","nav":{"type":">>","to":"Missing"}}]`)
			return
		}
	}
}

// added_text_get: the Add images dialog's question.
added_text_get :: proc(a: ^App) -> string {
	return fmt.tprintf("Put the %d new pictures in as one cut each, or as layers at the playhead?", len(a.ed.added))
}
