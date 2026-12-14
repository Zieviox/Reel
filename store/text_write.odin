package store

import "core:fmt"
import "core:reflect"
import "core:slice"
import "core:strings"
import core "../core"

// Names gives the text name of each library item and layer.
Names :: struct {
	media:  map[core.Id]string,
	layers: map[core.Id]string,
}

// Child_Line is one `##` line of a cut, sorted by time, then by kind.
Child_Line :: struct {
	rel:  int,
	kind: int,
	text: string,
}

// text_build writes the project as Reel text (design/4-text-format.md).
// Everything it gives back uses the temp allocator.
text_build :: proc(p: ^core.Project) -> string {
	b := strings.builder_make(context.temp_allocator)
	names := names_build(p)
	fmt.sbprintf(&b, "Reel %d -- %dx%d %dfps", core.FORMAT, p.width, p.height, p.fps)
	if p.folder != "" {
		fmt.sbprintf(&b, " folder @%s", p.folder)
	}
	strings.write_string(&b, "\n")
	kept_write(&b, p, .Top, 0)
	style_write(&b, p.subtitle_style)
	kept_write(&b, p, .Subtitles, 0)
	media_write(&b, p)
	layers_write(&b, p)
	music_write(&b, p, names)
	for c in p.cuts {
		cut_write(&b, p, c, names)
	}
	kept_write(&b, p, .Other, 0)
	return strings.to_string(b)
}

names_build :: proc(p: ^core.Project) -> Names {
	n := Names {
		media  = make(map[core.Id]string, len(p.media), context.temp_allocator),
		layers = make(map[core.Id]string, len(p.layers), context.temp_allocator),
	}
	for m in p.media {
		n.media[m.id] = m.name
	}
	for l in p.layers {
		n.layers[l.id] = l.name
	}
	return n
}

kept_write :: proc(b: ^strings.Builder, p: ^core.Project, group: core.Group, cut: core.Id) {
	for k in p.kept {
		if k.group == group && k.cut == cut {
			fmt.sbprintln(b, k.text)
		}
	}
}

// style_write writes the look, then each field that differs from that
// look's start value (field names with "-" for "_").
style_write :: proc(b: ^strings.Builder, style: core.Subtitle_Style) {
	st, start := style, core.SUBTITLE_STYLES[style.look]
	fmt.sbprintf(b, "\n# Subtitles -- %s", enum_format(st.look))
	for f in reflect.struct_fields_zipped(core.Subtitle_Style) {
		if f.name == "look" {
			continue
		}
		now := any{rawptr(uintptr(&st) + f.offset), f.type.id}
		was := any{rawptr(uintptr(&start) + f.offset), f.type.id}
		if !reflect.equal(now, was) {
			name, _ := strings.replace_all(f.name, "_", "-", context.temp_allocator)
			fmt.sbprintf(b, " %s %s", name, value_format(now))
		}
	}
	strings.write_string(b, "\n")
}

// value_format writes one style or layer value as the text file spells it.
value_format :: proc(v: any) -> string {
	switch x in v {
	case core.Rgba:
		if x.a == 255 {
			return fmt.tprintf("#%02x%02x%02x", x.r, x.g, x.b)
		}
		return fmt.tprintf("#%02x%02x%02x%02x", x.r, x.g, x.b, x.a)
	case bool:
		return x ? "yes" : "no"
	case core.Edge:
			return enum_format(x)
	}
	return fmt.tprint(v)
}

media_write :: proc(b: ^strings.Builder, p: ^core.Project) {
	strings.write_string(b, "\n# Media\n")
	for m in p.media {
		fmt.sbprintfln(b, "%s @%s", m.name, m.path)
	}
	kept_write(b, p, .Media, 0)
}

layers_write :: proc(b: ^strings.Builder, p: ^core.Project) {
	strings.write_string(b, "\n# Layers\n")
	for l in p.layers {
		fmt.sbprintln(b, layer_line_build(l))
	}
	kept_write(b, p, .Layers, 0)
}

// layer_line_build: the name, then each value that differs from a new
// layer's (hidden is a flag).
layer_line_build :: proc(l: core.Layer) -> string {
	l, start := l, core.layer_create(0, 0, 0)
	b := strings.builder_make(context.temp_allocator)
	strings.write_string(&b, l.name)
	sep := " --"
	for f in reflect.struct_fields_zipped(core.Layer) {
		now := any{rawptr(uintptr(&l) + f.offset), f.type.id}
		was := any{rawptr(uintptr(&start) + f.offset), f.type.id}
		if f.name == "id" || f.name == "name" || reflect.equal(now, was) {
			continue
		}
		if f.type.id == bool {
			fmt.sbprintf(&b, "%s %s", sep, f.name)
		} else {
			fmt.sbprintf(&b, "%s %s %s", sep, f.name, value_format(now))
		}
		sep = ""
	}
	return strings.to_string(b)
}

music_write :: proc(b: ^strings.Builder, p: ^core.Project, names: Names) {
	strings.write_string(b, "\n# Music\n")
	for s in p.sounds {
		if s.cut == 0 {
			fmt.sbprintln(b, sound_line_build(p, s, names))
		}
	}
	kept_write(b, p, .Music, 0)
}

