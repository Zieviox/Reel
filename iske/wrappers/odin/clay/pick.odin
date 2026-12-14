package iske_clay

import clay "clay"
import iske "../../../impl/odin"

// Tabs, chips and dropdowns.

// tabs_layout: M3 primary tabs: 48 high, LabelLarge, on-surface-variant
// (primary when on, with a 3 dp indicator); a 1 dp outline-variant line under
// them. Pick-one chips ("C -- c") draw as chips.
tabs_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	if str(v, "variant") == "chips" {
		chips_row_layout(u, v, list(v, "items"), true, inset)
	} else {
		tab_bar_layout(u, v)
	}
	column_layout(u, list(v, "body"), inset)
}

// tab_bar_layout: the tabs share the width; the bar's own buttons sit at
// its end; 8 under the line.
tab_bar_layout :: proc(u: ^Ui, v: iske.Value) {
	line := clay.BorderElementConfig{color = colour_get(u, "outline-variant"), width = {bottom = dp16(u, 1)}}
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 0, 0, 0, 8)}}) {
		if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 0, 0, 0, 1), childAlignment = {y = .Center}}, border = line}) {
			for item in list(v, "items") {
				tab_layout(u, item)
			}
			for e in list(v, "end") {
				node_layout(u, e, {})
			}
		}
	}
}

// tab_layout: one tab: 48 high, 16 inside; a status dot (8, 6 after it),
// the label, its own buttons 4 after; the indicator under the label only
// (3 high, 14 under the label, top corners 3).
tab_layout :: proc(u: ^Ui, item: iske.Value) {
	on := iske.truthy(field(item, "on"))
	fg := colour_get(u, "primary" if on else "on-surface-variant")
	id := hit_add(u, str(item, "k"), field(item, "act"))
	layout := clay.LayoutConfig{sizing = {grow(), clay.SizingFixed(dp(u, 48))}, padding = pad(u, 16, 16, 0, 0), childGap = dp16(u, 4), childAlignment = {.Center, .Center}}
	if clay.UI(id)({layout = layout}) {
		for b in list(item, "badges") {
			if str(b, "kind") == "status" {
				if clay.UI()({layout = {padding = pad(u, 0, 2, 0, 0)}}) {
					dot_layout(u, 8, status_colour(u, str(b, "state")))
				}
			}
		}
		tab_label_layout(u, str(item, "label"), fg, on)
		for p in list(item, "parts") {
			tab_part_layout(u, p)
		}
	}
}

// tab_label_layout: the label, with the indicator under it when on.
tab_label_layout :: proc(u: ^Ui, label: string, fg: clay.Color, on: bool) {
	if clay.UI()({layout = {sizing = {fit(), fit()}, layoutDirection = .TopToBottom}}) {
		text_put(u, label, LABEL, fg)
		if on {
			r := dp(u, 3)
			float := clay.FloatingElementConfig{attachTo = .Parent, attachment = {.LeftTop, .LeftBottom}, offset = {0, dp(u, 11)}, zIndex = u.z + 1}
			if clay.UI()({layout = {sizing = {clay.SizingPercent(1), clay.SizingFixed(r)}}, floating = float, backgroundColor = fg, cornerRadius = {r, r, 0, 0}}) {}
		}
	}
}

// tab_part_layout: a tab's own button (✕): 24, its icon 18, on-surface-variant.
tab_part_layout :: proc(u: ^Ui, p: iske.Value) {
	id := hit_add(u, str(p, "k"), on_get(p, "tap"), on_get(p, "hold"))
	s := clay.SizingFixed(dp(u, 24))
	if clay.UI(id)({layout = {sizing = {s, s}, childAlignment = {.Center, .Center}}}) {
		name, ok := symbol_name(str(p, "label"))
		text_put(u, name if ok else str(p, "label"), {18, 18, 400, true}, colour_get(u, "on-surface-variant"))
	}
}

chips_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	cap_layout(u, str(v, "cap"), inset)
	chips_row_layout(u, v, list(v, "items"), false, inset)
}

// chips_row_layout: M3 filter chips in a row that scrolls across, 8 apart,
// 16 above and below (the 48 targets of 32 high chips; DOM wrapper: 8
// margin and 8 padding).
chips_row_layout :: proc(u: ^Ui, v: iske.Value, items: iske.List, pick: bool, inset: bool) {
	layout := clay.LayoutConfig{sizing = {grow(), fit()}, childGap = dp16(u, 8), padding = pad(u, side(u, inset), side(u, inset), 16, 16)}
	k := str(v, "k")
	if clay.UI(clay.ID(k, 1))({layout = layout, clip = {horizontal = true, childOffset = clay.GetScrollOffset()}}) {
		for item in items {
			chip_layout(u, item)
		}
	}
}

