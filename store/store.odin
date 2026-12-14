// Package store is the file edge: project save and load, live folder scan.
// It is the only package that touches files and JSON.
package store

import "core:encoding/json"
import "core:os"
import "core:path/filepath"
import "core:strings"
import core "../core"

PROJECT_FILE :: "project.reel"

Error_Code :: enum u8 {
	None,
	Not_Found,
	Read_Failed,
	Write_Failed,
	Bad_File,
	Too_New,
}

// Error is data: what happened and what the user can do.
Error :: struct {
	code:    Error_Code,
	message: string,
	fix:     string,
}

error_build :: proc(code: Error_Code) -> Error {
	switch code {
	case .None:
		return {}
	case .Not_Found:
		return {code, "The project file is not there.", "Open another project."}
	case .Read_Failed:
		return {code, "Reel cannot read the project file.", "Check the storage permission."}
	case .Write_Failed:
		return {code, "Reel cannot save the project.", "Check free space and the storage permission."}
	case .Bad_File:
		return {code, "The project file is damaged.", "Open the last copy of the project."}
	case .Too_New:
		return {code, "A newer Reel made this project.", "Update Reel."}
	}
	return {}
}

// project_save writes the text file (design/4-text-format.md) to a
// temporary file, then renames it, so a crash during the save never
// leaves a half-written project.
project_save :: proc(p: ^core.Project, dir: string) -> Error {
	path, _ := filepath.join({dir, PROJECT_FILE}, context.temp_allocator)
	return file_replace(path, text_build(p))
}

// project_export_json writes the project as JSON (for other tools).
project_export_json :: proc(p: ^core.Project, path: string) -> Error {
	data, err := json.marshal(p^, {pretty = true, use_enum_names = true}, context.temp_allocator)
	if err != nil {
		return error_build(.Write_Failed)
	}
	return file_replace(path, string(data))
}

file_replace :: proc(path, data: string) -> Error {
	tmp := strings.concatenate({path, ".tmp"}, context.temp_allocator)
	if os.write_entire_file(tmp, data) != nil || os.rename(tmp, path) != nil {
		return error_build(.Write_Failed)
	}
	return {}
}

// project_load reads a project. Every string and table uses `allocator`
// (give it a project arena: free the arena when the project closes).
// A file from before the text format (JSON, starts with "{") still opens.
project_load :: proc(dir: string, allocator := context.allocator) -> (core.Project, Error, []Warning) {
	path, _ := filepath.join({dir, PROJECT_FILE}, context.temp_allocator)
	if !os.exists(path) {
		return {}, error_build(.Not_Found), nil
	}
	data, rerr := os.read_entire_file(path, context.temp_allocator)
	if rerr != nil {
		return {}, error_build(.Read_Failed), nil
	}
	text := strings.trim_left_space(string(data))
	if !strings.has_prefix(text, "{") {
		p, warnings, code := text_parse(text, allocator)
		return p, error_build(code), warnings
	}
	p, err := json_load(data, allocator)
	return p, err, nil
}

json_load :: proc(data: []byte, allocator := context.allocator) -> (core.Project, Error) {
	// A field the file does not have keeps its start value.
	p := core.Project{subtitle_style = core.SUBTITLE_STYLES[.Box]}
	if json.unmarshal(data, &p, allocator = allocator) != nil {
		return {}, error_build(.Bad_File)
	}
	if p.format > core.FORMAT {
		return {}, error_build(.Too_New)
	}
	return p, {}
}
