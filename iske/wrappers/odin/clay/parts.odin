package iske_clay

import "core:fmt"
import clay "clay"
import iske "../../../impl/odin"

// Groups, folds, splits, lists, tabs, chips, dropdowns, fields, custom
// elements and dividers.

// cap_layout: a caption: TitleSmall (14/20, 500) in on-surface-variant, 16
// above and 4 below (M3 list subheader; NavigationDrawerTokens HeadlineColor).
cap_layout :: proc(u: ^Ui, cap: string, inset: bool) {
	if cap == "" {
		return
	}
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, side(u, inset), side(u, inset), 16, 4)}}) {
		text_put(u, cap, LABEL, colour_get(u, "on-surface-variant"))
	}
}

group_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	if clay.UI()({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom}}) {
		cap_layout(u, str(v, "cap"), inset)
		column_layout(u, list(v, "kids"), inset)
	}
}

// expand_layout: M3 expandable list item: its header row folds its rows.
expand_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	if clay.UI()({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom}}) {
		head_layout(u, v, str(v, "label"), iske.truthy(field(v, "open")), field(v, "toggle"), list(v, "tools"), inset)
		column_layout(u, list(v, "kids"), inset)
	}
}

// head_layout: a fold's header: an M3 list subheader across the whole
// width (no container): 8 above, at least 48 high, 10 16 inside, 16 apart;
// the label TitleSmall in on-surface-variant, its tools, then ⌃ or ⌄ (18).
head_layout :: proc(u: ^Ui, v: iske.Value, label: string, open: bool, toggle: iske.Value, tools: iske.List, inset: bool) {
	k := fmt.aprintf("%s|head", str(v, "k"))
	id := hit_add(u, k, toggle)
	layout := clay.LayoutConfig {
		sizing = {grow(), fit(dp(u, 48))},
		padding = pad(u, 16, 16, 10, 10),
		childGap = dp16(u, 16),
		childAlignment = {y = .Center},
	}
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 0, 0, 8, 0)}}) {
		if clay.UI(id)({layout = layout}) {
			if clay.UI()({layout = {sizing = {grow(), fit()}}}) {
				text_put(u, label, LABEL, colour_get(u, "on-surface-variant"))
			}
			for t in tools {
				node_layout(u, t, {})
			}
			text_put(u, "expand_less" if open else "expand_more", CHEV, colour_get(u, "on-surface-variant"))
		}
	}
}

// split_layout: "A | B" side by side, 8 apart, 4 above and below on a
// screen; filling parts share the rest. In a dialog, a split of buttons
// only is the dialog's actions.
split_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	if u.pop == .Dialog && buttons_only(list(v, "cells")) {
		actions_layout(u, list(v, "cells"))
		return
	}
	b: f32 = 4 if inset else 0
	layout := clay.LayoutConfig {
		sizing = {grow(), fit()},
		padding = pad(u, side(u, inset), side(u, inset), b, b),
		childGap = dp16(u, 8),
		childAlignment = {y = .Center},
	}
	if clay.UI()({layout = layout}) {
		for cell in list(v, "cells") {
			fill := iske.truthy(field(cell, "fill"))
			if clay.UI()({layout = {sizing = {grow() if fill else fit(), fit()}, layoutDirection = .TopToBottom, childAlignment = {y = .Center}}}) {
				node_layout(u, field(cell, "node"), {})
			}
		}
	}
}

buttons_only :: proc(cells: iske.List) -> bool {
	for cell in cells {
		node := field(cell, "node")
		if str(node, "t") != "row" || field(node, "toggle") != nil {
			return false
		}
	}
	return len(cells) > 0
}

// actions_layout: M3 dialog actions (DialogTokens): text buttons at the
// end, 8 apart, 24 under the lines, 16 from the sides; primary, 48 high,
// 12 inside (BodyLarge 500, as the DOM wrapper).
actions_layout :: proc(u: ^Ui, cells: iske.List) {
	layout := clay.LayoutConfig{sizing = {grow(), fit()}, padding = pad(u, 16, 16, 28, 4), childGap = dp16(u, 8), childAlignment = {x = .Right, y = .Center}}
	if clay.UI()({layout = layout}) {
		for cell in cells {
			node := field(cell, "node")
			id := hit_add(u, str(node, "k"), on_get(node, "tap"), on_get(node, "hold"))
			if clay.UI(id)({layout = {sizing = {fit(), fit(dp(u, 48))}, padding = pad(u, 12, 12, 10, 10), childAlignment = {y = .Center}}}) {
				text_put(u, str(node, "label"), {16, 24, 500, false}, colour_get(u, "primary"))
			}
		}
	}
}

// list_layout: a caption and the rows: down (a segmented list), or cards
// across ("-- sh") or in a grid ("-- shv", "-- svh").
list_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	if head := field(v, "head"); head != nil {
		head_layout(u, v, str(head, "label"), iske.truthy(field(head, "open")), field(head, "toggle"), list(head, "tools"), inset)
	} else {
		cap_layout(u, str(v, "cap"), inset)
	}
	rows := list(v, "rows")
	switch str(v, "flow") {
	case "across":
		across_layout(u, v, rows, inset)
	case "grid", "grid down":
		grid_layout(u, rows, str(v, "flow") == "grid down", inset)
	case:
		if clay.UI(clay.ID(str(v, "k")))({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom}}) {
			for r, i in rows {
				list_row_layout(u, r, list_seg(u, len(rows), i, inset), inset)
			}
		}
	}
}

