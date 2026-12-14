package iske

import "core:strconv"
import "core:strings"

// JSON text to a Value and back, keeping object key order (as JavaScript).

Json_Reader :: struct {
	s: string,
	i: int,
}

json_parse :: proc(s: string) -> (Value, bool) {
	r := Json_Reader{s, 0}
	v, ok := json_value_read(&r)
	json_space_skip(&r)
	return v, ok && r.i == len(s)
}

json_space_skip :: proc(r: ^Json_Reader) {
	for r.i < len(r.s) && strings.index_byte(" \t\r\n", r.s[r.i]) >= 0 {
		r.i += 1
	}
}

json_value_read :: proc(r: ^Json_Reader) -> (Value, bool) {
	json_space_skip(r)
	if r.i >= len(r.s) {
		return nil, false
	}
	switch c := r.s[r.i]; {
	case c == '{':
		return json_obj_read(r)
	case c == '[':
		return json_list_read(r)
	case c == '"':
		return json_string_read(r)
	case strings.has_prefix(r.s[r.i:], "true"):
		r.i += 4
		return true, true
	case strings.has_prefix(r.s[r.i:], "false"):
		r.i += 5
		return false, true
	case strings.has_prefix(r.s[r.i:], "null"):
		r.i += 4
		return nil, true
	}
	return json_number_read(r)
}

json_number_read :: proc(r: ^Json_Reader) -> (Value, bool) {
	start := r.i
	for r.i < len(r.s) && strings.index_byte("+-0123456789.eE", r.s[r.i]) >= 0 {
		r.i += 1
	}
	n, ok := strconv.parse_f64(r.s[start:r.i])
	return n, ok && r.i > start
}

json_string_read :: proc(r: ^Json_Reader) -> (Value, bool) {
	start := r.i
	r.i += 1
	for r.i < len(r.s) && r.s[r.i] != '"' {
		r.i += 2 if r.s[r.i] == '\\' else 1
	}
	if r.i >= len(r.s) {
		return nil, false
	}
	r.i += 1
	s, alloc, ok := strconv.unquote_string(r.s[start:r.i])
	return alloc ? s : strings.clone(s), ok
}

json_list_read :: proc(r: ^Json_Reader) -> (Value, bool) {
	out := make(List)
	r.i += 1
	for {
		json_space_skip(r)
		if r.i < len(r.s) && r.s[r.i] == ']' {
			r.i += 1
			return out, true
		}
		v, ok := json_value_read(r)
		if !ok {
			return nil, false
		}
		append(&out, v)
		json_space_skip(r)
		if r.i < len(r.s) && r.s[r.i] == ',' {
			r.i += 1
		}
	}
}

json_obj_read :: proc(r: ^Json_Reader) -> (Value, bool) {
	out := obj_make()
	r.i += 1
	for {
		json_space_skip(r)
		if r.i < len(r.s) && r.s[r.i] == '}' {
			r.i += 1
			return out, true
		}
		key, kok := json_string_read(r)
		json_space_skip(r)
		if !kok || r.i >= len(r.s) || r.s[r.i] != ':' {
			return nil, false
		}
		r.i += 1
		v, ok := json_value_read(r)
		if !ok {
			return nil, false
		}
		obj_set(&out, key.(string), v)
		json_space_skip(r)
		if r.i < len(r.s) && r.s[r.i] == ',' {
			r.i += 1
		}
	}
}

// json_format writes a value as JSON.stringify does (indent 0: one line).
json_format :: proc(v: Value, indent := 0) -> string {
	b := strings.builder_make(context.temp_allocator)
	json_write(&b, v, indent, 0)
	return strings.to_string(b)
}

json_write :: proc(b: ^strings.Builder, v: Value, indent, depth: int) {
	switch x in v {
	case nil:
		strings.write_string(b, "null")
	case bool, f64:
		strings.write_string(b, value_string(x))
	case string:
		json_string_write(b, x)
	case List:
		strings.write_byte(b, '[')
		for e, i in x {
			json_gap_write(b, i > 0, indent, depth + 1)
			json_write(b, e, indent, depth + 1)
		}
		json_gap_write(b, false, indent, depth if len(x) > 0 else -1)
		strings.write_byte(b, ']')
	case Obj:
		json_obj_write(b, x, indent, depth)
	}
}

json_obj_write :: proc(b: ^strings.Builder, x: Obj, indent, depth: int) {
	strings.write_byte(b, '{')
	for k, i in x.keys {
		json_gap_write(b, i > 0, indent, depth + 1)
		json_string_write(b, k)
		strings.write_string(b, ": " if indent > 0 else ":")
		json_write(b, x.vals[i], indent, depth + 1)
	}
	json_gap_write(b, false, indent, depth if len(x.keys) > 0 else -1)
	strings.write_byte(b, '}')
}

json_gap_write :: proc(b: ^strings.Builder, comma: bool, indent, depth: int) {
	if comma {
		strings.write_byte(b, ',')
	}
	if indent > 0 && depth >= 0 {
		strings.write_byte(b, '\n')
		for _ in 0 ..< indent * depth {
			strings.write_byte(b, ' ')
		}
	}
}

json_string_write :: proc(b: ^strings.Builder, s: string) {
	strings.write_byte(b, '"')
	for c in s {
		switch c {
		case '"':
			strings.write_string(b, `\"`)
		case '\\':
			strings.write_string(b, `\\`)
		case '\n':
			strings.write_string(b, `\n`)
		case '\r':
			strings.write_string(b, `\r`)
		case '\t':
			strings.write_string(b, `\t`)
		case 0 ..< 0x20:
			hex := "0123456789abcdef"
			strings.write_string(b, `\u00`)
			strings.write_byte(b, hex[c >> 4])
			strings.write_byte(b, hex[c & 15])
		case:
			strings.write_rune(b, c)
		}
	}
	strings.write_byte(b, '"')
}
