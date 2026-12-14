package core

import "core:path/filepath"
import "core:strings"

File_Kind :: enum u8 {
	Other,
	Image,
	Sound,
}

// Folder_File is one file of the live folder, as the shell read it.
Folder_File :: struct {
	path:  string, // relative to the live folder
	kind:  File_Kind,
	stamp: i64, // modification time, nanoseconds
	w:     int, // images only
	h:     int,
}

// file_kind_get sorts a file by its extension (stb_image and decoder sets).
file_kind_get :: proc(path: string) -> File_Kind {
	ext := strings.to_lower(filepath.ext(path), context.temp_allocator)
	switch ext {
	case ".png", ".jpg", ".jpeg", ".bmp", ".tga", ".gif", ".psd":
		return .Image
	case ".wav", ".ogg", ".mp3", ".flac":
		return .Sound
	}
	return .Other
}

// library_sync_build adds new images of the live folder and updates changed
// ones. A file that went away keeps its record: the UI shows it as missing
// with Find, Replace and Remove. Nothing is deleted without the user.
// New paths are copied with `strings_allocator` (the project's arena).
library_sync_build :: proc(p: ^Project, files: []Folder_File, allocator := context.allocator, strings_allocator := context.allocator) -> []Op {
	ops := make([dynamic]Op, 0, 8, allocator)
	ids := p.next_id
	known := image_paths_build(p, context.temp_allocator)
	for f in files {
		if f.kind != .Image {
			continue
		}
		i, found := known[f.path]
		if !found {
			path := strings.clone(f.path, strings_allocator)
			img := Image{id = id_create(&ids), path = path, w = f.w, h = f.h, stamp = f.stamp}
			append(&ops, set_op_build(img))
		} else if p.images[i].stamp != f.stamp {
			img := p.images[i]
			img.w, img.h, img.stamp = f.w, f.h, f.stamp
			append(&ops, set_op_build(img))
		}
	}
	return ops[:]
}

image_paths_build :: proc(p: ^Project, allocator := context.allocator) -> map[string]int {
	m := make(map[string]int, len(p.images), allocator)
	for img, i in p.images {
		m[img.path] = i
	}
	return m
}

// library_stale_list gives the indices of image files that are new or
// changed, so the shell reads their size and nothing else.
library_stale_list :: proc(p: ^Project, files: []Folder_File, allocator := context.allocator) -> []int {
	known := image_paths_build(p, context.temp_allocator)
	out := make([dynamic]int, 0, 8, allocator)
	for f, i in files {
		j, found := known[f.path]
		if f.kind == .Image && (!found || p.images[j].stamp != f.stamp) {
			append(&out, i)
		}
	}
	return out[:]
}
