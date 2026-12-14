package iske_clay

import "core:fmt"
import "core:strings"
import clay "clay"
import iske "../../../impl/odin"

// Text fields and sliders. The wrapper keeps only the text being typed in
// the focused field; each change goes back as the field's change action.

Fields :: struct {
	focus: string, // the focused field's key
	text:  [dynamic]u8,
}

// field_layout: the field kinds as the DOM wrapper draws them
// (wrappers/js/dom/iske.css): a search bar, a growing box (filled with its
// label when it is a form box), a slider, or a one-line filled field.
field_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	s := side(u, inset)
	switch {
	case str(v, "variant") == "search":
		if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, s, s, 8, 8)}}) {
			search_layout(u, v)
		}
	case str(v, "variant") != "":
		if clay.UI()({layout = {sizing = {grow(), grow() if iske.truthy(field(v, "fill")) else fit()}, padding = pad(u, s, s, 0, 0)}}) {
			box_layout(u, v)
		}
	case str(v, "input") == "range":
		if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, s + 2, s + 2, 4, 4), layoutDirection = .TopToBottom, childGap = dp16(u, 4)}}) {
			slider_layout(u, v)
		}
	case:
		if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, s, s, 0, 0)}}) {
			text_field_layout(u, v, 16)
		}
	}
}

// field_value: what the field shows: the text being typed when focused.
field_value :: proc(u: ^Ui, v: iske.Value) -> (string, bool) {
	k := str(v, "k")
	if u.fields.focus == k {
		return string(u.fields.text[:]), true
	}
	return iske.value_string(field(v, "value")) if field(v, "value") != nil else "", false
}

// box_layout: a growing box: a form box is a filled field with its ⤢; a
// plain one is its text alone, 8 above and below (BodyLarge).
box_layout :: proc(u: ^Ui, v: iske.Value) {
	if iske.truthy(field(v, "form")) {
		text_field_layout(u, v, 48)
		return
	}
	value, focused := field_value(u, v)
	id := hit_add(u, str(v, "k"), focus_act(v))
	fill := iske.truthy(field(v, "fill"))
	layout := clay.LayoutConfig{sizing = {grow(), grow(dp(u, 120)) if fill else fit()}, padding = pad(u, 0, 0, 8, 8)}
	if clay.UI(id)({layout = layout}) {
		field_text_layout(u, "", value, str(v, "placeholder"), focused)
	}
}

// text_field_layout: M3 filled text field (FilledTextFieldTokens): at least
// 56 high, surface container highest, 4 top corners, 8 16 0 inside, a 1 dp
// on-surface-variant line (2 dp primary when focused); a form box keeps 48
// at its end for its ⤢.
text_field_layout :: proc(u: ^Ui, v: iske.Value, end: f32) {
	value, focused := field_value(u, v)
	id := hit_add(u, str(v, "k"), focus_act(v))
	r := dp(u, 4)
	line := clay.BorderElementConfig{color = colour_get(u, "primary" if focused else "on-surface-variant"), width = {bottom = dp16(u, 2 if focused else 1)}}
	layout := clay.LayoutConfig{sizing = {grow(), fit(dp(u, 56))}, padding = pad(u, 16, end, 8, 0), layoutDirection = .TopToBottom, childAlignment = {y = .Center}}
	if clay.UI(id)({layout = layout, backgroundColor = colour_get(u, "surface-container-highest"), cornerRadius = {r, r, 0, 0}, border = line}) {
		field_text_layout(u, str(v, "label"), value, str(v, "placeholder"), focused, 8)
		if full := field(v, "full"); full != nil {
			full_button_layout(u, v, full)
		}
	}
}

// full_button_layout: a form box's ⤢ (open in full screen): a 48 icon
// button at the box's top end, on-surface-variant.
full_button_layout :: proc(u: ^Ui, v: iske.Value, full: iske.Value) {
	id := hit_add(u, strings.concatenate({str(v, "k"), "|full"}), full)
	s := clay.SizingFixed(dp(u, 48))
	float := clay.FloatingElementConfig{attachTo = .Parent, attachment = {.RightTop, .RightTop}, zIndex = u.z + 1}
	if clay.UI(id)({layout = {sizing = {s, s}, childAlignment = {.Center, .Center}}, floating = float}) {
		text_put(u, "open_in_full", ICON, colour_get(u, "on-surface-variant"))
	}
}

// field_text_layout: a field's label (BodySmall, when it has one) over its
// text (BodyLarge) or its placeholder (on-surface-variant), with a caret
// when focused; below bottom dp under the text.
field_text_layout :: proc(u: ^Ui, label, value, placeholder: string, focused: bool, below: f32 = 0) {
	if clay.UI()({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom, padding = pad(u, 0, 0, 0, below)}}) {
		if label != "" {
			text_put(u, label, SMALL, colour_get(u, "primary" if focused else "on-surface-variant"))
		}
		switch {
		case focused:
			text_put(u, fmt.aprintf("%s|", value), BODY, colour_get(u, "on-surface"))
		case value == "" && placeholder != "":
			text_put(u, placeholder, BODY, colour_get(u, "on-surface-variant"))
		case:
			text_put(u, value, BODY, colour_get(u, "on-surface"))
		}
	}
}