// across_layout: cards 160 wide, 8 apart, scrolling across; 4 under them.
across_layout :: proc(u: ^Ui, v: iske.Value, rows: iske.List, inset: bool) {
	s := side(u, inset)
	layout := clay.LayoutConfig{sizing = {grow(), fit()}, childGap = dp16(u, 8), padding = pad(u, s, s, 0, 4)}
	if clay.UI(clay.ID(str(v, "k")))({layout = layout, clip = {horizontal = true, childOffset = clay.GetScrollOffset()}}) {
		for r in rows {
			card_layout(u, r, clay.SizingFixed(dp(u, 160)))
		}
	}
}

// grid_layout: cards in columns of at least 160, 8 apart (CSS grid
// auto-fill, or columns when filled down first).
grid_layout :: proc(u: ^Ui, rows: iske.List, down: bool, inset: bool) {
	s := side(u, inset)
	width := u.size.x - 2 * dp(u, s)
	n := max(1, int((width + dp(u, 8)) / dp(u, 168)))
	per := (len(rows) + n - 1) / n if down else 1
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, s, s, 0, 0), childGap = dp16(u, 8), layoutDirection = .LeftToRight if down else .TopToBottom}}) {
		for start := 0; start < len(rows); start += per if down else n {
			stop := min(start + (per if down else n), len(rows))
			grid_line_layout(u, rows[start:stop], down, n)
		}
	}
}

// grid_line_layout: one line of a grid (a row across, or a column down).
grid_line_layout :: proc(u: ^Ui, rows: []iske.Value, down: bool, n: int) {
	layout := clay.LayoutConfig{sizing = {grow(), fit()}, childGap = dp16(u, 8), layoutDirection = .TopToBottom if down else .LeftToRight}
	if down {
		layout.padding = pad(u, 0, 0, 0, 8)
	}
	if clay.UI()({layout = layout}) {
		for r in rows {
			card_layout(u, r, grow())
		}
		for _ in len(rows) ..< (0 if down else n) {
			if clay.UI()({layout = {sizing = {grow(), fit()}}}) {}
		}
	}
}

// card_layout: a row as an M3 filled card (CardTokens): surface container
// highest, corners 12, 16 inside, its parts down, 8 apart.
card_layout :: proc(u: ^Ui, r: iske.Value, w: clay.SizingAxis) {
	kids := list(r, "kids")
	if len(kids) == 0 {
		return
	}
	v := kids[0]
	id := hit_add(u, str(v, "k"), on_get(v, "tap"), on_get(v, "hold"))
	layout := clay.LayoutConfig{sizing = {w, fit()}, padding = pad(u, 16, 16, 16, 16), childGap = dp16(u, 8), layoutDirection = .TopToBottom}
	if clay.UI(id)({layout = layout, backgroundColor = colour_get(u, "surface-container-highest"), cornerRadius = clay.CornerRadiusAll(dp(u, 12))}) {
		item_parts_layout(u, v, BODY)
	}
}

list_seg :: proc(u: ^Ui, n, i: int, on: bool) -> Seg {
	return {on && u.app.sizing.grouped, i == 0, i == n - 1}
}

// list_row_layout: one row of a list. A row of one plain row is that row; a
// row of more lines is a segment holding them.
list_row_layout :: proc(u: ^Ui, r: iske.Value, seg: Seg, inset: bool) {
	kids := list(r, "kids")
	if len(kids) == 1 && seg_is(kids[0]) {
		node_layout(u, kids[0], seg, inset)
		return
	}
	bg, radius := item_shape(u, nil, seg)
	gap := 2 if seg.on && !seg.first else 0
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, side(u, inset), side(u, inset), f32(gap), 0)}}) {
		if clay.UI(clay.ID(str(r, "k")))({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom}, backgroundColor = bg, cornerRadius = radius}) {
			// Inside a row, texts and fields keep their 16 at the sides;
			// rows are flat (no container, no side space).
			was := u.in_row
			u.in_row = true
			column_layout(u, kids, true)
			u.in_row = was
		}
	}
}

divider_layout :: proc(u: ^Ui, inset: bool) {
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, side(u, inset), side(u, inset), 8, 8)}}) {
		if clay.UI()({layout = {sizing = {grow(), clay.SizingFixed(dp(u, 1))}}, backgroundColor = colour_get(u, "outline-variant")}) {}
	}
}

// custom_layout: a custom element (~name): a box the host draws, when the
// host knows the name; else its lines as the fallback.
custom_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	name := str(v, "name")
	if !custom_known(u, name) {
		custom_fallback_layout(u, v, inset)
		return
	}
	k := str(v, "k")
	append(&u.customs, Draw{kind = .Custom, text = name, key = k})
	id := clay.ID(k)
	u.hits[id.id] = Hit{k, on_get(v, "tap"), on_get(v, "hold"), name}
	data := rawptr(uintptr(len(u.customs)))
	if clay.UI(id)({layout = {sizing = {grow(), grow()}}, custom = {customData = data}}) {}
}

// custom_fallback_layout: a custom element the host does not draw: its
// lines, else its label.
custom_fallback_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	kids := list(v, "kids")
	if clay.UI()({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom}}) {
		if len(kids) > 0 {
			column_layout(u, kids, inset)
		} else {
			text_put(u, str(v, "label"), BODY, colour_get(u, "on-surface"))
		}
	}
}

custom_known :: proc(u: ^Ui, name: string) -> bool {
	for n in u.host.customs {
		if n == name {
			return true
		}
	}
	return false
}
