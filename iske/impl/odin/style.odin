package iske

import "core:fmt"
import "core:strconv"
import "core:strings"

// Style sheet text to a Sheet (impl/js/src/style.js). Colours built from
// seeds (tint.js, colours.js) are not here yet: the default roles stay.

Given :: struct {
	main, other, light, dark: string,
}

Sheet :: struct {
	styles:       map[string]Style,
	anims:        map[string]Style,
	roles:        map[string][2]string,
	given:        map[string]Given,
	main:         string,
	lists:        string,
	motion:       string,
	scale:        f64,
	text_scale:   f64,
	motion_speed: f64,
	density:      f64,
}

// Block: the "# id", "!anim" or "%colour" block that is open.
Block :: struct {
	kind: byte, // 's' style, 'a' anim, 'r' colour role; 0: none
	id:   string,
}

// Full-word props, and the short names they stand for.
PROP_WORDS := [][2]string {
	{"background", "bg"},
	{"color", "fg"},
	{"radius", "round"},
	{"text-size", "size"},
	{"text-weight", "tw"},
	{"grow", "weight"},
	{"width", "w"},
	{"margin", "m"},
}

prop_name :: proc(k: string) -> string {
	short, ok := pair_find(PROP_WORDS, k)
	return short if ok else k
}

style_parse :: proc(src: string, w: Warn) -> Sheet {
	out := Sheet {
		main         = "light",
		lists        = "grouped",
		motion       = "standard",
		scale        = 100,
		text_scale   = 100,
		motion_speed = 100,
	}
	for r in ROLES {
		out.roles[r[0]] = {r[1], r[2]}
	}
	cur: Block
	for raw, i in strings.split_lines(src) {
		t := strings.trim_space(raw)
		if t == "" {
			cur = {}
		}
		if t != "" && !strings.has_prefix(t, "//") {
			style_line_read(&out, &cur, t, i, w)
		}
	}
	roles_build(&out)
	return out
}

// roles_build: the roles the sheet did not give: fill modes, the colours
// from the seeds (tint), and toggle-on from primary.
roles_build :: proc(out: ^Sheet) {
	for name in out.given {
		fill_modes(out, name)
	}
	tint_roles(out)
	if _, ok := out.given["toggle-on"]; !ok {
		out.roles["toggle-on"] = out.roles["primary"]
	}
}

style_line_read :: proc(out: ^Sheet, cur: ^Block, t: string, i: int, w: Warn) {
	words := strings.fields(t)
	if id, ok := block_head(words); ok {
		cur^ = block_open(out, id)
	} else if setting_read(out, words) {
		return
	} else if cur.kind != 0 {
		block_line_read(out, cur^, words, i, w)
	} else {
		style_one_read(out, words, i, w)
	}
}

// block_head: "# id", or "%name" / "!name" alone on its line.
block_head :: proc(words: []string) -> (string, bool) {
	if len(words) == 2 && words[0] == "#" {
		return words[1], true
	}
	if len(words) == 1 && (words[0][0] == '%' || words[0][0] == '!') && len(words[0]) > 1 {
		return words[0], true
	}
	return "", false
}

block_open :: proc(out: ^Sheet, id: string) -> Block {
	switch id[0] {
	case '!':
		out.anims[id[1:]] = make(Style)
		return {'a', id[1:]}
	case '%':
		out.given[id[1:]] = {}
		return {'r', id[1:]}
	}
	out.styles[id] = make(Style)
	return {'s', id}
}

// setting_read: main, lists, motion, density, motion-speed, scale, text-scale.
setting_read :: proc(out: ^Sheet, words: []string) -> bool {
	if len(words) != 2 {
		return false
	}
	k, v := words[0], words[1]
	n, is_num := strconv.parse_int(v)
	switch {
	case k == "main" && (v == "light" || v == "dark"):
		out.main = v
	case k == "lists" && (v == "grouped" || v == "flat"):
		out.lists = v
	case k == "motion" && (v == "standard" || v == "expressive"):
		out.motion = v
	case k == "density" && is_num && n >= -4 && n <= 4 && len(v) <= 2:
		out.density = f64(min(0, n))
	case k == "motion-speed" && is_num && n >= 0 && v[0] != '+':
		out.motion_speed = f64(n)
	case (k == "scale" || k == "text-scale") && is_num && n >= 0 && v[0] != '+':
		(k == "scale" ? &out.scale : &out.text_scale)^ = f64(n)
	case:
		return false
	}
	return true
}

// block_line_read: "prop value", or "light #.." / "dark #.." for a colour.
block_line_read :: proc(out: ^Sheet, cur: Block, words: []string, i: int, w: Warn) {
	k := words[0]
	v := strings.join(words[1:], " ")
	if v == "" {
		warn_add(w, fmt.aprintf("style line %d: \"%s\" needs a value", i + 1, k))
		return
	}
	switch cur.kind {
	case 'a':
		(&out.anims[cur.id])[k] = v
	case 's':
		(&out.styles[cur.id])[prop_name(k)] = v
	case 'r':
		g := &out.given[cur.id]
		switch k {
		case "light":
			g.light = v
		case "dark":
			g.dark = v
		case:
			warn_add(w, fmt.aprintf("style line %d: a colour takes \"light\" or \"dark\", not \"%s\"", i + 1, k))
		}
	}
}

// style_one_read: a style on one line, "id prop:value ...", or a colour
// "%name #main #other".
style_one_read :: proc(out: ^Sheet, words: []string, i: int, w: Warn) {
	id := words[0]
	if id[0] == '@' {
		warn_add(w, fmt.aprintf("style line %d: colours are marked with %%, like %%%s", i + 1, id[1:]))
	}
	if id[0] == '%' {
		out.given[id[1:]] = {main = word_at(words, 1), other = word_at(words, 2)}
		return
	}
	s := make(Style)
	for p in words[1:] {
		k := strings.index_byte(p, ':')
		if k < 1 {
			warn_add(w, fmt.aprintf("style line %d: \"%s\" needs prop:value", i + 1, p))
		} else {
			s[prop_name(p[:k])] = p[k + 1:]
		}
	}
	out.styles[id] = s
}

word_at :: proc(words: []string, i: int) -> string {
	return words[i] if i < len(words) else ""
}
