package iske_clay

import "core:strings"
import clay "clay"
import iske "../../../impl/odin"

// Rows: M3 list items, buttons and icon buttons, toggles, radios, texts.

OFF_ALPHA :: 0.38 // M3 disabled content

row_layout :: proc(u: ^Ui, v: iske.Value, seg: Seg, inset: bool) {
	switch str(v, "variant") {
	case "icon":
		icon_button_layout(u, v)
	case "button":
		button_layout(u, v, inset)
	case:
		item_layout(u, v, seg, inset)
	}
}

// content_alpha: an off line ("-- of") draws its content at 38%.
content_alpha :: proc(v: iske.Value) -> f32 {
	return OFF_ALPHA if iske.truthy(field(v, "off")) else 1
}

// item_shape: the row's colour and corners: plain, a segment of an M3
// segmented list (16 at its ends, 4 inside), or lit (secondary container).
item_shape :: proc(u: ^Ui, v: iske.Value, seg: Seg) -> (bg: clay.Color, r: clay.CornerRadius) {
	if iske.truthy(field(v, "lit")) {
		return colour_get(u, "secondary-container"), clay.CornerRadiusAll(dp(u, 16 if seg.on else 28))
	}
	if !seg.on {
		return {}, {}
	}
	top, bottom := dp(u, 16 if seg.first else 4), dp(u, 16 if seg.last else 4)
	return colour_get(u, "surface-container"), {top, top, bottom, bottom}
}

// item_layout: M3 list item: 56 high (72 with a second line), 16 side
// space, 16 between its parts. In a drawer: a drawer item; in a dialog: 24
// side space, no container.
item_layout :: proc(u: ^Ui, v: iske.Value, seg: Seg, inset: bool) {
	if u.pop == .Drawer {
		drawer_item_layout(u, v)
		return
	}
	k := str(v, "k")
	id := hit_add(u, k, on_get(v, "tap"), on_get(v, "hold"))
	bg, r := item_shape(u, v, seg)
	h := 72 if len(list(v, "subs")) > 0 else 56
	gap := 2 if seg.on && !seg.first else 0
	s := side(u, inset && !u.in_row && u.pop == .None)
	inside: f32 = 24 if u.pop == .Dialog else 16
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, s, s, f32(gap), 0)}}) {
		layout := clay.LayoutConfig {
			sizing = {grow(), fit(dp(u, f32(h)))},
			padding = pad(u, inside, inside, 10, 10),
			childGap = dp16(u, 16),
			childAlignment = {y = .Center},
		}
		u.under = bg if bg[3] > 0 else surface_get(u)
		if clay.UI(id)({layout = layout, backgroundColor = bg, cornerRadius = r}) {
			item_parts_layout(u, v, BODY)
		}
	}
}

// drawer_item_layout: M3 navigation drawer item (NavigationDrawerTokens):
// 56 high, full round, 12 from the sides, 16 inside at the start and 24 at
// the end, 12 between its parts, LabelLarge; lit: secondary container.
drawer_item_layout :: proc(u: ^Ui, v: iske.Value) {
	id := hit_add(u, str(v, "k"), on_get(v, "tap"), on_get(v, "hold"))
	lit := iske.truthy(field(v, "lit"))
	bg := colour_get(u, "secondary-container") if lit else clay.Color{}
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 12, 12, 0, 0)}}) {
		layout := clay.LayoutConfig{sizing = {grow(), fit(dp(u, 56))}, padding = pad(u, 16, 24, 8, 8), childGap = dp16(u, 12), childAlignment = {y = .Center}}
		u.under = bg if lit else surface_get(u)
		if clay.UI(id)({layout = layout, backgroundColor = bg, cornerRadius = clay.CornerRadiusAll(dp(u, 28))}) {
			item_parts_layout(u, v, LABEL)
		}
	}
}

item_parts_layout :: proc(u: ^Ui, v: iske.Value, st: Text_Style) {
	a := content_alpha(v)
	if icon := field(v, "icon"); icon != nil {
		icon_tile_layout(u, icon, a)
	}
	main := clay.LayoutConfig{sizing = {grow(), fit()}, layoutDirection = .TopToBottom}
	if clay.UI()({layout = main}) {
		label_layout(u, v, a, st)
		for s in list(v, "subs") {
			sub_layout(u, s, a)
		}
	}
	if trail := str(v, "trail"); trail != "" {
		text_put(u, trail, SMALL, colour_get(u, "on-surface-variant", a))
	}
	item_ends_layout(u, v, a)
}

// label_layout: the row's label, after a status dot when it has one.
label_layout :: proc(u: ^Ui, v: iske.Value, a: f32, st: Text_Style) {
	if clay.UI()({layout = {sizing = {grow(), fit()}, childGap = dp16(u, 6), childAlignment = {y = .Center}}}) {
		for b in list(v, "badges") {
			if str(b, "kind") == "status" {
				dot_layout(u, 8, status_colour(u, str(b, "state")))
			}
		}
		text_put(u, str(v, "label"), st, colour_get(u, "on-surface", a))
	}
}