sound_line_build :: proc(p: ^core.Project, s: core.Sound, names: Names) -> string {
	line := fmt.tprintf("%s %s", names.media[s.media], time_format(s.rel, p.fps))
	if s.gain != 1 || s.length != 0 {
		line = fmt.tprintf("%s -- gain %v", line, s.gain)
	}
	if s.length != 0 {
		line = fmt.tprintf("%s length %s", line, time_format(s.length, p.fps))
	}
	return line
}

cut_write :: proc(b: ^strings.Builder, p: ^core.Project, c: core.Cut, names: Names) {
	strings.write_string(b, "\n# ")
	if c.name != "" {
		fmt.sbprintf(b, "%s ", c.name)
	}
	strings.write_string(b, time_format(c.length, p.fps))
	strings.write_string(b, c.wait ? " -- wait\n" : "\n")
	lines := make([dynamic]Child_Line, 0, 16, context.temp_allocator)
	keys_lines_add(&lines, p, c.id, names)
	swaps_lines_add(&lines, p, c.id, names)
	sounds_lines_add(&lines, p, c.id, names)
	subtitles_lines_add(&lines, p, c.id)
	slice.stable_sort_by(lines[:], proc(x, y: Child_Line) -> bool {
		return x.rel < y.rel || (x.rel == y.rel && x.kind < y.kind)
	})
	for l in lines {
		fmt.sbprintfln(b, "## %s", l.text)
	}
	kept_write(b, p, .Cut, c.id)
}

// time_format writes seconds when they are exact to the millisecond,
// frames when they are not ("1.5s", "40f" at 24 fps).
time_format :: proc(frames, fps: int) -> string {
	if (frames * 1000) % max(fps, 1) != 0 {
		return fmt.tprintf("%df", frames)
	}
	ms := frames * 1000 / max(fps, 1)
	if ms % 1000 == 0 {
		return fmt.tprintf("%ds", ms / 1000)
	}
	s := fmt.tprintf("%d.%03d", ms / 1000, abs(ms % 1000))
	return fmt.tprintf("%ss", strings.trim_right(s, "0"))
}

// PROP_NAMES: how the text file names each key property.
PROP_NAMES := [core.Prop]string {
	.Cam_X    = "x",
	.Cam_Y    = "y",
	.Cam_Zoom = "zoom",
	.Cam_Rot  = "rot",
	.Opacity  = "opacity",
}

// enum_format writes an enum value as the text file spells it:
// Ease_In_Out -> "ease-in-out".
enum_format :: proc(v: any) -> string {
	low := strings.to_lower(fmt.tprint(v), context.temp_allocator)
	out, _ := strings.replace_all(low, "_", "-", context.temp_allocator)
	return out
}

// keys_lines_add puts keys with the same target, time and ease on one line.
keys_lines_add :: proc(lines: ^[dynamic]Child_Line, p: ^core.Project, cut: core.Id, names: Names) {
	Group_Key :: struct {
		target: core.Id,
		rel:    int,
		ease:   core.Ease,
	}
	at := make(map[Group_Key]int, 16, context.temp_allocator)
	for k in p.keys {
		if k.cut != cut {
			continue
		}
		g := Group_Key{k.target, k.rel, k.ease}
		i, found := at[g]
		if !found {
			target := k.target == core.CAMERA ? "camera" : names.layers[k.target]
			append(lines, Child_Line{k.rel, 0, fmt.tprintf("%s %s", target, time_format(k.rel, p.fps))})
			i = len(lines) - 1
			at[g] = i
		}
		lines[i].text = fmt.tprintf("%s %s %v", lines[i].text, PROP_NAMES[k.prop], k.value)
	}
	for g, i in at {
		if g.ease != .Ease_In_Out {
			lines[i].text = fmt.tprintf("%s -- %s", lines[i].text, enum_format(g.ease))
		}
	}
}

swaps_lines_add :: proc(lines: ^[dynamic]Child_Line, p: ^core.Project, cut: core.Id, names: Names) {
	for s in p.swaps {
		if s.cut != cut {
			continue
		}
		what := s.image == core.EMPTY ? "empty" : fmt.tprintf("@%s", names.media[s.image])
		text := fmt.tprintf("%s %s %s", names.layers[s.layer], time_format(s.rel, p.fps), what)
		append(lines, Child_Line{s.rel, 1, text})
	}
}

sounds_lines_add :: proc(lines: ^[dynamic]Child_Line, p: ^core.Project, cut: core.Id, names: Names) {
	for s in p.sounds {
		if s.cut == cut && cut != 0 {
			append(lines, Child_Line{s.rel, 2, sound_line_build(p, s, names)})
		}
	}
}

// subtitles_lines_add: `Speaker says in out "text"`; a quote in the text
// is written \".
subtitles_lines_add :: proc(lines: ^[dynamic]Child_Line, p: ^core.Project, cut: core.Id) {
	for s in p.subtitles {
		if s.cut != cut {
			continue
		}
		text, _ := strings.replace_all(s.text, `"`, `\"`, context.temp_allocator)
		times := fmt.tprintf("%s %s", time_format(s.rel_in, p.fps), time_format(s.rel_out, p.fps))
		line := fmt.tprintf("says %s \"%s\"", times, text)
		if s.speaker != "" {
			line = fmt.tprintf("%s %s", s.speaker, line)
		}
		append(lines, Child_Line{s.rel_in, 3, line})
	}
}