// focus_act: a tap on a field focuses it (the wrapper's own action). It
// carries the field's change action and its line count for typing.
focus_act :: proc(v: iske.Value) -> iske.Value {
	if iske.truthy(field(v, "readOnly")) {
		return nil
	}
	return iske.obj("t", "focus", "k", str(v, "k"), "value", field(v, "value"), "change", field(v, "change"), "lines", field(v, "maxLines"))
}

// search_layout: M3 search bar: 56 high, full round, surface container
// high, 16 inside, a leading search icon (on-surface), BodyLarge.
search_layout :: proc(u: ^Ui, v: iske.Value) {
	value, focused := field_value(u, v)
	id := hit_add(u, str(v, "k"), focus_act(v))
	layout := clay.LayoutConfig{sizing = {grow(), clay.SizingFixed(dp(u, 56))}, padding = pad(u, 16, 16, 0, 0), childGap = dp16(u, 16), childAlignment = {y = .Center}}
	if clay.UI(id)({layout = layout, backgroundColor = colour_get(u, "surface-container-high"), cornerRadius = clay.CornerRadiusAll(dp(u, 28))}) {
		text_put(u, "search", ICON, colour_get(u, "on-surface"))
		field_text_layout(u, "", value, str(v, "placeholder"), focused)
	}
}

// slider_layout: the label (BodyLarge), the value (BodyMedium,
// on-surface-variant), the slider in a 32 high box, and its tick marks, 4
// apart (as the DOM wrapper). The slider is M3's (SliderTokens): tracks 16
// high, full round (primary, then secondary container), 6 from a 4 wide
// handle (as high as the box here; M3's is 44).
slider_layout :: proc(u: ^Ui, v: iske.Value) {
	r := list(v, "range")
	lo, hi := f32(iske.number_get(r[0])), f32(iske.number_get(r[1]))
	value := f32(iske.number_get(field(v, "value")))
	at := clamp((value - lo) / max(hi - lo, 1e-6), 0, 1)
	text_put(u, str(v, "label"), BODY, colour_get(u, "on-surface"))
	text_put(u, iske.value_string(field(v, "value")), SUPPORT, colour_get(u, "on-surface-variant"))
	k := strings.concatenate({str(v, "k"), "|slider"})
	u.hits[clay.ID(k).id] = Hit{k = str(v, "k"), tap = slider_act(v)}
	// 32 high and 2 above and below, less the 6 the ticks move up.
	if clay.UI()({layout = {sizing = {grow(), clay.SizingFixed(dp(u, 30))}, padding = pad(u, 2, 2, 2, 0)}}) {
		layout := clay.LayoutConfig{sizing = {grow(), clay.SizingFixed(dp(u, 32))}, childGap = dp16(u, 6), childAlignment = {y = .Center}}
		if clay.UI(clay.ID(k))({layout = layout}) {
			track_layout(u, at, "primary")
			s := clay.SizingFixed(dp(u, 32))
			if clay.UI()({layout = {sizing = {clay.SizingFixed(dp(u, 4)), s}}, backgroundColor = colour_get(u, "primary"), cornerRadius = clay.CornerRadiusAll(dp(u, 2))}) {}
			track_layout(u, 1 - at, "secondary-container")
		}
	}
	ticks_layout(u, int(iske.number_get(field(v, "ticks"))))
}

// ticks_layout: n dots of 4, spread from end to end, 8 in from each end,
// on-surface-variant at 60%.
ticks_layout :: proc(u: ^Ui, n: int) {
	if n <= 0 {
		return
	}
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 8, 8, 0, 0)}}) {
		s := clay.SizingFixed(dp(u, 4))
		for i in 0 ..< n {
			if i > 0 {
				if clay.UI()({layout = {sizing = {grow(), s}}}) {}
			}
			if clay.UI()({layout = {sizing = {s, s}}, backgroundColor = colour_get(u, "on-surface-variant", 0.6), cornerRadius = clay.CornerRadiusAll(dp(u, 2))}) {}
		}
	}
}

track_layout :: proc(u: ^Ui, part: f32, role: string) {
	if part <= 0 {
		return
	}
	h := clay.SizingFixed(dp(u, 16))
	w := clay.SizingPercent(part * 0.97)
	if clay.UI()({layout = {sizing = {w, h}}, backgroundColor = colour_get(u, role), cornerRadius = clay.CornerRadiusAll(dp(u, 8))}) {}
}

// slider_act: a slider's change, marked so the pointer fills in the value.
slider_act :: proc(v: iske.Value) -> iske.Value {
	if field(v, "change") == nil || iske.truthy(field(v, "readOnly")) {
		return nil
	}
	return iske.obj("t", "slide", "change", field(v, "change"), "range", field(v, "range"), "step", field(v, "step"))
}
