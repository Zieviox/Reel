package iske

import "core:fmt"
import "core:strconv"
import "core:strings"
import "core:unicode/utf8"

// Layout text to a node tree (the same rules as impl/js/src/parse.js).
// Pure: every problem goes to the warnings list.

Token :: struct {
	text:   string,
	quoted: bool,
}

Mod :: struct {
	id:      string,
	src:     string, // "@DATA" or "$value"; empty: none
	val:     string,
	has_val: bool,
	num:     f64,
	has_num: bool,
}

Nav :: struct {
	type: string, // ">", ">>" or "<"
	to:   string,
}

Node :: struct {
	line:       int,
	depth:      int,
	title:      string,
	title_ref:  string,
	kind:       string, // L T I C U, or empty
	k_s:        string, // its style ID
	input:      string, // b t x dt s, or empty
	i_s:        string,
	inh_input:  string, // letters after L pass down to the children
	inh_s:      string,
	nav:        Maybe(Nav),
	help:       string,
	help_ref:   string,
	refs:       [dynamic]string,
	dir:        string, // ":" or "::"
	mods:       [dynamic]Mod,
	children:   [dynamic]^Node,
	range:      Maybe([2]f64),
	is_def:     bool,
	params:     []string,
	anim_open:  string,
	anim_close: string,
	triggers:   []string,
	custom:     string, // "~name": a custom element the app draws (SPEC 11.2)
	parts:      []^Node, // "A | B"
	bar_parts:  []^Node, // "# Group | A | B"
}

Warn :: ^[dynamic]string

warn_add :: proc(w: Warn, msg: string) {
	for m in w {
		if m == msg {
			return
		}
	}
	append(w, msg)
}

// tokenize: quoted texts, "--" (and "--x" as "--" "x"), and words.
tokenize :: proc(s: string) -> [dynamic]Token {
	out := make([dynamic]Token)
	i := 0
	for i < len(s) {
		if s[i] == ' ' || s[i] == '\t' {
			i += 1
			continue
		}
		if q := s[i]; q == '"' || q == '\'' {
			if end := strings.index_byte(s[i + 1:], q); end >= 0 {
				append(&out, Token{s[i + 1:i + 1 + end], true})
				i += end + 2
				continue
			}
		}
		end := i
		for end < len(s) && s[end] != ' ' && s[end] != '\t' {
			end += 1
		}
		word_add(&out, s[i:end])
		i = end
	}
	return out
}

word_add :: proc(out: ^[dynamic]Token, w: string) {
	if w == "--" {
		append(out, Token{"--", false})
	} else if strings.has_prefix(w, "--") && w[2] != '-' {
		append(out, Token{"--", false}, Token{w[2:], false})
	} else {
		append(out, Token{w, false})
	}
}

tok_is :: proc(x: Token, list: ..string) -> bool {
	if x.quoted {
		return false
	}
	for l in list {
		if x.text == l {
			return true
		}
	}
	return false
}

ref_is :: proc(x: Token) -> bool {
	return !x.quoted && len(x.text) > 0 && (x.text[0] == '@' || x.text[0] == '$')
}

node_new :: proc(line: int) -> ^Node {
	n := new(Node)
	n.line = line
	return n
}

