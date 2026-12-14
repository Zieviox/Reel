package store

import "core:math"
import "core:reflect"
import "core:strconv"
import "core:strings"
import core "../core"

// Warning is a line Reel kept without understanding it.
Warning :: struct {
	line: int,
	text: string,
}

// Reader reads the text file in two passes: pass 1 the header, subtitles,
// media and layers; pass 2 music and cuts, which name media and layers.
Reader :: struct {
	p:        core.Project,
	warnings: [dynamic]Warning,
	code:     Error_Code,
	header:   bool,
	group:    core.Group,
	cut:      core.Id,
	line:     int,
	pass:     int,
	media:    map[string]core.Id,
	layers:   map[string]core.Id,
}

// text_parse reads Reel text (design/4-text-format.md). Every string and
// table uses `allocator`. A line it does not understand is kept and listed.
text_parse :: proc(data: string, allocator := context.allocator) -> (core.Project, []Warning, Error_Code) {
	context.allocator = allocator
	r := Reader{p = core.project_create(24, 1920, 1080)}
	r.media = make(map[string]core.Id, 64, context.temp_allocator)
	r.layers = make(map[string]core.Id, 64, context.temp_allocator)
	for pass in 1 ..= 2 {
		r.pass, r.group, r.cut, r.line = pass, .Top, 0, 0
		it := data
		for line in strings.split_lines_iterator(&it) {
			r.line += 1
			line_read(&r, strings.trim_space(line))
		}
		if !r.header && r.code == .None {
			r.code = .Bad_File
		}
		if r.code != .None {
			return {}, nil, r.code
		}
	}
	return r.p, r.warnings[:], .None
}

line_read :: proc(r: ^Reader, line: string) {
	switch {
	case line == "":
	case strings.has_prefix(line, "##"):
		if line_mine(r) {
			child_read(r, strings.trim_space(line[2:]), line)
		}
	case strings.has_prefix(line, "#"):
		group_read(r, strings.trim_space(line[1:]), line)
	case !line_mine(r):
	case strings.has_prefix(line, "//"):
		kept_add(r, line)
	case:
		item_read(r, line)
	}
}

// line_mine: music and cut lines belong to pass 2, the rest to pass 1.
line_mine :: proc(r: ^Reader) -> bool {
	late := r.group == .Cut || r.group == .Music
	return late == (r.pass == 2)
}

kept_add :: proc(r: ^Reader, line: string, why := "") {
	append(&r.p.kept, core.Kept_Line{r.group, r.cut, strings.clone(line)})
	if why != "" {
		append(&r.warnings, Warning{r.line, why})
	}
}

// mods_split splits "head -- mods" (a keyboard's — or – counts as --).
mods_split :: proc(line: string) -> (head: string, mods: []string) {
	for sep in ([]string{" -- ", " — ", " – "}) {
		if i := strings.index(line, sep); i >= 0 {
			return strings.trim_space(line[:i]), strings.fields(line[i + len(sep):], context.temp_allocator)
		}
	}
	for sep in ([]string{" --", " —", " –"}) {
		if strings.has_suffix(line, sep) {
			return strings.trim_space(line[:len(line) - len(sep)]), nil
		}
	}
	return line, nil
}

group_read :: proc(r: ^Reader, title, line: string) {
	head, mods := mods_split(title)
	words := strings.fields(head, context.temp_allocator)
	r.cut = 0
	switch {
	case head == "Subtitles":
		r.group = .Subtitles
		if r.pass == 1 {
			style_read(r, mods)
		}
	case head == "Media":
		r.group = .Media
	case head == "Layers":
		r.group = .Layers
	case head == "Music":
		r.group = .Music
	case len(words) > 0 && time_is(words[len(words) - 1]):
		r.group = .Cut
		if r.pass == 2 {
			cut_read(r, words, mods)
		}
	case:
		r.group = .Other
		if r.pass == 1 {
			kept_add(r, line, "Reel does not know this group.")
		}
	}
}

item_read :: proc(r: ^Reader, line: string) {
	switch r.group {
	case .Top:
		if strings.has_prefix(line, "Reel ") && !r.header {
			header_read(r, line)
		} else {
			kept_add(r, line, "Reel does not know this line.")
		}
	case .Media:
		media_read(r, line)
	case .Layers:
		layer_read(r, line)
	case .Music:
		sound_read(r, line, "")
	case .Subtitles, .Cut, .Other:
		kept_add(r, line, "Reel does not know this line.")
	}
}

