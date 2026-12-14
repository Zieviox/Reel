package iske_clay

import "core:strings"
import clay "clay"
import iske "../../../impl/odin"

// Pop-ups (bottom sheets, side drawers, dialogs) over a scrim, banners and
// the toast.

SCRIM :: clay.Color{0, 0, 0, 82} // M3 scrim, 32%

pop_layout :: proc(u: ^Ui, p: iske.Value, i: int) {
	z := i16(10 + i * 2)
	scrim_layout(u, p, z)
	was := u.z
	u.z = z + 1
	defer u.z = was
	switch {
	case str(p, "t") == "panel":
		dialog_layout(u, p, z + 1)
	case str(p, "side") == "s" || str(p, "side") == "e":
		side_drawer_layout(u, p, z + 1)
	case:
		sheet_layout(u, p, z + 1)
	}
}

// scrim_layout: the dim layer under a pop-up; a tap on it closes the pop-up.
scrim_layout :: proc(u: ^Ui, p: iske.Value, z: i16) {
	id := hit_add(u, strings.concatenate({str(p, "k"), "|scrim"}), field(p, "close"))
	float := clay.FloatingElementConfig{attachTo = .Root, zIndex = z}
	if clay.UI(id)({layout = {sizing = {clay.SizingFixed(u.size.x), clay.SizingFixed(u.size.y)}}, floating = float, backgroundColor = SCRIM}) {}
}

// sheet_layout: M3 bottom sheet (SheetBottomTokens): surface container low,
// 28 top corners, a 32 x 4 drag handle with 22 above and below, at most 640
// wide, and at most the window less 56 high.
sheet_layout :: proc(u: ^Ui, p: iske.Value, z: i16) {
	float := clay.FloatingElementConfig{attachTo = .Root, zIndex = z, attachment = {.CenterBottom, .CenterBottom}}
	r := dp(u, 28)
	layout := clay.LayoutConfig{sizing = {clay.SizingFixed(min(u.size.x, dp(u, 640))), fit(0)}, padding = pad(u, 0, 0, 22, 0), childGap = dp16(u, 22), layoutDirection = .TopToBottom, childAlignment = {x = .Center}}
	layout.sizing.height.constraints.sizeMinMax.max = u.size.y - dp(u, 56)
	if clay.UI(clay.ID(str(p, "k")))({layout = layout, floating = float, backgroundColor = colour_get(u, "surface-container-low"), cornerRadius = {r, r, 0, 0}}) {
		if clay.UI()({layout = {sizing = {clay.SizingFixed(dp(u, 32)), clay.SizingFixed(dp(u, 4))}}, backgroundColor = colour_get(u, "on-surface-variant"), cornerRadius = clay.CornerRadiusAll(dp(u, 2))}) {}
		pop_body_layout(u, p, .Drawer)
	}
}

// pop_body_layout: the pop-up's bar (title and ✕) and its lines, scrolling,
// 8 above and 16 below them.
pop_body_layout :: proc(u: ^Ui, p: iske.Value, kind: Pop_Kind) {
	was := u.pop
	u.pop = kind
	defer u.pop = was
	if clay.UI()({layout = {sizing = {grow(), fit()}, layoutDirection = .TopToBottom}}) {
		if bar := field(p, "bar"); bar != nil {
			bar_layout(u, bar)
		}
		layout := clay.LayoutConfig{sizing = {grow(), fit()}, padding = pad(u, 0, 0, 8, 16), layoutDirection = .TopToBottom}
		k := strings.concatenate({str(p, "k"), "|body"})
		if clay.UI(clay.ID(k))({layout = layout, clip = {vertical = true, childOffset = clay.GetScrollOffset()}}) {
			column_layout(u, list(p, "kids"), true)
		}
	}
}

// side_drawer_layout: M3 modal navigation drawer: 360 wide (at most the
// window less 56), surface container low, 16 corners on its free side.
side_drawer_layout :: proc(u: ^Ui, p: iske.Value, z: i16) {
	start := str(p, "side") == "s"
	at := clay.FloatingAttachPointType.LeftTop if start else .RightTop
	float := clay.FloatingElementConfig{attachTo = .Root, zIndex = z, attachment = {at, at}}
	w := min(dp(u, 360), u.size.x - dp(u, 56))
	r := dp(u, 16)
	radius := clay.CornerRadius{0, r, 0, r} if start else {r, 0, r, 0}
	layout := clay.LayoutConfig{sizing = {clay.SizingFixed(w), clay.SizingFixed(u.size.y)}, layoutDirection = .TopToBottom}
	if clay.UI(clay.ID(str(p, "k")))({layout = layout, floating = float, backgroundColor = colour_get(u, "surface-container-low"), cornerRadius = radius}) {
		pop_body_layout(u, p, .Drawer)
	}
}

