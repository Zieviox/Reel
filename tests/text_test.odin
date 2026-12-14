package tests

import "core:strings"
import "core:testing"
import core "../core"
import store "../store"

HAND_FILE :: `Reel 1 -- 1280x720 24fps folder @.
// made by hand
# Subtitles -- bar bg #00000099 name no
# Media
sky @pictures/sky.png
mira shut @pictures/mira shut.png
rain @sounds/rain.ogg
# Layers
Sky -- depth 0.3
Mira -- x 400 y 120 hidden
# Music
rain 0s -- gain 0.8
# Pan 3s — wait
## camera 0s x 0 zoom 1 -- ease-out
## Mira 1.5s @mira shut
## Mira 2s empty
## Old Man says 36f 2.5s "He said \"go\"."
## Ghost 1s x 4
## rain 1s -- length 2s
`

@(test)
text_hand_test :: proc(t: ^testing.T) {
	p, warnings, code := store.text_parse(HAND_FILE, context.temp_allocator)
	testing.expect_value(t, code, store.Error_Code.None)
	testing.expect_value(t, len(warnings), 1) // Ghost is no layer or media
	testing.expect_value(t, warnings[0].line, 18)
	testing.expect_value(t, p.subtitle_style.look, core.Subtitle_Look.Bar)
	testing.expect_value(t, p.subtitle_style.bg, core.Rgba{0, 0, 0, 0x99})
	testing.expect_value(t, p.subtitle_style.name, false)
	testing.expect_value(t, len(p.media), 3)
	testing.expect_value(t, p.media[2].kind, core.File_Kind.Sound)
	testing.expect(t, p.layers[1].hidden && p.layers[1].x == 400 && p.layers[0].depth == 0.3, "layer values")
	testing.expect(t, len(p.cuts) == 1 && p.cuts[0].wait && p.cuts[0].length == 72, "cut")
	testing.expect_value(t, len(p.keys), 2)
	testing.expect_value(t, p.keys[0].ease, core.Ease.Ease_Out)
	testing.expect(t, p.swaps[0].image == p.media[1].id && p.swaps[1].image == core.EMPTY, "swaps")
	s := p.subtitles[0]
	testing.expect(t, s.speaker == "Old Man" && s.rel_in == 36 && s.rel_out == 60, "subtitle times")
	testing.expect_value(t, s.text, `He said "go".`)
	testing.expect(t, len(p.sounds) == 2 && p.sounds[0].cut == 0 && p.sounds[1].length == 48, "sounds")
	out := store.text_build(&p)
	testing.expect(t, strings.contains(out, "// made by hand"), "comments stay")
	testing.expect(t, strings.contains(out, "## Ghost 1s x 4"), "unknown lines stay")
	testing.expect(t, strings.contains(out, `## Old Man says 1.5s 2.5s "He said \"go\"."`), "subtitle written back")
}
