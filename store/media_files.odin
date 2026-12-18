package store

import "core:bytes"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

// Library files: picked files land in the live folder; removed ones are
// set aside in .removed (the scan skips dot folders), never deleted.

// media_file_write writes a picked file into dir as name, or name-2,
// name-3 ... when a different file has that name (the same file: its
// name). Gives the name used.
media_file_write :: proc(dir, name: string, data: []u8, allocator := context.allocator) -> (string, Error) {
	ext := filepath.ext(name)
	stem := name[:len(name) - len(ext)]
	for n in 1 ..< 1000 {
		try := name if n == 1 else fmt.tprintf("%s-%d%s", stem, n, ext)
		full, _ := filepath.join({dir, try}, context.temp_allocator)
		if os.exists(full) {
			if file_same(full, data) {
				return strings.clone(try, allocator), {}
			}
			continue
		}
		if os.write_entire_file(full, data) != nil {
			return "", error_build(.Write_Failed)
		}
		return strings.clone(try, allocator), {}
	}
	return "", error_build(.Write_Failed)
}

file_same :: proc(full: string, data: []u8) -> bool {
	info, err := os.stat(full, context.temp_allocator)
	if err != nil || info.size != i64(len(data)) {
		return false
	}
	old, rerr := os.read_entire_file(full, context.temp_allocator)
	return rerr == nil && bytes.equal(old, data)
}

file_exists :: proc(full: string) -> bool {
	return os.exists(full)
}

// file_set_aside moves a file into the .removed folder of dir.
file_set_aside :: proc(full, dir: string) -> bool {
	aside, _ := filepath.join({dir, ".removed"}, context.temp_allocator)
	_ = os.make_directory_all(aside)
	to, _ := filepath.join({aside, filepath.base(full)}, context.temp_allocator)
	return os.rename(full, to) == nil
}