// dialog_layout: M3 dialog (DialogTokens): surface container high, 28
// corners, 95% of the window wide (280 to 560), 24 above and below; the
// title HeadlineSmall with 24 at the sides and 16 under it; lines 24 in.
dialog_layout :: proc(u: ^Ui, p: iske.Value, z: i16) {
	float := clay.FloatingElementConfig{attachTo = .Root, zIndex = z, attachment = {.CenterCenter, .CenterCenter}}
	w := clamp(u.size.x * 0.95, dp(u, 280), dp(u, 560))
	layout := clay.LayoutConfig{sizing = {clay.SizingFixed(w), fit()}, padding = pad(u, 0, 0, 24, 24), layoutDirection = .TopToBottom}
	layout.sizing.height.constraints.sizeMinMax.max = u.size.y - dp(u, 96)
	if clay.UI(clay.ID(str(p, "k")))({layout = layout, floating = float, backgroundColor = colour_get(u, "surface-container-high"), cornerRadius = clay.CornerRadiusAll(dp(u, 28))}) {
		if title := str(p, "title"); title != "" {
			if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 24, 24, 0, 16)}}) {
				text_put(u, title, {24, 32, 400, false}, colour_get(u, "on-surface"))
			}
		}
		was := u.pop
		u.pop = .Dialog
		dialog_focus(u, p)
		column_layout(u, list(p, "kids"), true)
		u.pop = was
	}
}

// dialog_focus: a dialog takes the focus when it opens (WAI-ARIA dialog
// pattern, as the DOM wrapper): its first text field.
dialog_focus :: proc(u: ^Ui, p: iske.Value) {
	k := str(p, "k")
	if u.dialog == k {
		return
	}
	delete(u.dialog, u.alloc)
	u.dialog = strings.clone(k, u.alloc)
	if f := field_first(list(p, "kids")); f != nil {
		focus_start(u, focus_act(f))
	}
}

// field_first: the first text field in the lines (depth first).
field_first :: proc(kids: iske.List) -> iske.Value {
	for kid in kids {
		if str(kid, "t") == "field" && str(kid, "input") != "range" && !iske.truthy(field(kid, "readOnly")) {
			return kid
		}
		if f := field_first(list(kid, "kids")); f != nil {
			return f
		}
	}
	return nil
}

// note_layout: M3 snackbar (toast): inverse surface, 4 corners, 48 high, 12
// from the edges, at most 600 wide; or a banner over the screen.
note_layout :: proc(u: ^Ui, n: iske.Value, toast: bool) {
	if !toast {
		banner_layout(u, n)
		return
	}
	float := clay.FloatingElementConfig{attachTo = .Root, zIndex = 40, attachment = {.CenterBottom, .CenterBottom}, offset = {0, -dp(u, 12)}}
	w := min(u.size.x - dp(u, 24), dp(u, 600))
	layout := clay.LayoutConfig{sizing = {clay.SizingFixed(w), fit(dp(u, 48))}, padding = pad(u, 16, 8, 0, 0), childAlignment = {y = .Center}}
	if clay.UI(clay.ID(str(n, "k")))({layout = layout, floating = float, backgroundColor = colour_get(u, "inverse-surface"), cornerRadius = clay.CornerRadiusAll(dp(u, 4))}) {
		if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 0, 0, 14, 14)}}) {
			text_put(u, str(n, "msg"), SUPPORT, colour_get(u, "inverse-on-surface"))
		}
		note_acts_layout(u, n, "inverse-primary")
	}
}

banner_layout :: proc(u: ^Ui, n: iske.Value) {
	layout := clay.LayoutConfig{sizing = {grow(), fit()}, padding = pad(u, 16, 8, 4, 4), childAlignment = {y = .Center}}
	line := clay.BorderElementConfig{color = colour_get(u, "outline-variant"), width = {bottom = 1}}
	if clay.UI(clay.ID(str(n, "k")))({layout = layout, backgroundColor = colour_get(u, "surface-container-high"), border = line}) {
		if clay.UI()({layout = {sizing = {grow(), fit()}, padding = pad(u, 0, 8, 12, 12)}}) {
			text_put(u, str(n, "msg"), {14, 20, 500, false}, colour_get(u, "on-surface"))
		}
		note_acts_layout(u, n, "primary")
	}
}

// note_acts_layout: a note's buttons: M3 text buttons, LabelLarge.
note_acts_layout :: proc(u: ^Ui, n: iske.Value, role: string) {
	for a in list(n, "acts") {
		id := hit_add(u, str(a, "k"), on_get(a, "tap"))
		if clay.UI(id)({layout = {sizing = {fit(), clay.SizingFixed(dp(u, 40))}, padding = pad(u, 12, 12, 0, 0), childAlignment = {y = .Center}}}) {
			text_put(u, str(a, "label"), LABEL, colour_get(u, role))
		}
	}
}
