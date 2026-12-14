package iske_clay

import "core:strconv"
import "core:strings"
import clay "clay"
import iske "../../../impl/odin"

// Font ids: Clay carries a text's weight and kind in its font id.
FONT_ICON :: 9

style_from :: proc(c: clay.TextElementConfig) -> Text_Style {
	return {f32(c.fontSize), f32(c.lineHeight), int(c.fontId) * 100, c.fontId == FONT_ICON}
}

// text_config: a Text_Style and colour as Clay's text config.
text_config :: proc(st: Text_Style, color: clay.Color) -> clay.TextElementConfig {
	id := u16(FONT_ICON) if st.icon else u16(st.weight / 100)
	return {textColor = color, fontId = id, fontSize = u16(st.size), lineHeight = u16(st.line)}
}

draws_build :: proc(u: ^Ui, cmds: clay.ClayArray(clay.RenderCommand)) -> []Draw {
	out := make([dynamic]Draw, 0, int(cmds.length))
	for i in 0 ..< int(cmds.length) {
		c := cmds.internalArray[i]
		box := [4]f32{c.boundingBox.x, c.boundingBox.y, c.boundingBox.width, c.boundingBox.height}
		#partial switch c.commandType {
		case .Rectangle:
			r := c.renderData.rectangle
			append(&out, Draw{kind = .Rect, box = box, color = rgba_from(r.backgroundColor), radius = radius_from(r.cornerRadius)})
		case .Border:
			b := c.renderData.border
			append(&out, Draw{kind = .Border, box = box, color = rgba_from(b.color), radius = radius_from(b.cornerRadius), widths = widths_from(b.width)})
		case .Text:
			t := c.renderData.text
			s := strings.string_from_ptr(t.stringContents.chars, int(t.stringContents.length))
			st := style_from({fontId = t.fontId, fontSize = t.fontSize, lineHeight = t.lineHeight})
			append(&out, Draw{kind = .Text, box = box, color = rgba_from(t.textColor), text = s, style = st})
		case .Custom:
			d := u.customs[int(uintptr(c.renderData.custom.customData)) - 1]
			d.box = box
			append(&out, d)
		case .ScissorStart:
			append(&out, Draw{kind = .Clip_Start, box = box})
		case .ScissorEnd:
			append(&out, Draw{kind = .Clip_End})
		}
	}
	return out[:]
}

rgba_from :: proc(c: clay.Color) -> [4]u8 {
	return {u8(c[0]), u8(c[1]), u8(c[2]), u8(c[3])}
}

widths_from :: proc(w: clay.BorderWidth) -> [4]f32 {
	return {f32(w.left), f32(w.right), f32(w.top), f32(w.bottom)}
}

radius_from :: proc(r: clay.CornerRadius) -> [4]f32 {
	return {r.topLeft, r.topRight, r.bottomLeft, r.bottomRight}
}

// colour_get: a colour role (or #rrggbb[aa]) as a Clay colour in the mode.
colour_get :: proc(u: ^Ui, role: string, alpha: f32 = 1) -> clay.Color {
	hex := role
	if r, ok := u.app.sheet.roles[strings.trim_prefix(role, "%")]; ok {
		hex = r[1] if u.host.dark else r[0]
	}
	c := hex_parse(hex)
	c[3] *= alpha
	return c
}

// colour_mix: c over under at t (0..1), as one solid colour.
colour_mix :: proc(c, under: clay.Color, t: f32) -> clay.Color {
	out := c * t + under * (1 - t)
	out[3] = c[3]
	return out
}

// surface_get: the surface under the lines being laid out: the screen, a
// sheet or side drawer, or a dialog.
surface_get :: proc(u: ^Ui) -> clay.Color {
	switch u.pop {
	case .Drawer:
		return colour_get(u, "surface-container-low")
	case .Dialog:
		return colour_get(u, "surface-container-high")
	case .None:
	}
	return colour_get(u, "surface")
}

hex_parse :: proc(hex: string) -> clay.Color {
	if len(hex) != 7 && len(hex) != 9 || hex[0] != '#' {
		return {255, 0, 255, 255}
	}
	out := clay.Color{0, 0, 0, 255}
	for i in 0 ..< (len(hex) - 1) / 2 {
		v, _ := strconv.parse_int(hex[1 + i * 2:3 + i * 2], 16)
		out[i] = f32(v)
	}
	return out
}

// look_colour: a look's colour field (already resolved for the mode), or the
// fallback role.
look_colour :: proc(u: ^Ui, look: iske.Value, key: string, fallback: string) -> clay.Color {
	v, _ := iske.act_get(look, key)
	if s, ok := v.(string); ok && strings.has_prefix(s, "#") {
		return hex_parse(s)
	}
	return colour_get(u, fallback)
}
