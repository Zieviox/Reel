package iske_clay

import "core:strings"
import "core:unicode/utf8"
import clay "clay"
import iske "../../../impl/odin"

// Typing in the focused field. The host starts its text input while
// focus_get gives a key, and gives the typed text and the edit keys here.
// Each edit sends the field's change action with the whole new value.

Text_Key :: enum u8 {
	Back, // remove the last character
	Enter, // a new line, or the end of a one-line field
	Escape, // the end of typing
}

focus_get :: proc(u: ^Ui) -> string {
	return u.fields.focus
}

focus_start :: proc(u: ^Ui, a: iske.Value) {
	focus_end(u)
	u.fields.focus = strings.clone(str(a, "k"), u.alloc)
	value := field(a, "value")
	if value != nil {
		append(&u.fields.text, iske.value_string(value))
	}
}

focus_end :: proc(u: ^Ui) {
	delete(u.fields.focus, u.alloc)
	u.fields.focus = ""
	clear(&u.fields.text)
}

text_add :: proc(u: ^Ui, s: string) -> iske.Value {
	if u.fields.focus == "" {
		return nil
	}
	append(&u.fields.text, s)
	return change_send(u)
}

text_key :: proc(u: ^Ui, key: Text_Key) -> iske.Value {
	if u.fields.focus == "" {
		return nil
	}
	switch key {
	case .Back:
		_, size := utf8.decode_last_rune(u.fields.text[:])
		resize(&u.fields.text, len(u.fields.text) - size)
		return change_send(u)
	case .Enter:
		if iske.number_get(field(focus_hit(u).tap, "lines")) != 1 {
			return text_add(u, "\n")
		}
		focus_end(u)
	case .Escape:
		focus_end(u)
	}
	return nil
}

// focus_hit: the focused field's tap in the tree drawn last.
focus_hit :: proc(u: ^Ui) -> Hit {
	return u.hits[clay.ID(u.fields.focus).id]
}

// change_send: the field's change action with the typed value. A field that
// left the tree ends the typing.
change_send :: proc(u: ^Ui) -> iske.Value {
	context.allocator = u.scratch
	change, ok := field(focus_hit(u).tap, "change").(iske.Obj)
	if !ok {
		focus_end(u)
		return nil
	}
	out := iske.obj_copy(change)
	iske.obj_set(&out, "value", strings.clone(string(u.fields.text[:])))
	return from_set(out, u.fields.focus)
}
