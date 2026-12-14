package iske_clay

import "core:math"
import "core:strings"
import clay "clay"
import iske "../../../impl/odin"

// The M3 numbers below are the DOM wrapper's (wrappers/js/dom/iske.css, from
// the Compose token files): lengths in dp, text in sp.

BODY :: Text_Style{16, 24, 400, false} // BodyLarge
LABEL :: Text_Style{14, 20, 500, false} // LabelLarge
SUPPORT :: Text_Style{14, 20, 400, false} // BodyMedium
SMALL :: Text_Style{12, 16, 400, false} // BodySmall
ICON :: Text_Style{24, 24, 400, true}
CHEV :: Text_Style{18, 18, 400, true} // chevrons and small icons

// Seg: where a row sits in an M3 segmented list (grouped lists).
Seg :: struct {
	on:          bool,
	first, last: bool,
}

dp :: proc(u: ^Ui, x: f32) -> f32 {
	return x * u.scale
}

dp16 :: proc(u: ^Ui, x: f32) -> u16 {
	return u16(x * u.scale + 0.5)
}

pad :: proc(u: ^Ui, left, right, top, bottom: f32) -> clay.Padding {
	return {dp16(u, left), dp16(u, right), dp16(u, top), dp16(u, bottom)}
}

// sp: a text style in px for the app's text size.
sp :: proc(u: ^Ui, st: Text_Style) -> Text_Style {
	out := st
	scale := u.scale if st.icon else u.text
	out.size, out.line = st.size * scale, st.line * scale
	return out
}

text_put :: proc(u: ^Ui, s: string, st: Text_Style, color: clay.Color) {
	clay.TextDynamic(s, text_config(sp(u, st), color))
}

grow :: proc(min: f32 = 0) -> clay.SizingAxis {
	return clay.SizingGrow({min = min})
}

fit :: proc(min: f32 = 0) -> clay.SizingAxis {
	return clay.SizingFit({min = min})
}

// hit_add: the element id for a node key; a tap or hold on it sends the
// node's actions.
hit_add :: proc(u: ^Ui, k: string, tap: iske.Value, hold: iske.Value = nil) -> clay.ElementId {
	id := clay.ID(k)
	if tap != nil || hold != nil {
		u.hits[id.id] = Hit{k = k, tap = tap, hold = hold}
	}
	return id
}

field :: proc(v: iske.Value, key: string) -> iske.Value {
	x, _ := iske.act_get(v, key)
	return x
}

str :: proc(v: iske.Value, key: string) -> string {
	return iske.act_str(v, key)
}

list :: proc(v: iske.Value, key: string) -> iske.List {
	l, _ := field(v, key).(iske.List)
	return l
}

on_get :: proc(v: iske.Value, key: string) -> iske.Value {
	return field(field(v, "on"), key)
}

// app_layout: the root: top bar, screen, banners, pop-ups and the toast.
app_layout :: proc(u: ^Ui, root: iske.Value) {
	bg := colour_get(u, "surface")
	if clay.UI(clay.ID("app"))({layout = {sizing = {grow(), grow()}, layoutDirection = .TopToBottom}, backgroundColor = bg}) {
		full := field(root, "full") // a full-screen field covers the page
		if top := field(root, "top"); top != nil && full == nil {
			bar_layout(u, top)
		}
		for b in list(root, "banners") {
			note_layout(u, b, false)
		}
		if full == nil {
			screen_layout(u, field(root, "screen"))
		}
		pops := list(root, "pops")
		if !panel_in(pops) { // a dialog that opens again takes the focus again
			delete(u.dialog, u.alloc)
			u.dialog = ""
		}
		for p, i in pops {
			pop_layout(u, p, i)
		}
		if full != nil {
			full_layout(u, full)
		}
		if t := field(root, "toast"); t != nil {
			note_layout(u, t, true)
		}
	}
}

panel_in :: proc(pops: iske.List) -> bool {
	for p in pops {
		if str(p, "t") == "panel" {
			return true
		}
	}
	return false
}

// bar_layout: M3 top app bar, 64 high, 4 side space.
bar_layout :: proc(u: ^Ui, bar: iske.Value) {
	decl := clay.ElementDeclaration {
		layout = {sizing = {grow(), fit(dp(u, 64))}, padding = pad(u, 4, 4, 0, 0), childAlignment = {y = .Center}},
	}
	if clay.UI()(decl) {
		row := field(bar, "row")
		if str(row, "t") != "split" {
			node_layout(u, row, {})
			return
		}
		for cell, i in list(row, "cells") {
			bar_cell_layout(u, cell, i == 0)
		}
	}
}

// bar_cell_layout: a part of the bar; its text is the title (weight 600, 12
// in from the bar's start when it comes first).
bar_cell_layout :: proc(u: ^Ui, cell: iske.Value, first: bool) {
	fill := iske.truthy(field(cell, "fill"))
	node := field(cell, "node")
	if clay.UI()({layout = {sizing = {grow() if fill else fit(), fit()}, childAlignment = {y = .Center}}}) {
		if str(node, "variant") == "icon" {
			icon_button_layout(u, node, "on-surface" if first else "on-surface-variant")
			return
		}
		if str(node, "t") != "text" {
			node_layout(u, node, {})
			return
		}
		st := look_text(field(node, "look"), BODY)
		st.weight = 600
		if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 12 if first else 2, 2, 2, 2)}}) {
			text_put(u, str(node, "text"), st, colour_get(u, "on-surface"))
		}
	}
}

