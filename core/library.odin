package core

import "core:fmt"
import "core:path/filepath"
import "core:strings"

File_Kind :: enum u8 {
	Other,
	Image,
	Sound,
}

// Folder_File is one file as the shell found it: in the live folder, or a
// library file elsewhere (stamp 0: it is not there).
Folder_File :: struct {
	path:  string, // relative to the project folder, or absolute
	kind:  File_Kind,
	stamp: i64, // modification time, nanoseconds
	w:     int, // images only
	h:     int,
}

// file_kind_get sorts a file by its extension (image and sound decoders).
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

// library_sync_build adds new files and updates changed ones. A file that
// went away keeps its record with stamp 0: the UI lists it as missing
// (pick the file, Replace, Remove). Nothing is deleted without the user.
// New strings are copied with `strings_allocator` (the project's arena).
library_sync_build :: proc(p: ^Project, files: []Folder_File, allocator := context.allocator, strings_allocator := context.allocator) -> []Op {
	ops := make([dynamic]Op, 0, 8, allocator)
	ids := p.next_id
	known := media_paths_build(p, context.temp_allocator)
	names := media_names_build(p, context.temp_allocator)
	for f in files {
		i, found := known[f.path]
		if !found && f.kind != .Other && f.stamp != 0 {
			name := media_name_build(&names, f.path, strings_allocator)
			path := strings.clone(f.path, strings_allocator)
			m := Media{id_create(&ids), f.kind, name, path, f.w, f.h, f.stamp}
			append(&ops, set_op_build(m))
		} else if found && p.media[i].stamp != f.stamp {
			append(&ops, set_op_build(media_stamp_set(p.media[i], f)))
		}
	}
	return ops[:]
}

// media_stamp_set: a missing file keeps its last known size.
media_stamp_set :: proc(m: Media, f: Folder_File) -> Media {
	out := m
	out.stamp = f.stamp
	if f.stamp != 0 {
		out.w, out.h = f.w, f.h
	}
	return out
}

media_paths_build :: proc(p: ^Project, allocator := context.allocator) -> map[string]int {
	m := make(map[string]int, len(p.media), allocator)
	for md, i in p.media {
		m[md.path] = i
	}
	return m
}

media_names_build :: proc(p: ^Project, allocator := context.allocator) -> map[string]bool {
	m := make(map[string]bool, len(p.media), allocator)
	for md in p.media {
		m[md.name] = true
	}
	return m
}

// media_name_build names a new file by its stem ("sky" for sky.png),
// adding " 2", " 3" ... when the name is taken.
media_name_build :: proc(names: ^map[string]bool, path: string, allocator := context.allocator) -> string {
	stem := filepath.stem(path)
	name := stem
	for n := 2; (name in names); n += 1 {
		name = fmt.tprintf("%s %d", stem, n)
	}
	out := strings.clone(name, allocator)
	names[out] = true
	return out
}

// library_stale_list gives the indices of image files that are new or
// changed, so the shell reads their size and nothing else.
library_stale_list :: proc(p: ^Project, files: []Folder_File, allocator := context.allocator) -> []int {
	known := media_paths_build(p, context.temp_allocator)
	out := make([dynamic]int, 0, 8, allocator)
	for f, i in files {
		j, found := known[f.path]
		if f.kind == .Image && f.stamp != 0 && (!found || p.media[j].stamp != f.stamp) {
			append(&out, i)
		}
	}
	return out[:]
}

// library_unseen_list gives the library paths that a folder scan did not
// see (outside the live folder, or gone): the shell checks them one by one.
library_unseen_list :: proc(p: ^Project, files: []Folder_File, allocator := context.allocator) -> []string {
	seen := make(map[string]bool, len(files), context.temp_allocator)
	for f in files {
		seen[f.path] = true
	}
	out := make([dynamic]string, 0, 8, allocator)
	for m in p.media {
		if !seen[m.path] {
			append(&out, m.path)
		}
	}
	return out[:]
}

// media_missing_list gives the library items whose file is not there.
media_missing_list :: proc(p: ^Project, allocator := context.allocator) -> []Id {
	out := make([dynamic]Id, 0, 8, allocator)
	for m in p.media {
		if m.stamp == 0 {
			append(&out, m.id)
		}
	}
	return out[:]
}
