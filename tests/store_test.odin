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
	q, err, warnings := store.project_load(dir, virtual.arena_allocator(&arena))
	testing.expect_value(t, err.code, store.Error_Code.None)
	testing.expect_value(t, len(warnings), 0)
	testing.expect_value(t, store.text_build(&q), store.text_build(&p))
	testing.expect_value(t, len(q.sounds), len(p.sounds))
	for at in 0 ..< 30 {
		a, b := look_get(&p, f64(at)), look_get(&q, f64(at))
		same := near(a.cam_x, b.cam_x) && a.text == b.text && media_path_get(&p, a.image) == media_path_get(&q, b.image)
		testing.expectf(t, same, "frame %d looks the same after a load", at)
	}
}

media_path_get :: proc(p: ^core.Project, id: core.Id) -> string {
	i := core.media_index_find(p, id)
	return i < 0 ? "" : p.media[i].path
}

@(test)
load_errors_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	_, err, _ := store.project_load(dir)
	testing.expect_value(t, err.code, store.Error_Code.Not_Found)
	path, _ := filepath.join({dir, store.PROJECT_FILE}, context.temp_allocator)
	_ = os.write_entire_file(path, "Reel 99 -- 10x10 24fps\n")
	_, err, _ = store.project_load(dir, context.temp_allocator)
	testing.expect_value(t, err.code, store.Error_Code.Too_New)
	testing.expect(t, err.fix != "", "an error says what to do")
	_ = os.write_entire_file(path, "Hello\n")
	_, err, _ = store.project_load(dir, context.temp_allocator)
	testing.expect_value(t, err.code, store.Error_Code.Bad_File)
}

@(test)
live_folder_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	for f in ([]string{"a.png", "faces/a.JPG", ".hidden/c.png", "notes.txt", "voice/v.wav"}) {
		file_write(dir, f)
	}
	files := store.folder_scan(dir, ".", context.temp_allocator)
	testing.expect_value(t, len(files), 3)
	p := core.project_create(24, 10, 10)
	defer core.project_delete(&p)
	testing.expect_value(t, len(core.library_stale_list(&p, files, context.temp_allocator)), 2)
	core.ops_apply(&p, core.library_sync_build(&p, files, context.temp_allocator, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.media), 3)
	names: [3]string
	for m, i in p.media {
		names[i] = m.name
	}
	slice.sort(names[:])
	testing.expect_value(t, names, [3]string{"a", "a 2", "v"})
	testing.expect_value(t, len(core.library_stale_list(&p, files, context.temp_allocator)), 0)
	files[0].stamp += 1
	testing.expect_value(t, len(core.library_sync_build(&p, files, context.temp_allocator, context.temp_allocator)), 1)
}

// A library file that goes away is kept and listed as missing.
@(test)
missing_media_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	file_write(dir, "a.png")
	p := core.project_create(24, 10, 10)
	defer core.project_delete(&p)
	full, _ := filepath.join({dir, "a.png"}, context.temp_allocator)
	files := []core.Folder_File{store.file_stat(full, "a.png")}
	core.ops_apply(&p, core.library_sync_build(&p, files, context.temp_allocator, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(core.media_missing_list(&p, context.temp_allocator)), 0)
	_ = os.remove(full)
	files[0] = store.file_stat(full, "a.png")
	core.ops_apply(&p, core.library_sync_build(&p, files, context.temp_allocator, context.temp_allocator), context.temp_allocator)
	testing.expect_value(t, len(p.media), 1)
	testing.expect_value(t, len(core.media_missing_list(&p, context.temp_allocator)), 1)
}

// A file from before subtitle themes loads with the Box theme.
@(test)
old_file_style_test :: proc(t: ^testing.T) {
	dir := temp_dir_make(t)
	defer os.remove_all(dir)
	path, _ := filepath.join({dir, store.PROJECT_FILE}, context.temp_allocator)
	_ = os.write_entire_file(path, `{"format": 1, "fps": 24, "width": 10, "height": 10}`)
	p, err, _ := store.project_load(dir, context.temp_allocator)
	testing.expect_value(t, err.code, store.Error_Code.None)
	testing.expect_value(t, p.subtitle_style, core.SUBTITLE_STYLES[.Box])
}