// screen_layout: the page: scrolls down, 8 above (none over tabs) and 16
// below its lines.
screen_layout :: proc(u: ^Ui, screen: iske.Value) {
	kids := list(screen, "kids")
	top: f32 = 8
	if len(kids) > 0 && str(kids[0], "t") == "tabs" && str(kids[0], "variant") != "chips" {
		top = 0
	}
	// The scroll offset belongs to the open element: open it first.
	layout := clay.LayoutConfig{sizing = {grow(), grow()}, padding = pad(u, 0, 0, top, 16), layoutDirection = .TopToBottom}
	if clay.UI(clay.ID(str(screen, "k")))({layout = layout, clip = {vertical = true, childOffset = clay.GetScrollOffset()}}) {
		if iske.truthy(field(screen, "busy")) {
			busy_layout(u)
		}
		column_layout(u, kids, true)
	}
}

// busy_layout: M3 linear progress indicator, indeterminate, over the
// page's top (LinearProgressIndicatorTokens: track 4, secondary container;
// a primary part 40% wide crossing it every 1.75 s).
busy_layout :: proc(u: ^Ui) {
	float := clay.FloatingElementConfig{attachTo = .Parent, attachment = {.LeftTop, .LeftTop}, zIndex = u.z + 4}
	h := clay.SizingFixed(dp(u, 4))
	w := u.size.x
	if clay.UI()({layout = {sizing = {clay.SizingFixed(w), h}}, floating = float, backgroundColor = colour_get(u, "secondary-container"), clip = {horizontal = true}}) {
		t := f32(math.mod(u.clock, 1.75) / 1.75)
		x := (-1 + 3.5 * ease_standard(t)) * 0.4 * w
		bar := clay.FloatingElementConfig{attachTo = .Parent, offset = {x, 0}, zIndex = u.z + 4}
		if clay.UI()({layout = {sizing = {clay.SizingFixed(0.4 * w), h}}, floating = bar, backgroundColor = colour_get(u, "primary")}) {}
	}
}

// ease_standard: cubic-bezier(.4, 0, .2, 1), solved for x by bisection.
ease_standard :: proc(x: f32) -> f32 {
	lo, hi: f32 = 0, 1
	for _ in 0 ..< 20 {
		m := (lo + hi) / 2
		if bezier(m, 0.4, 0.2) < x {
			lo = m
		} else {
			hi = m
		}
	}
	return bezier((lo + hi) / 2, 0, 1)
}

bezier :: proc(t, p1, p2: f32) -> f32 {
	s := 1 - t
	return 3 * s * s * t * p1 + 3 * s * t * t * p2 + t * t * t
}

// full_layout: a text field full screen (M3 full-screen dialog): a page
// over everything, ‹ and the field's label on top, the box filling the rest
// (the screen's 8 and 16, and the box's own 8 and 16 around it).
full_layout :: proc(u: ^Ui, f: iske.Value) {
	float := clay.FloatingElementConfig{attachTo = .Root, zIndex = 30}
	was := u.z
	u.z = 30
	defer u.z = was
	layout := clay.LayoutConfig{sizing = {clay.SizingFixed(u.size.x), clay.SizingFixed(u.size.y)}, layoutDirection = .TopToBottom}
	if clay.UI()({layout = layout, floating = float, backgroundColor = colour_get(u, "surface")}) {
		if clay.UI()({layout = {sizing = {grow(), fit(dp(u, 64))}, padding = pad(u, 4, 4, 0, 0), childAlignment = {y = .Center}}}) {
			back := iske.obj("t", "row", "k", strings.concatenate({str(f, "k"), "|back"}), "label", "‹", "on", iske.obj("tap", field(f, "close")))
			icon_button_layout(u, back)
			cell := iske.obj("fill", true, "node", iske.obj("t", "text", "text", str(f, "title")))
			bar_cell_layout(u, cell, false)
		}
		if clay.UI()({layout = {sizing = {grow(), grow()}, padding = pad(u, 16, 16, 16, 32), layoutDirection = .TopToBottom}}) {
			field_layout(u, field(f, "field"), false)
		}
	}
}

// column_layout: lines one under the other. In grouped lists, rows next to
// each other form one M3 segmented list.
column_layout :: proc(u: ^Ui, kids: iske.List, inset: bool) {
	grouped := u.app.sizing.grouped && inset && !u.in_row && u.pop == .None
	for kid, i in kids {
		seg := Seg{grouped && seg_is(kid), false, false}
		if seg.on {
			seg.first = i == 0 || !seg_is(kids[i - 1])
			seg.last = i == len(kids) - 1 || !seg_is(kids[i + 1])
		}
		node_layout(u, kid, seg, inset)
	}
}

// seg_is: a plain row (not a button) takes part in a segmented list.
seg_is :: proc(v: iske.Value) -> bool {
	return str(v, "t") == "row" && field(v, "variant") == nil
}

node_layout :: proc(u: ^Ui, v: iske.Value, seg: Seg, inset := false) {
	switch str(v, "t") {
	case "row":
		row_layout(u, v, seg, inset)
	case "text":
		text_layout(u, v, inset)
	case "field":
		field_layout(u, v, inset)
	case "group":
		group_layout(u, v, inset)
	case "expand":
		expand_layout(u, v, inset)
	case "split":
		split_layout(u, v, inset)
	case "list":
		list_layout(u, v, inset)
	case "tabs":
		tabs_layout(u, v, inset)
	case "chips":
		chips_layout(u, v, inset)
	case "dropdown":
		dropdown_layout(u, v, inset)
	case "custom":
		custom_layout(u, v, inset)
	case "divider":
		divider_layout(u, inset)
	}
}

// side: the side space of lines on a screen: 16, 24 in a dialog (none
// inside a part).
side :: proc(u: ^Ui, inset: bool) -> f32 {
	if !inset {
		return 0
	}
	return 24 if u.pop == .Dialog else 16
}
