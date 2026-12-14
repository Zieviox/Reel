package store

import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:time"
import core "../core"

// folder_scan lists the image and sound files under the live folder
// (subfolders too; names that start with "." are skipped). Paths start
// with `prefix` (the live folder as the project names it). w and h stay 0:
// the shell reads them only for new or changed images (library_stale_list).
folder_scan :: proc(dir, prefix: string, allocator := context.allocator) -> []core.Folder_File {
	out := make([dynamic]core.Folder_File, 0, 64, allocator)
	w := os.walker_create(dir)
	defer os.walker_destroy(&w)
	for info in os.walker_walk(&w) {
		if strings.has_prefix(info.name, ".") {
			if info.type == .Directory {
				os.walker_skip_dir(&w)
			}
			continue
		}
		kind := core.file_kind_get(info.name)
		if info.type != .Regular || kind == .Other {
			continue
		}
		rel := strings.trim_prefix(info.fullpath, dir)
		rel = strings.trim_left(rel, "/\\")
		path, _ := filepath.join({prefix, rel}, allocator)
		stamp := time.to_unix_nanoseconds(info.modification_time)
		append(&out, core.Folder_File{path = path, kind = kind, stamp = stamp})
	}
	return out[:]
}

// file_stat checks one library file: stamp 0 when it is not there.
file_stat :: proc(full, path: string) -> core.Folder_File {
	f := core.Folder_File{path = path, kind = core.file_kind_get(path)}
	info, err := os.stat(full, context.temp_allocator)
	if err == nil && info.type == .Regular {
		f.stamp = time.to_unix_nanoseconds(info.modification_time)
	}
	return f
}
