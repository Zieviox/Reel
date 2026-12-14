package tests

import "core:mem/virtual"
import "core:os"
import "core:path/filepath"
import "core:slice"
import "core:testing"
import core "../core"
import store "../store"

temp_dir_make :: proc(t: ^testing.T) -> string {
	dir, err := os.make_directory_temp("", "reel-test-*", context.temp_allocator)
	testing.expect(t, err == nil, "temp dir")
	return dir
}

file_write :: proc(dir, rel: string) {
	path, _ := filepath.join({dir, rel}, context.temp_allocator)
	parent, _ := filepath.split(path)
	_ = os.make_directory_all(parent)
	_ = os.write_entire_file(path, "x")
}

@(test)
save_load_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	p := split_project_build()
	defer core.project_delete(&p)
	testing.expect_value(t, store.project_save(&p, dir).code, store.Error_Code.None)
	arena: virtual.Arena
	defer virtual.arena_destroy(&arena)
	q, err := store.project_load(dir, virtual.arena_allocator(&arena))
	testing.expect_value(t, err.code, store.Error_Code.None)
	testing.expect(t, slice.equal(q.keys[:], p.keys[:]), "keys")
	testing.expect(t, slice.equal(q.cuts[:], p.cuts[:]), "cuts")
	testing.expect(t, slice.equal(q.subtitles[:], p.subtitles[:]), "subtitles")
	testing.expect(t, slice.equal(q.images[:], p.images[:]), "images")
	testing.expect_value(t, q.next_id, p.next_id)
}

@(test)
load_errors_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	_, err := store.project_load(dir)
	testing.expect_value(t, err.code, store.Error_Code.Not_Found)
	p := core.project_create(24, 10, 10)
	p.format = core.FORMAT + 1
	_ = store.project_save(&p, dir)
	_, err = store.project_load(dir, context.temp_allocator)
	testing.expect_value(t, err.code, store.Error_Code.Too_New)
	testing.expect(t, err.fix != "", "an error says what to do")
}

@(test)
live_folder_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	for f in ([]string{"a.png", "faces/b.JPG", ".hidden/c.png", "notes.txt", "voice/v.wav"}) {
		file_write(dir, f)
	}
	files := store.folder_scan(dir, context.temp_allocator)
	testing.expect_value(t, len(files), 3)
	p := core.project_create(24, 10, 10)
	defer core.project_delete(&p)
	testing.expect_value(t, len(core.library_stale_list(&p, files, context.temp_allocator)), 2)
	core.ops_apply(&p, core.library_sync_build(&p, files, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.images), 2)
	testing.expect_value(t, len(core.library_stale_list(&p, files, context.temp_allocator)), 0)
	for &f in files {
		if f.kind == .Image {
			f.stamp += 1
			break
		}
	}
	testing.expect_value(t, len(core.library_sync_build(&p, files, context.temp_allocator)), 1)
}

// A file from before subtitle themes loads with the Box theme.
@(test)
old_file_style_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	path, _ := filepath.join({dir, store.PROJECT_FILE}, context.temp_allocator)
	_ = os.write_entire_file(path, `{"format": 1, "fps": 24, "width": 10, "height": 10}`)
	p, err := store.project_load(dir, context.temp_allocator)
	testing.expect_value(t, err.code, store.Error_Code.None)
	testing.expect_value(t, p.subtitle_style, core.SUBTITLE_STYLES[.Box])
}