// header_read: "Reel 1 -- 1280x720 24fps folder @pictures".
header_read :: proc(r: ^Reader, line: string) {
	r.header = true
	head, mods := mods_split(line)
	format, _ := strconv.parse_int(strings.trim_space(head[len("Reel"):]))
	if format > core.FORMAT {
		r.code = .Too_New
	}
	for m in mods {
		if w, sep, h := strings.partition(m, "x"); sep != "" {
			r.p.width, _ = strconv.parse_int(w)
			r.p.height, _ = strconv.parse_int(h)
		} else if strings.has_suffix(m, "fps") {
			r.p.fps, _ = strconv.parse_int(m[:len(m) - 3])
		}
	}
	if i := strings.index(line, " folder @"); i >= 0 {
		r.p.folder = strings.clone(strings.trim_space(line[i + len(" folder @"):]))
	}
	r.p.fps = max(r.p.fps, 1)
}

// style_read: "box", "movie" or "bar", then field and value pairs.
style_read :: proc(r: ^Reader, mods: []string) {
	if len(mods) == 0 {
		return
	}
	look, ok := enum_parse(core.Subtitle_Look, mods[0])
	if !ok {
		append(&r.warnings, Warning{r.line, "Subtitle look is box, movie or bar."})
		return
	}
	r.p.subtitle_style = core.SUBTITLE_STYLES[look]
	if !fields_read(&r.p.subtitle_style, mods[1:]) {
		append(&r.warnings, Warning{r.line, "A subtitle value is not right; Reel skipped it."})
	}
}

media_read :: proc(r: ^Reader, line: string) {
	name, sep, path := strings.partition(line, "@")
	name, path = strings.trim_space(name), strings.trim_space(path)
	if sep == "" || name == "" || path == "" || name in r.media {
		kept_add(r, line, "A media line is: name @path. Each name once.")
		return
	}
	m := core.Media{id = core.id_create(&r.p.next_id), kind = core.file_kind_get(path)}
	m.name, m.path = strings.clone(name), strings.clone(path)
	append(&r.p.media, m)
	r.media[m.name] = m.id
}

layer_read :: proc(r: ^Reader, line: string) {
	head, mods := mods_split(line)
	if head == "" || head in r.layers {
		kept_add(r, line, "Each layer name once.")
		return
	}
	l := core.layer_create(core.id_create(&r.p.next_id), 0, 0)
	l.name = strings.clone(head)
	if !fields_read(&l, mods) {
		append(&r.warnings, Warning{r.line, "A layer value is not right; Reel skipped it."})
	}
	append(&r.p.layers, l)
	r.layers[l.name] = l.id
}

cut_read :: proc(r: ^Reader, words, mods: []string) {
	c := core.Cut{id = core.id_create(&r.p.next_id)}
	c.length, _ = time_parse(words[len(words) - 1], r.p.fps)
	c.name = strings.clone(strings.join(words[:len(words) - 1], " ", context.temp_allocator))
	for m in mods {
		c.wait = c.wait || m == "wait"
	}
	append(&r.p.cuts, c)
	r.cut = c.id
}

// time_parse reads "1.5s" or "36f" as frames.
time_parse :: proc(s: string, fps: int) -> (int, bool) {
	if strings.has_suffix(s, "f") {
		return strconv.parse_int(s[:len(s) - 1])
	}
	if strings.has_suffix(s, "s") {
		sec, ok := strconv.parse_f64(s[:len(s) - 1])
		return int(math.round(sec * f64(fps))), ok
	}
	return 0, false
}

time_is :: proc(s: string) -> bool {
	_, ok := time_parse(s, 1)
	return ok
}

// enum_parse reads "ease-in-out" as Ease_In_Out (any case).
enum_parse :: proc($T: typeid, s: string) -> (T, bool) {
	words := strings.split(s, "-", context.temp_allocator)
	for &w in words {
		w = strings.to_pascal_case(w, context.temp_allocator)
	}
	return reflect.enum_from_name(T, strings.join(words, "_", context.temp_allocator))
}
