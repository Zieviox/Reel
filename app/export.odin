package app

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "../core"
import pf "../platform"
import "../store"

// Export (UX plan section 12): the playable pack now; video waits for
// the encoder choice (T8 in design/HANDOVER.md). Files go to the
// project's export folder.

export_dir_get :: proc(a: ^App) -> string {
	dir, _ := filepath.join({a.dir, "export"}, context.temp_allocator)
	return dir
}

// export_pack_run writes <project>/export/<project name>.reelpack.
export_pack_run :: proc(a: ^App) {
	dir := export_dir_get(a)
	_ = os.make_directory_all(dir)
	name := strings.concatenate({filepath.base(a.dir), store.PACK_EXT}, context.temp_allocator)
	path, _ := filepath.join({dir, name}, context.temp_allocator)
	if err := store.pack_save(&a.project, a.dir, path); err.code != .None {
		export_note_set(a, fmt.tprintf("%s %s", err.message, err.fix))
		return
	}
	export_note_set(a, fmt.tprintf("Saved %s. Open it with Reel to play it.", name))
	a.ed.exported = true
}

export_folder_open :: proc(a: ^App) {
	dir, _ := filepath.abs(export_dir_get(a), context.temp_allocator)
	pf.url_open(strings.concatenate({"file://", dir}, context.temp_allocator))
}

export_note_set :: proc(a: ^App, note: string) {
	delete(a.ed.export_note)
	a.ed.export_note = strings.clone(note)
	a.ed.dirty = true
}

// pack_dir_get: where a pack opens (Reel's own folder, packs/<name>).
pack_dir_get :: proc(pack: string) -> string {
	base := strings.trim_suffix(core.file_name_build(pack, nil, context.temp_allocator), store.PACK_EXT)
	dir, _ := filepath.join({pf.pref_path_get(context.temp_allocator), "packs", base}, context.temp_allocator)
	return dir
}

// pack_unpack: a .reelpack (a path or a content:// address) opens as a
// project folder for the player.
pack_unpack :: proc(pack: string) -> (string, store.Error) {
	data, ok := pf.file_load(pack, context.temp_allocator)
	if !ok {
		return "", store.error_build(.Read_Failed)
	}
	dir := pack_dir_get(pack)
	_ = os.make_directory_all(dir)
	return dir, store.pack_open(data, dir)
}
