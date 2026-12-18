package app

import "core:fmt"
import "core:path/filepath"
import "core:strings"
import "../core"
import "../store"
import "../ui"

// images_take: picked pictures go into the library (the tray). With more
// than one, the Add pictures dialog asks: as cuts or as layers (UX plan
// section 12).
images_take :: proc(a: ^App, files: []string) {
	paths := make([dynamic]string, 0, len(files), context.temp_allocator)
	for f in files {
		if path, ok := file_take(a, f); ok {
			append(&paths, path)
		}
	}
	folder_sync(a, paths[:])
	project_save(a)
	clear(&a.ed.added)
	for path in paths {
		if m, ok := media_by_path_find(a, path); ok && m.kind == .Image {
			append(&a.ed.added, m.id)
		}
	}
	if len(a.ed.added) > 1 {
		ui.ui_actions_run(&a.ed.ui, `[{"t":"go","nav":{"type":">>","to":"Add pictures"}}]`)
	}
}

// added_place: the Add pictures dialog's answer.
added_place :: proc(a: ^App, as_cuts: bool) {
	defer clear(&a.ed.added)
	ids := a.ed.added[:]
	cur := cursor_get(a)
	if as_cuts {
		edit_run(a, core.cuts_from_images_create(&a.project, ids))
	} else if cur.ok && len(ids) > 0 {
		names := make([]string, len(ids), context.temp_allocator)
		for id, i in ids {
			names[i] = a.project.media[core.media_index_find(&a.project, id)].name
		}
		edit_run(a, core.layers_from_images_create(&a.project, ids, names, cur.cut, cur.rel))
	}
	ui.ui_actions_run(&a.ed.ui, `[{"t":"go","nav":{"type":"<","to":""}}]`)
}

// sound_take: a sound at the playhead in its cut, or a music bed from
// the start (decided 2026-12-14: beds belong to the project).
sound_take :: proc(a: ^App, from: string, music: bool) {
	cur := cursor_get(a)
	path, ok := file_take(a, from)
	if !ok || (!cur.ok && !music) {
		return
	}
	folder_sync(a, {path})
	m, found := media_by_path_find(a, path)
	if !found || m.kind != .Sound {
		return
	}
	id := a.project.next_id
	cut, rel := cur.cut, cur.rel
	if music {
		cut, rel = 0, 0
	}
	edit_run(a, core.sound_add(&a.project, m.id, cut, rel, sound_length_get(a, m.id)))
	a.ed.sel = {.Sound, id}
}

// replace_take: the library item shows the new file everywhere it is
// used (journey J9); its name stays.
replace_take :: proc(a: ^App, id: core.Id, from: string) {
	path, ok := file_take(a, from)
	i := core.media_index_find(&a.project, id)
	if !ok || i < 0 {
		return
	}
	m := a.project.media[i]
	m.path, m.stamp = path, 0
	edit_run(a, core.record_set(m))
	folder_sync(a)
	project_save(a)
}

// relink_take: the picked file for one missing item, then every other
// missing item whose file name is in the same folder (decided
// 2026-12-14). content:// addresses have no folder: that one file only.
relink_take :: proc(a: ^App, id: core.Id, from: string) {
	if strings.has_prefix(from, "content://") {
		replace_take(a, id, from)
		return
	}
	dir := filepath.dir(from)
	ops := make([dynamic]core.Op)
	for m in a.project.media {
		found := from
		if m.id != id {
			found, _ = filepath.join({dir, filepath.base(m.path)}, context.temp_allocator)
		}
		if m.stamp != 0 || (m.id != id && !store.file_exists(found)) {
			continue
		}
		n := m
		n.path, n.stamp = library_path_get(a, found), 0
		append(&ops, core.set_op_build(n))
	}
	edit_run(a, ops[:])
	folder_sync(a)
	project_save(a)
}

// library_path_get: relative to the project folder when inside it.
library_path_get :: proc(a: ^App, path: string) -> string {
	if rel, ok := project_rel_get(a, path); ok {
		return rel
	}
	return project_string(a, path)
}

// unused_remove: library items no cut uses leave the list; their files
// in the live folder move to .removed (else the scan adds them again).
unused_remove :: proc(a: ^App) {
	items := core.media_unused_list(&a.project, context.temp_allocator)
	folder := media_path_get(a, a.project.folder if a.project.folder != "" else ".")
	for m in items {
		full := media_path_get(a, m.path)
		if m.stamp != 0 && strings.has_prefix(full, folder) {
			store.file_set_aside(full, folder)
		}
	}
	edit_run(a, core.records_delete(items))
	ui.ui_actions_run(&a.ed.ui, `[{"t":"go","nav":{"type":"<","to":""}}]`)
}

unused_text_get :: proc(a: ^App) -> string {
	n := len(core.media_unused_list(&a.project, context.temp_allocator))
	if n == 0 {
		return "Every picture and sound is in use."
	}
	return fmt.tprintf("%d pictures and sounds are not in use. Remove moves their files to the folder .removed. Undo puts them back in the list, not the files.", n)
}