// chip_layout: M3 filter chip: 32 high, 8 corners, 16 side space,
// LabelLarge; off: 1 dp outline-variant; on: secondary container and ✓.
chip_layout :: proc(u: ^Ui, item: iske.Value) {
	on := iske.truthy(field(item, "on"))
	id := hit_add(u, str(item, "k"), field(item, "act"))
	bg := colour_get(u, "secondary-container") if on else clay.Color{}
	fg := colour_get(u, "on-secondary-container" if on else "on-surface-variant")
	border := clay.BorderElementConfig{} if on else {color = colour_get(u, "outline-variant"), width = clay.BorderOutside(dp16(u, 1))}
	layout := clay.LayoutConfig{sizing = {fit(), clay.SizingFixed(dp(u, 32))}, padding = pad(u, 8 if on else 16, 16, 0, 0), childGap = dp16(u, 8), childAlignment = {y = .Center}}
	if clay.UI(id)({layout = layout, backgroundColor = bg, cornerRadius = clay.CornerRadiusAll(dp(u, 8)), border = border}) {
		if on {
			text_put(u, "check", {18, 18, 400, true}, fg)
		}
		text_put(u, str(item, "label"), LABEL, fg)
	}
}

// dropdown_layout: a list item (as the DOM wrapper): the value, the
// caption under it (BodyMedium, on-surface-variant), ▾ (18) at the end; on
// a surface container, corners 16. Open, the menu hangs under it.
dropdown_layout :: proc(u: ^Ui, v: iske.Value, inset: bool) {
	open := iske.truthy(field(v, "open"))
	id := hit_add(u, str(v, "k"), field(v, "toggle"))
	s := side(u, inset)
	if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, s, s, 0, 0)}}) {
		h: f32 = 72 if str(v, "cap") != "" else 56
		layout := clay.LayoutConfig{sizing = {grow(), fit(dp(u, h))}, padding = pad(u, 16, 16, 10, 10), childGap = dp16(u, 16), childAlignment = {y = .Center}}
		if clay.UI(id)({layout = layout, backgroundColor = colour_get(u, "surface-container"), cornerRadius = clay.CornerRadiusAll(dp(u, 16))}) {
			if clay.UI()({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom}}) {
				text_put(u, str(v, "value"), BODY, colour_get(u, "on-surface"))
				if cap := str(v, "cap"); cap != "" {
					text_put(u, cap, SUPPORT, colour_get(u, "on-surface-variant"))
				}
			}
			text_put(u, "arrow_drop_up" if open else "arrow_drop_down", CHEV, colour_get(u, "on-surface-variant"))
			if open {
				menu_layout(u, v)
			}
		}
	}
	column_layout(u, list(v, "body"), inset)
}

// menu_layout: M3 menu (MenuTokens): as wide as its field, 2 under it,
// surface container, corners 4, 8 above and below the items.
menu_layout :: proc(u: ^Ui, v: iske.Value) {
	float := clay.FloatingElementConfig{attachTo = .Parent, attachment = {.LeftTop, .LeftBottom}, zIndex = u.z + 5, offset = {0, dp(u, 2)}}
	layout := clay.LayoutConfig{sizing = {clay.SizingPercent(1), fit()}, padding = pad(u, 0, 0, 8, 8), layoutDirection = .TopToBottom}
	if clay.UI()({layout = layout, floating = float, backgroundColor = colour_get(u, "surface-container"), cornerRadius = clay.CornerRadiusAll(dp(u, 4))}) {
		for c in list(v, "choices") {
			menu_item_layout(u, c)
		}
		if acts := list(v, "actions"); len(acts) > 0 {
			divider_layout(u, false)
			for a in acts {
				menu_item_layout(u, a)
			}
		}
	}
}

menu_item_layout :: proc(u: ^Ui, c: iske.Value) {
	on := iske.truthy(field(c, "on"))
	act := field(c, "act")
	if act == nil {
		act = on_get(c, "tap")
	}
	id := hit_add(u, str(c, "k"), act)
	bg := colour_get(u, "secondary-container") if on else clay.Color{}
	if clay.UI(id)({layout = {sizing = {grow(), fit(dp(u, 48))}, padding = pad(u, 12, 12, 0, 0), childAlignment = {y = .Center}}, backgroundColor = bg}) {
		text_put(u, str(c, "label"), LABEL, colour_get(u, "on-secondary-container" if on else "on-surface"))
	}
}