status_colour :: proc(u: ^Ui, state: string) -> clay.Color {
	switch state {
	case "busy":
		return colour_get(u, "primary")
	case "off":
		return colour_get(u, "warn")
	case "idle":
		return colour_get(u, "outline")
	case "none":
		return colour_get(u, "error")
	}
	return colour_get(u, "ok")
}

dot_layout :: proc(u: ^Ui, size: f32, c: clay.Color) {
	s := dp(u, size)
	if clay.UI()({layout = {sizing = {clay.SizingFixed(s), clay.SizingFixed(s)}}, backgroundColor = c, cornerRadius = clay.CornerRadiusAll(s / 2)}) {}
}

// sub_layout: a second line: plain words in BodyMedium, on-surface-variant;
// anything else is drawn as itself.
sub_layout :: proc(u: ^Ui, s: iske.Value, a: f32) {
	if str(s, "t") == "text" && iske.truthy(field(s, "sub")) {
		text_put(u, str(s, "text"), SUPPORT, colour_get(u, "on-surface-variant", a))
		return
	}
	node_layout(u, s, {})
}

// item_ends_layout: what sits at the row's end: mark, count badge, tool,
// chevron, toggle or radio.
item_ends_layout :: proc(u: ^Ui, v: iske.Value, a: f32) {
	if mark := field(v, "mark"); mark != nil {
		mark_layout(u, mark)
	}
	if tool := field(v, "tool"); tool != nil {
		icon_button_layout(u, tool, "on-surface-variant")
	}
	if iske.truthy(field(v, "chev")) {
		text_put(u, "chevron_right", CHEV, colour_get(u, "on-surface-variant", a))
	}
	if t := field(v, "toggle"); t != nil {
		toggle_layout(u, v, t, a)
	}
	if r := field(v, "radio"); r != nil {
		radio_layout(u, iske.truthy(field(r, "on")), a)
	}
}

// mark_layout: a count in an M3 large badge (16 high), or a small dot (6).
mark_layout :: proc(u: ^Ui, mark: iske.Value) {
	if iske.truthy(field(mark, "dot")) {
		dot_layout(u, 6, colour_get(u, "error"))
		return
	}
	layout := clay.LayoutConfig{sizing = {fit(dp(u, 16)), clay.SizingFixed(dp(u, 16))}, padding = pad(u, 4, 4, 0, 0), childAlignment = {.Center, .Center}}
	if clay.UI()({layout = layout, backgroundColor = colour_get(u, "primary"), cornerRadius = clay.CornerRadiusAll(dp(u, 8))}) {
		text_put(u, str(mark, "text"), {11, 16, 500, false}, colour_get(u, "on-primary"))
	}
}

// icon_tile_layout: a picture (an M3 avatar, 40 round; its letter until the
// host draws it), a named icon (24, on-surface-variant), or the first
// letter in a 24 tile (corners 6, secondary container).
icon_tile_layout :: proc(u: ^Ui, icon: iske.Value, a: f32) {
	if sym := str(icon, "sym"); sym != "" && field(icon, "img") == nil {
		text_put(u, sym, ICON, colour_get(u, "on-surface-variant", a))
		return
	}
	img := str(icon, "img")
	size: f32 = 40 if img != "" else 24
	s := clay.SizingFixed(dp(u, size))
	bg := colour_get(u, "secondary-container", a)
	r := clay.CornerRadiusAll(dp(u, size / 2 if img != "" else 6))
	if clay.UI()({layout = {sizing = {s, s}, childAlignment = {.Center, .Center}}, backgroundColor = bg, cornerRadius = r}) {
		st := Text_Style{14 if img != "" else 11, 16, 700, false}
		text_put(u, str(icon, "letter"), st, colour_get(u, "on-secondary-container", a))
		if img != "" {
			picture_add(u, img)
		}
	}
}

// picture_add: a box over its parent where the host draws a picture (its
// address in the draw's text).
picture_add :: proc(u: ^Ui, src: string) {
	append(&u.customs, Draw{kind = .Picture, text = src})
	data := rawptr(uintptr(len(u.customs)))
	float := clay.FloatingElementConfig{attachTo = .Parent, zIndex = u.z + 1}
	if clay.UI()({layout = {sizing = {clay.SizingPercent(1), clay.SizingPercent(1)}}, floating = float, custom = {customData = data}}) {}
}

// symbol_name: a symbol a layout writes (✕ ‹ ⋮ ...) as its Material Symbol.
symbol_name :: proc(label: string) -> (string, bool) {
	return iske.pair_find(iske.ICONS, label)
}

