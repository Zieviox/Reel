// Uishot: draws an Iske layout through Reel's ui package headless and saves
// a TGA. Used to check the Clay drawing against the DOM wrapper's.
// Run: odin run tools/uishot -- <case folder> <name> <style> <out.tga> <w dp> <h dp> <dp> [dark] [customs=a,b]
// The case folder holds <name>.layout, <name>.data.json and, if any,
// <name>.actions.json (run before the shot), as in Iske's test/cases.
// customs: custom elements (~name) to draw as grey boxes with their name.
package uishot

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import img "../../img"
import pf "../../platform"
import tx "../../text"
import ui "../../ui"

FONTS :: "assets/fonts"

case_read :: proc(dir, name, ext: string) -> string {
	path, _ := filepath.join({dir, fmt.tprintf("%s%s", name, ext)})
	return ui.file_read(path)
}

num :: proc(s: string) -> f32 {
	v, _ := strconv.parse_f32(s)
	return v
}

shot_run :: proc(args: []string, plat: ^pf.Platform, text: ^tx.Text) -> bool {
	dir, name := args[0], args[1]
	u: ui.Ui
	layout, data := case_read(dir, name, ".layout"), case_read(dir, name, ".data.json")
	customs := customs_get(args[7:])
	if !ui.ui_open(&u, plat, text, layout, ui.file_read(args[2]), data, FONTS, customs) {
		return false
	}
	defer ui.ui_close(&u)
	ui.ui_actions_run(&u, case_read(dir, name, ".actions.json"))
	u.dark = len(args) > 7 && args[7] == "dark"
	u.custom_draw, u.custom_data = box_draw, plat
	w, h, dp := num(args[4]), num(args[5]), num(args[6])
	seen := make([dynamic]ui.Seen)
	for i in 0 ..< 2 { // the second frame has the scroll sizes of the first
		clear(&seen)
		u.seen = &seen if i == 1 else nil
		pf.frame_begin(plat, {0, 0, 0, 1})
		ui.ui_frame(&u, w * dp, h * dp, dp, 0.016 * f32(i))
	}
	for warning in ui.ui_warnings_get(&u) {
		fmt.eprintln("warning:", warning)
	}
	texts_print(seen[:], dp)
	px, pw, ph := pf.pixels_read(plat, context.temp_allocator)
	return img.pixels_save(args[3], {px, pw, ph})
}

customs_get :: proc(args: []string) -> []string {
	for a in args {
		if strings.has_prefix(a, "customs=") {
			return strings.split(a[len("customs="):], ",")
		}
	}
	return {}
}

// box_draw: a custom element as a grey box (the app draws the real one).
box_draw :: proc(data: rawptr, c: ui.Custom) {
	if c.name != "" {
		pf.rect_fill((^pf.Platform)(data), c.box, {0.3, 0.3, 0.32, 1})
	}
}

// texts_print: each text drawn, one JSON object a line, in dp (checks).
texts_print :: proc(seen: []ui.Seen, dp: f32) {
	for t in seen {
		c := t.color
		fmt.printfln(`{{"text":%q,"x":%.1f,"y":%.1f,"w":%.1f,"h":%.1f,"size":%.1f,"weight":%d,"icon":%v,"color":"#%02x%02x%02x","alpha":%d}}`,
			t.text, t.box.x / dp, t.box.y / dp, t.box.w / dp, t.box.h / dp, t.size / dp, t.weight, t.icon, c[0], c[1], c[2], c[3])
	}
}

main :: proc() {
	args := os.args[1:]
	if len(args) < 7 {
		fmt.eprintln("Usage: uishot <case folder> <name> <style> <out.tga> <w dp> <h dp> <dp> [dark]")
		os.exit(1)
	}
	dp := num(args[6])
	plat, ok := pf.platform_open("uishot", int(num(args[4]) * dp), int(num(args[5]) * dp), headless = true)
	text: tx.Text
	text, ok = tx.text_open(pf.renderer_handle_get(&plat), font_paths())
	if !ok || !shot_run(args, &plat, &text) {
		fmt.eprintln("uishot failed")
		os.exit(1)
	}
	tx.text_close(&text)
	pf.platform_close(&plat)
}

font_paths :: proc() -> [tx.Face]string {
	return {.Body = FONTS + "/NotoSans.ttf", .Medium = FONTS + "/NotoSans-Medium.ttf", .Semibold = FONTS + "/NotoSans-SemiBold.ttf", .Icons = FONTS + "/MaterialSymbolsOutlined.ttf"}
}