word_char :: proc(c: byte) -> bool {
	return c == '_' || (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

// mod_split reads "id", "id@SRC-val", "id$src", "id12" or "id1.5".
mod_split :: proc(s: string, sigils: string) -> (m: Mod, ok: bool) {
	i := 0
	for i < len(s) && s[i] >= 'a' && s[i] <= 'z' {
		i += 1
	}
	if i == 0 {
		return {}, false
	}
	m.id = s[:i]
	rest := s[i:]
	switch {
	case rest == "":
		return m, true
	case strings.index_byte(sigils, rest[0]) >= 0:
		return mod_src_split(m, rest)
	case rest[0] >= '0' && rest[0] <= '9':
		n, nok := number_strict(rest)
		m.num, m.has_num = n, true
		return m, nok
	}
	return {}, false
}

mod_src_split :: proc(mod: Mod, rest: string) -> (Mod, bool) {
	m := mod
	j := 1
	for j < len(rest) && (word_char(rest[j]) || rest[j] == '.' || rest[j] == '/') {
		j += 1
	}
	if j == 1 {
		return {}, false
	}
	m.src = rest[:j]
	tail := rest[j:]
	if tail == "" {
		return m, true
	}
	if tail[0] != '-' || strings.index_any(tail, " \t") >= 0 {
		return {}, false
	}
	m.val, m.has_val = tail[1:], true
	return m, true
}

// number_strict: \d+(\.\d+)?
number_strict :: proc(s: string) -> (f64, bool) {
	dot := false
	for c, i in transmute([]byte)s {
		if c == '.' && !dot && i > 0 && i < len(s) - 1 {
			dot = true
		} else if c < '0' || c > '9' {
			return 0, false
		}
	}
	return strconv.parse_f64(s)
}

mod_parse :: proc(x: Token, n: ^Node, w: Warn) {
	if x.quoted {
		n.help = x.text
		return
	}
	if ref_is(x) {
		n.help_ref = x.text
		return
	}
	m, ok := mod_split(x.text, "@$")
	if !ok || !mod_known(m.id) {
		warn_add(w, fmt.aprintf("line %d: unknown modifier \"%s\"", n.line, x.text))
		return
	}
	append(&n.mods, m)
}

mod_is :: proc(x: Token) -> bool {
	if x.quoted || ref_is(x) {
		return true
	}
	_, ok := mod_split(x.text, "@")
	return ok
}

// dash_at: a keyboard's — or – counts as -- when only modifiers follow it.
dash_at :: proc(tk: []Token) -> int {
	outer: for x, i in tk {
		if !tok_is(x, "—", "–") || i == len(tk) - 1 {
			continue
		}
		for y in tk[i + 1:] {
			if !mod_is(y) {
				continue outer
			}
		}
		return i
	}
	return -1
}

mods_take :: proc(tk: []Token, n: ^Node, w: Warn) -> []Token {
	at := -1
	for x, i in tk {
		if tok_is(x, "--") {
			at = i
			break
		}
	}
	if at < 0 {
		at = dash_at(tk)
	}
	if at < 0 {
		return tk
	}
	for x in tk[at + 1:] {
		mod_parse(x, n, w)
	}
	return tk[:at]
}

help_take :: proc(tk: []Token, n: ^Node) -> []Token {
	if len(tk) > 1 && tk[len(tk) - 1].quoted {
		n.help = tk[len(tk) - 1].text
		return tk[:len(tk) - 1]
	}
	return tk
}

nav_take :: proc(tk: []Token, n: ^Node) -> []Token {
	for x, i in tk {
		if tok_is(x, ">", ">>", "<") {
			words := make([dynamic]string, context.temp_allocator)
			for y in tk[i + 1:] {
				append(&words, y.text)
			}
			n.nav = Nav{x.text, strings.join(words[:], " ")}
			return tk[:i]
		}
	}
	return tk
}

refs_take :: proc(tk: []Token, n: ^Node) -> []Token {
	t := tk
	for len(t) > 0 && ref_is(t[len(t) - 1]) {
		inject_at(&n.refs, 0, t[len(t) - 1].text)
		t = t[:len(t) - 1]
	}
	if len(n.refs) > 0 && len(t) > 0 && tok_is(t[len(t) - 1], ":", "::") {
		n.dir = t[len(t) - 1].text
		t = t[:len(t) - 1]
	}
	return t
}

// range_take: "60,200" makes the line a slider from 60 to 200.
range_take :: proc(tk: []Token, n: ^Node) -> []Token {
	if len(tk) == 0 || tk[len(tk) - 1].quoted {
		return tk
	}
	lo, sep, hi := strings.partition(tk[len(tk) - 1].text, ",")
	a, aok := strconv.parse_f64(lo)
	b, bok := strconv.parse_f64(hi)
	if sep == "" || !aok || !bok || !range_word(lo) || !range_word(hi) {
		return tk
	}
	n.range = [2]f64{a, b}
	return tk[:len(tk) - 1]
}

// range_word: -?[\d.]+
range_word :: proc(s: string) -> bool {
	t := strings.trim_prefix(s, "-")
	if t == "" {
		return false
	}
	for c in transmute([]byte)t {
		if c != '.' && (c < '0' || c > '9') {
			return false
		}
	}
	return true
}

// anims_take: "!rise>" plays rise as the line comes, "!rise<" as it goes.
anims_take :: proc(tk: []Token, n: ^Node) -> [dynamic]Token {
	out := make([dynamic]Token)
	for x in tk {
		name, dir, ok := anim_split(x)
		if !ok {
			append(&out, x)
			continue
		}
		if dir != '<' {
			n.anim_open = name
		}
		if dir != '>' {
			n.anim_close = name
		}
	}
	return out
}

anim_split :: proc(x: Token) -> (name: string, dir: byte, ok: bool) {
	s := x.text
	if x.quoted || len(s) < 2 || s[0] != '!' {
		return
	}
	s = s[1:]
	if c := s[len(s) - 1]; c == '<' || c == '>' {
		dir, s = c, s[:len(s) - 1]
	}
	for c in transmute([]byte)s {
		if !word_char(c) && c != '-' {
			return
		}
	}
	return s, dir, len(s) > 0
}

// triggers_take: "Find U ctrl+k f3": the words after U are its triggers.
// custom_take: "## Route Map ~map": a custom element (SPEC 11.2); the app
// draws "map" itself (^~[a-z][\w-]*$).
custom_take :: proc(tk: []Token, n: ^Node) -> []Token {
	for x, i in tk {
		if !x.quoted && custom_word_is(x.text) {
			n.custom = x.text[1:]
			out := make([]Token, len(tk) - 1)
			copy(out, tk[:i])
			copy(out[i:], tk[i + 1:])
			return out
		}
	}
	return tk
}

custom_word_is :: proc(s: string) -> bool {
	if len(s) < 2 || s[0] != '~' || s[1] < 'a' || s[1] > 'z' {
		return false
	}
	for c in transmute([]u8)s[2:] {
		if !word_char(c) && c != '-' {
			return false
		}
	}
	return true
}

triggers_take :: proc(tk: []Token, n: ^Node) -> []Token {
	for x, i in tk {
		if !x.quoted && x.text == "U" && i < len(tk) - 1 {
			tr := make([]string, len(tk) - i - 1)
			for y, j in tk[i + 1:] {
				tr[j] = strings.to_lower(y.text)
			}
			n.triggers = tr
			return tk[:i + 1]
		}
	}
	return tk
}

Letter :: struct {
	id:    string,
	style: string,
}

// letter_split: ^(?:([LTICU]|dt|[btx])(\d+|_[\w-]+)?|(_[\w-]+))$
letter_split :: proc(s: string) -> (l: Letter, ok: bool) {
	rest := s
	switch {
	case strings.has_prefix(s, "dt"):
		l.id, rest = "dt", s[2:]
	case len(s) > 0 && strings.index_byte("LTICUbtx", s[0]) >= 0:
		l.id, rest = s[:1], s[1:]
	}
	if rest == "" {
		return l, l.id != ""
	}
	if rest[0] == '_' && len(rest) > 1 && style_word(rest[1:]) {
		l.style = rest[1:]
		return l, true
	}
	if l.id != "" && digits_is(rest) {
		l.style = rest
		return l, true
	}
	return {}, false
}

style_word :: proc(s: string) -> bool {
	for c in transmute([]byte)s {
		if !word_char(c) && c != '-' {
			return false
		}
	}
	return true
}

digits_is :: proc(s: string) -> bool {
	for c in transmute([]byte)s {
		if c < '0' || c > '9' {
			return false
		}
	}
	return len(s) > 0
}

letters_take :: proc(tk: []Token) -> (rest: []Token, found: [dynamic]Letter) {
	rest = tk
	found = make([dynamic]Letter, context.temp_allocator)
	for len(rest) > 0 {
		x := rest[len(rest) - 1]
		l, ok := letter_split(x.text)
		if x.quoted || !ok {
			break
		}
		inject_at(&found, 0, l)
		rest = rest[:len(rest) - 1]
	}
	return
}

// letters_apply: letters after L (or C) pass down to the children, letters
// before L (or with no L) belong to the line itself.
letters_apply :: proc(letters: []Letter, n: ^Node, w: Warn) {
	after_l := false
	for l in letters {
		switch {
		case l.id == "":
			n.i_s = l.style
		case strings.contains("LTICU", l.id) && len(l.id) == 1:
			if n.kind != "" {
				warn_add(w, fmt.aprintf("line %d: two structure letters (%s, %s)", n.line, n.kind, l.id))
			}
			n.kind, n.k_s = l.id, l.style
			after_l = after_l || l.id == "L" || l.id == "C"
		case after_l:
			n.inh_input, n.inh_s = l.id, l.style
		case:
			n.input, n.i_s = l.id, l.style
		}
	}
	if n.kind == "L" && n.input != "" {
		msg := "line %d: \"%s\" before L belongs to the list itself, which isn't drawn yet"
		warn_add(w, fmt.aprintf(msg, n.line, n.input))
	}
}

// title_take: a title can be data (@NAME); on a list, "Theme @THEMES" is
// a caption and the data the list repeats over.
title_take :: proc(tk: []Token, n: ^Node) {
	words := make([]string, len(tk), context.temp_allocator)
	for x, i in tk {
		words[i] = x.text
	}
	last := len(words) > 0 ? words[len(words) - 1] : ""
	switch {
	case len(tk) == 1 && !tk[0].quoted && ref_is(tk[0]):
		n.title_ref = words[0]
	case (n.kind == "L" || n.kind == "C") && len(tk) > 1 && ref_letter_is(last):
		n.title_ref = last
		n.title = strings.join(words[:len(words) - 1], " ")
	case:
		n.title = strings.join(words, " ")
	}
}

// ref_letter_is: ^[@$][A-Za-z]
ref_letter_is :: proc(s: string) -> bool {
	if len(s) < 2 || (s[0] != '@' && s[0] != '$') {
		return false
	}
	c := s[1]
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

line_parse :: proc(body: string, line: int, w: Warn) -> ^Node {
	n := node_new(line)
	all := tokenize(body)
	kept := anims_take(all[:], n)
	tk := mods_take(kept[:], n, w)
	tk = help_take(tk, n)
	tk = nav_take(tk, n)
	tk = refs_take(tk, n)
	tk = range_take(tk, n)
	tk = custom_take(tk, n)
	tk = triggers_take(tk, n)
	rest, letters := letters_take(tk)
	tk = rest
	if len(tk) == 0 && len(letters) > 0 {
		tk = []Token{{letters[0].id, false}}
		ordered_remove(&letters, 0)
	}
	letters_apply(letters[:], n, w)
	if n.range != nil && n.input == "" && n.kind == "" {
		n.input = "s"
	}
	title_take(tk, n)
	solo := len(n.refs) == 1 && n.input != ""
	if len(tk) == 0 && n.title_ref == "" && len(n.refs) > 0 && !solo && data_word_is(n.refs[0]) {
		n.title_ref = n.refs[0]
		ordered_remove(&n.refs, 0)
	}
	return n
}

// data_word_is: ^(@[A-Z]|\$[a-z])
data_word_is :: proc(s: string) -> bool {
	if len(s) < 2 {
		return false
	}
	return (s[0] == '@' && s[1] >= 'A' && s[1] <= 'Z') || (s[0] == '$' && s[1] >= 'a' && s[1] <= 'z')
}

// bar_split splits "A | B" (spaces around |); ok when there are parts.
bar_split :: proc(body: string) -> (parts: [dynamic]string, ok: bool) {
	parts = make([dynamic]string, context.temp_allocator)
	start := 0
	for i := 0; i < len(body); i += 1 {
		if body[i] != '|' || i == 0 || i == len(body) - 1 {
			continue
		}
		if space_is(body[i - 1]) && space_is(body[i + 1]) {
			append(&parts, strings.trim_space(body[start:i]))
			start = i + 1
		}
	}
	append(&parts, strings.trim_space(body[start:]))
	ok = len(parts) > 1 && parts[0] != "" && parts[len(parts) - 1] != ""
	return
}

space_is :: proc(c: byte) -> bool {
	return c == ' ' || c == '\t'
}

heading_parse :: proc(depth: int, body: string, line: int, w: Warn) -> ^Node {
	if parts, split := bar_split(body); split {
		n: ^Node
		list := make([]^Node, len(parts) - 1)
		for p, i in parts[1:] {
			list[i] = heading_parse(2 if depth == 1 else depth, p, line, w)
		}
		if depth == 1 {
			n = heading_parse(1, parts[0], line, w)
			n.bar_parts = list
			return n
		}
		n = node_new(line)
		n.depth = depth
		n.parts = make([]^Node, len(parts))
		n.parts[0] = heading_parse(depth, parts[0], line, w)
		copy(n.parts[1:], list)
		return n
	}
	return heading_plain_parse(depth, body, line, w)
}

heading_plain_parse :: proc(depth: int, body: string, line: int, w: Warn) -> ^Node {
	if strings.trim_space(body) == "|" {
		warn_add(w, fmt.aprintf("line %d: a line is \"-\"; \"|\" puts things side by side (A | B)", line))
	}
	params := make([dynamic]string)
	rest := body
	if depth == 1 {
		words := strings.fields(body, context.temp_allocator)
		kept := make([dynamic]string, context.temp_allocator)
		for wd in words {
			if wd[0] == '$' {
				append(&params, wd)
			} else {
				append(&kept, wd)
			}
		}
		if len(params) > 0 {
			rest = strings.join(kept[:], " ")
		}
	}
	n := line_parse(rest, line, w)
	n.depth, n.is_def, n.params = depth, len(params) > 0, params[:]
	return n
}

// layout_parse: "#" lines to groups (indents also work, one style a file).
layout_parse :: proc(src: string, w: Warn) -> [dynamic]^Node {
	text := src
	switch layout_style_get(src) {
	case "mixed":
		warn_add(w, "this layout mixes # lines and indented lines: use one style per file")
	case "indent":
		text = hashes_build(src, w)
	}
	root := Node{}
	stack := make([dynamic]^Node, context.temp_allocator)
	append(&stack, &root)
	lines := strings.split(text, "\n", context.temp_allocator)
	for raw, i in lines {
		t := strings.trim_space(raw)
		if t != "" && !strings.has_prefix(t, "//") {
			layout_line_add(&stack, t, i + 1, w)
		}
	}
	return root.children
}

// layout_line_add: one "#" line under the nearest line with fewer #.
layout_line_add :: proc(stack: ^[dynamic]^Node, t: string, line: int, w: Warn) {
	hashes := 0
	for hashes < len(t) && t[hashes] == '#' {
		hashes += 1
	}
	if hashes == 0 {
		warn_add(w, fmt.aprintf("line %d: a line must start with #", line))
		return
	}
	n := heading_parse(hashes, strings.trim_space(t[hashes:]), line, w)
	for len(stack) > 1 && stack[len(stack) - 1].depth >= n.depth {
		pop(stack)
	}
	append(&stack[len(stack) - 1].children, n)
	append(stack, n.parts != nil ? n.parts[0] : n)
}

layout_style_get :: proc(src: string) -> string {
	lines, hashes := 0, 0
	for raw in strings.split_lines(src, context.temp_allocator) {
		t := strings.trim_space(raw)
		if t == "" || strings.has_prefix(t, "//") {
			continue
		}
		lines += 1
		hashes += strings.has_prefix(t, "#") ? 1 : 0
	}
	return hashes == lines ? "hash" : hashes > 0 ? "mixed" : "indent"
}

// hashes_build: each indent step (as the first indented line) is one more #.
hashes_build :: proc(src: string, w: Warn) -> string {
	lines := strings.split(src, "\n", context.temp_allocator)
	unit := 0
	for raw in lines {
		t := strings.trim_space(raw)
		ind := len(raw) - len(strings.trim_left(raw, " \t"))
		if t != "" && !strings.has_prefix(t, "//") && ind > 0 && unit == 0 {
			unit = ind
		}
	}
	unit = max(unit, 1)
	b := strings.builder_make(context.temp_allocator)
	for raw, i in lines {
		t := strings.trim_space(raw)
		ind := len(raw) - len(strings.trim_left(raw, " \t"))
		if t != "" && !strings.has_prefix(t, "//") {
			if ind % unit != 0 {
				warn_add(w, fmt.aprintf("line %d: indent is not a whole step of %d", i + 1, unit))
			}
			t = fmt.tprintf("%s %s", strings.repeat("#", int(f64(ind) / f64(unit) + 0.5) + 1, context.temp_allocator), t)
		}
		strings.write_string(&b, t)
		if i < len(lines) - 1 {
			strings.write_byte(&b, '\n')
		}
	}
	return strings.to_string(b)
}

rune_count :: proc(s: string) -> int {
	return utf8.rune_count_in_string(s)
}