// icon_button_layout: M3 standard icon button: 48 target, 24 icon. Its
// colour is on-surface, on-surface-variant at a row's end and in the top
// bar after its first part (as the DOM wrapper).
icon_button_layout :: proc(u: ^Ui, v: iske.Value, role := "on-surface") {
	id := hit_add(u, str(v, "k"), on_get(v, "tap"), on_get(v, "hold"))
	s := clay.SizingFixed(dp(u, 48))
	a := content_alpha(v)
	if clay.UI(id)({layout = {sizing = {s, s}, childAlignment = {.Center, .Center}}}) {
		label := str(v, "label")
		if name, ok := symbol_name(label); ok {
			text_put(u, name, ICON, colour_get(u, role, a))
		} else {
			text_put(u, label, BODY, colour_get(u, role, a))
		}
	}
}

// button_layout: M3 filled tonal button: 40 high, full round, 24 side space,
// LabelLarge; 4 above and below for its 48 target.
button_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	id := hit_add(u, str(v, "k"), on_get(v, "tap"), on_get(v, "hold"))
	look := field(v, "look")
	bg := look_colour(u, look, "bg", "secondary-container")
	fg := look_colour(u, look, "fg", "on-secondary-container")
	a := content_alpha(v)
	fg[3] *= a
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, side(u, inset), side(u, inset), 4, 4)}}) {
		layout := clay.LayoutConfig{sizing = {fit(), clay.SizingFixed(dp(u, 40))}, padding = pad(u, 24, 24, 0, 0), childAlignment = {.Center, .Center}}
		if clay.UI(id)({layout = layout, backgroundColor = bg, cornerRadius = clay.CornerRadiusAll(dp(u, 20))}) {
			text_put(u, str(v, "label"), LABEL, fg)
		}
	}
}

// toggle_layout: M3 switch: track 52 x 32, handle 16 (off, outline) or 24
// (on, on-primary). A read-only switch draws at 55% as one part (the DOM
// wrapper's opacity), so its handle is solid: mixed with the row under it.
toggle_layout :: proc(u: ^Ui, row, t: iske.Value, alpha: f32) {
	on := iske.truthy(field(t, "on"))
	see := f32(0.55) if iske.truthy(field(t, "readOnly")) else 1
	a := alpha * see
	track := colour_get(u, "toggle-on" if on else "surface-container-highest", a)
	knob := colour_mix(colour_get(u, "on-primary" if on else "outline", alpha), u.under, see)
	k := strings.concatenate({str(row, "k"), "|sw"})
	id := hit_add(u, k, toggle_act(t, on))
	layout := clay.LayoutConfig{sizing = {clay.SizingFixed(dp(u, 52)), clay.SizingFixed(dp(u, 32))}, childAlignment = {.Left if !on else .Right, .Center}, padding = pad(u, 6 if !on else 2, 6 if !on else 2, 0, 0)}
	border := clay.BorderElementConfig{color = colour_get(u, "outline", a), width = clay.BorderOutside(dp16(u, 2))} if !on else {}
	if clay.UI(id)({layout = layout, backgroundColor = track, cornerRadius = clay.CornerRadiusAll(dp(u, 16)), border = border}) {
		dot_layout(u, 24 if on else 16, knob)
	}
}

// toggle_act: a switch's change with its new value, or its tap.
toggle_act :: proc(t: iske.Value, on: bool) -> iske.Value {
	if tap := field(t, "tap"); tap != nil {
		return tap
	}
	change, ok := field(t, "change").(iske.Obj)
	if !ok || iske.truthy(field(t, "readOnly")) {
		return nil
	}
	out := iske.obj_copy(change)
	iske.obj_set(&out, "value", !on)
	return out
}

// radio_layout: M3 radio: 20, 2 outline ring; on: primary ring and a 10 dot.
radio_layout :: proc(u: ^Ui, on: bool, a: f32) {
	s := clay.SizingFixed(dp(u, 20))
	ring := colour_get(u, "primary" if on else "outline", a)
	border := clay.BorderElementConfig{color = ring, width = clay.BorderOutside(dp16(u, 2))}
	if clay.UI()({layout = {sizing = {s, s}, childAlignment = {.Center, .Center}}, cornerRadius = clay.CornerRadiusAll(dp(u, 10)), border = border}) {
		if on {
			dot_layout(u, 10, ring)
		}
	}
}

// text_layout: a text line: BodyLarge, or its look's size and weight.
text_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	st := look_text(field(v, "look"), BODY)
	fg := look_colour(u, field(v, "look"), "fg", "on-surface")
	fg[3] *= content_alpha(v)
	id := hit_add(u, str(v, "k"), on_get(v, "tap"), on_get(v, "hold"))
	if clay.UI(id)({layout = {sizing = {grow(), fit()}, padding = pad(u, side(u, inset) + 2, side(u, inset) + 2, 2, 2)}}) {
		text_put(u, str(v, "text"), st, fg)
	}
}

// look_text: a look's font size, line height and weight over a base style.
look_text :: proc(look: iske.Value, base: Text_Style) -> Text_Style {
	st := base
	if font := field(look, "font"); font != nil {
		st.size = f32(iske.act_num(font, "size"))
		st.line = f32(iske.act_num(font, "line"))
	}
	if w := iske.act_num(look, "weight"); w != 0 {
		st.weight = int(w)
	}
	return st
}
