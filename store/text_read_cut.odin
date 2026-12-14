package store

import "core:reflect"
import "core:strconv"
import "core:strings"
import core "../core"

// fields_read sets struct fields from "name value" pairs; a bool field is
// a flag with no value. It gives false when a pair was not right.
fields_read :: proc(record: ^$T, mods: []string) -> bool {
	all_ok := true
	for i := 0; i < len(mods); i += 1 {
		name, _ := strings.replace_all(mods[i], "-", "_", context.temp_allocator)
		f := reflect.struct_field_by_name(T, name)
		if f.type == nil || f.type.id == string || name == "id" || name == "look" {
			all_ok = false
			continue
		}
		ptr := rawptr(uintptr(record) + f.offset)
		if f.type.id == bool && (i + 1 >= len(mods) || !bool_is(mods[i + 1])) {
			(^bool)(ptr)^ = true
			continue
		}
		i += 1
		if i >= len(mods) || !value_parse(any{ptr, f.type.id}, mods[i]) {
			all_ok = false
		}
	}
	return all_ok
}

bool_is :: proc(s: string) -> bool {
	return s == "yes" || s == "no"
}

// value_parse reads one value into v (f32, int, bool, colour or edge).
value_parse :: proc(v: any, s: string) -> bool {
	ok := true
	switch &x in v {
	case f32:
		x, ok = strconv.parse_f32(s)
	case int:
		x, ok = strconv.parse_int(s)
	case bool:
		x, ok = s == "yes", bool_is(s)
	case core.Rgba:
		x, ok = rgba_parse(s)
	case core.Edge:
		x, ok = enum_parse(core.Edge, s)
	case:
		ok = false
	}
	return ok
}

// rgba_parse reads "#rrggbb" or "#rrggbbaa" (CSS Color 4).
rgba_parse :: proc(s: string) -> (core.Rgba, bool) {
	if !strings.has_prefix(s, "#") || (len(s) != 7 && len(s) != 9) {
		return {}, false
	}
	c := core.Rgba{0, 0, 0, 255}
	for i in 0 ..< (len(s) - 1) / 2 {
		n, ok := strconv.parse_u64_of_base(s[1 + 2 * i:3 + 2 * i], 16)
		if !ok {
			return {}, false
		}
		c[i] = u8(n)
	}
	return c, true
}

// child_read reads a `##` line of a cut: a subtitle (it has a quote), or
// "target time ..." where the target is camera, a layer or a sound.
child_read :: proc(r: ^Reader, text, line: string) {
	switch {
	case r.group != .Cut:
		kept_add(r, line, "A ## line goes under a cut.")
	case strings.contains(text, `"`):
		subtitle_read(r, text, line)
	case:
		target_read(r, text, line)
	}
}

target_read :: proc(r: ^Reader, text, line: string) {
	head, mods := mods_split(text)
	words := strings.fields(head, context.temp_allocator)
	at := 0
	for at < len(words) && !time_is(words[at]) {
		at += 1
	}
	if at == 0 || at >= len(words) {
		kept_add(r, line, "Reel does not know this line.")
		return
	}
	target := strings.join(words[:at], " ", context.temp_allocator)
	rel, _ := time_parse(words[at], r.p.fps)
	layer, is_layer := r.layers[target]
	switch {
	case target == "camera":
		keys_read(r, core.CAMERA, rel, words[at + 1:], mods, line)
	case is_layer && strings.contains(head, "@") || is_layer && words[len(words) - 1] == "empty":
		swap_read(r, layer, rel, head, line)
	case is_layer:
		keys_read(r, layer, rel, words[at + 1:], mods, line)
	case:
		sound_read(r, text, line)
	}
}

keys_read :: proc(r: ^Reader, target: core.Id, rel: int, pairs, mods: []string, line: string) {
	ease := core.Ease.Ease_In_Out
	if len(mods) > 0 {
		e, ok := enum_parse(core.Ease, mods[0])
		ease = ok ? e : ease
	}
	if len(pairs) == 0 || len(pairs) % 2 != 0 {
		kept_add(r, line, "A key line is: target time prop value ...")
		return
	}
	for i := 0; i < len(pairs); i += 2 {
		prop, pok := prop_parse(pairs[i], target == core.CAMERA)
		value, vok := strconv.parse_f32(pairs[i + 1])
		if !pok || !vok {
			kept_add(r, line, "A key needs x, y, zoom or rot (camera), or opacity (layer), and a number.")
			return
		}
		k := core.Key{core.id_create(&r.p.next_id), r.cut, target, prop, rel, value, ease}
		append(&r.p.keys, k)
	}
}

prop_parse :: proc(s: string, camera: bool) -> (core.Prop, bool) {
	for name, prop in PROP_NAMES {
		if name == s && camera == (prop != .Opacity) {
			return prop, true
		}
	}
	return {}, false
}

// swap_read: "Layer time @media" or "Layer time empty".
swap_read :: proc(r: ^Reader, layer: core.Id, rel: int, head, line: string) {
	s := core.Swap{id = core.id_create(&r.p.next_id), cut = r.cut, layer = layer, rel = rel}
	if _, sep, name := strings.partition(head, "@"); sep != "" {
		id, found := r.media[strings.trim_space(name)]
		if !found {
			kept_add(r, line, "No media has this name.")
			return
		}
		s.image = id
	}
	append(&r.p.swaps, s)
}

// sound_read: "media time -- gain 0.8 length 2s" (in a cut, or in Music).
sound_read :: proc(r: ^Reader, text, line: string) {
	head, mods := mods_split(text)
	name := strings.trim_space(head)
	rel := 0
	if i := strings.last_index(head, " "); i >= 0 && time_is(head[i + 1:]) {
		name, rel = strings.trim_space(head[:i]), time_parse(head[i + 1:], r.p.fps) or_else 0
	}
	media, found := r.media[name]
	if !found {
		kept_add(r, line, "No layer or media has this name.")
		return
	}
	s := core.Sound{id = core.id_create(&r.p.next_id), cut = r.cut, media = media, rel = rel, gain = 1}
	for i := 0; i + 1 < len(mods); i += 2 {
		switch mods[i] {
		case "gain":
			s.gain = strconv.parse_f32(mods[i + 1]) or_else 1
		case "length":
			s.length = time_parse(mods[i + 1], r.p.fps) or_else 0
		}
	}
	append(&r.p.sounds, s)
}

// subtitle_read: `[Speaker] says in out "text"` (\" is a quote).
subtitle_read :: proc(r: ^Reader, text, line: string) {
	q := strings.index(text, `"`)
	words := strings.fields(text[:q], context.temp_allocator)
	n := len(words)
	if n < 3 || words[n - 3] != "says" || !strings.has_suffix(text, `"`) || len(text) - q < 2 {
		kept_add(r, line, `A subtitle line is: Speaker says 1s 3s "text".`)
		return
	}
	s := core.Subtitle{id = core.id_create(&r.p.next_id), cut = r.cut}
	s.rel_in, _ = time_parse(words[n - 2], r.p.fps)
	s.rel_out, _ = time_parse(words[n - 1], r.p.fps)
	s.speaker = strings.clone(strings.join(words[:n - 3], " ", context.temp_allocator))
	body, _ := strings.replace_all(text[q + 1:len(text) - 1], `\"`, `"`, context.temp_allocator)
	s.text = strings.clone(body)
	append(&r.p.subtitles, s)
}
