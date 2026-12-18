package store

import "core:encoding/endian"
import "core:fmt"
import "core:hash"
import "core:os"
import "core:path/filepath"
import "core:strings"
import core "../core"

// The playable pack (.reelpack): a zip of the text file and the media
// files (under media/). Entries are stored, not compressed: pictures and
// sounds are compressed already. Any zip tool opens it.

PACK_EXT :: ".reelpack"

Pack_File :: struct {
	name: string,
	data: []u8,
}

// pack_save writes the project and its media files (those on disk) as
// one pack; the pack's text file names the files under media/.
pack_save :: proc(p: ^core.Project, dir, path: string) -> Error {
	files := make([dynamic]Pack_File, 1, len(p.media) + 1, context.temp_allocator)
	copy := p^
	copy.media = make([dynamic]core.Media, len(p.media), context.temp_allocator)
	for m, i in p.media {
		copy.media[i] = m
		full := pack_path_get(dir, m.path)
		data, err := os.read_entire_file(full, context.temp_allocator)
		if m.stamp == 0 || err != nil {
			continue
		}
		copy.media[i].path = fmt.tprintf("media/%d-%s", i + 1, filepath.base(m.path))
		append(&files, Pack_File{copy.media[i].path, data})
	}
	files[0] = {PROJECT_FILE, transmute([]u8)text_build(&copy)}
	if os.write_entire_file(path, zip_build(files[:])) != nil {
		return error_build(.Write_Failed)
	}
	return {}
}

pack_path_get :: proc(dir, path: string) -> string {
	if filepath.is_abs(path) {
		return path
	}
	full, _ := filepath.join({dir, path}, context.temp_allocator)
	return full
}

// pack_open unpacks a pack into dir (then open dir as a project).
pack_open :: proc(path, dir: string) -> Error {
	data, err := os.read_entire_file(path, context.temp_allocator)
	if err != nil {
		return error_build(.Read_Failed)
	}
	files, ok := zip_parse(data)
	if !ok {
		return error_build(.Bad_File)
	}
	for f in files {
		full, _ := filepath.join({dir, f.name}, context.temp_allocator)
		_ = os.make_directory_all(filepath.dir(full))
		if os.write_entire_file(full, f.data) != nil {
			return error_build(.Write_Failed)
		}
	}
	return {}
}

// zip_build: a zip of stored entries with UTF-8 names (APPNOTE 6.3.x:
// local headers, central directory, end record; no zip64).
zip_build :: proc(files: []Pack_File) -> []u8 {
	out := make([dynamic]u8, context.temp_allocator)
	central := make([dynamic]u8, context.temp_allocator)
	for f in files {
		offset := len(out)
		crc := hash.crc32(f.data)
		le_add(&out, 0x04034b50, 4)
		entry_head_add(&out, f, crc)
		append(&out, f.name)
		append(&out, ..f.data)
		le_add(&central, 0x02014b50, 4)
		le_add(&central, 20, 2) // made by
		entry_head_add(&central, f, crc)
		le_add(&central, 0, 8) // comment, disk, internal, external (part)
		le_add(&central, 0, 2) // external attributes (rest)
		le_add(&central, u64(offset), 4)
		append(&central, f.name)
	}
	start := len(out)
	append(&out, ..central[:])
	le_add(&out, 0x06054b50, 4)
	le_add(&out, 0, 4) // disk numbers
	le_add(&out, u64(len(files)), 2)
	le_add(&out, u64(len(files)), 2)
	le_add(&out, u64(len(central)), 4)
	le_add(&out, u64(start), 4)
	le_add(&out, 0, 2) // comment
	return out[:]
}

// entry_head_add: the fields local and central headers share.
entry_head_add :: proc(out: ^[dynamic]u8, f: Pack_File, crc: u32) {
	le_add(out, 20, 2) // version needed
	le_add(out, 0x0800, 2) // flags: UTF-8 name
	le_add(out, 0, 2) // method: stored
	le_add(out, 0, 2) // time
	le_add(out, 0x21, 2) // date: 1980-01-01
	le_add(out, u64(crc), 4)
	le_add(out, u64(len(f.data)), 4)
	le_add(out, u64(len(f.data)), 4)
	le_add(out, u64(len(f.name)), 2)
	le_add(out, 0, 2) // extra
}

le_add :: proc(out: ^[dynamic]u8, v: u64, n: int) {
	for i in 0 ..< n {
		append(out, u8(v >> uint(8 * i)))
	}
}

// zip_parse reads the stored entries of a zip. Names that leave the
// folder (absolute, or with ..) make the whole file bad.
zip_parse :: proc(data: []u8) -> ([]Pack_File, bool) {
	end := -1
	for i := len(data) - 22; i >= 0 && end < 0; i -= 1 {
		if u32le(data, i) == 0x06054b50 {
			end = i
		}
	}
	if end < 0 {
		return nil, false
	}
	n, at := int(u16le(data, end + 10)), int(u32le(data, end + 16))
	files := make([]Pack_File, n, context.temp_allocator)
	for i in 0 ..< n {
		f, next, ok := zip_entry_read(data, at)
		if !ok {
			return nil, false
		}
		files[i], at = f, next
	}
	return files, true
}

// zip_entry_read: one central directory entry at `at` and its data.
zip_entry_read :: proc(data: []u8, at: int) -> (f: Pack_File, next: int, ok: bool) {
	if at + 46 > len(data) || u32le(data, at) != 0x02014b50 || u16le(data, at + 10) != 0 {
		return
	}
	size := int(u32le(data, at + 20))
	name_n, extra_n, note_n := int(u16le(data, at + 28)), int(u16le(data, at + 30)), int(u16le(data, at + 32))
	local := int(u32le(data, at + 42))
	if at + 46 + name_n > len(data) || local + 30 > len(data) {
		return
	}
	f.name = string(data[at + 46:at + 46 + name_n])
	from := local + 30 + int(u16le(data, local + 26)) + int(u16le(data, local + 28))
	bad := filepath.is_abs(f.name) || strings.contains(f.name, "..") || strings.contains(f.name, "\\")
	if bad || from + size > len(data) {
		return
	}
	f.data = data[from:from + size]
	return f, at + 46 + name_n + extra_n + note_n, true
}

u16le :: proc(b: []u8, at: int) -> u16 {
	v, _ := endian.get_u16(b[at:], .Little)
	return v
}

u32le :: proc(b: []u8, at: int) -> u32 {
	v, _ := endian.get_u32(b[at:], .Little)
	return v
}
