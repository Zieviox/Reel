// Bench: frame_build cost on a big project (no fixed limits in Reel).
// Run: odin run tools/bench -o:speed
package bench

import "core:fmt"
import "core:time"
import core "../../core"

LAYERS :: 1000
CUTS :: 300

big_project_build :: proc() -> core.Project {
	p := core.project_create(24, 1920, 1080)
	append(&p.media, core.Media{id = 1, kind = .Image, w = 512, h = 512})
	for l in 0 ..< LAYERS {
		append(&p.layers, core.layer_create(core.Id(10 + l), 960, 540))
	}
	id := core.Id(100_000)
	for c in 0 ..< CUTS {
		cut := core.Id(5000 + c)
		append(&p.cuts, core.Cut{id = cut, length = 48, wait = true})
		for l in 0 ..< LAYERS {
			append(&p.swaps, core.Swap{id = id, cut = cut, layer = core.Id(10 + l), image = 1})
			id += 1
		}
		for prop in core.Prop.Cam_X ..= core.Prop.Cam_Rot {
			append(&p.keys, core.Key{id = id, cut = cut, prop = prop, rel = 0, value = 1})
			append(&p.keys, core.Key{id = id + 1, cut = cut, prop = prop, rel = 47, value = 2})
			id += 2
		}
	}
	p.next_id = id
	return p
}

main :: proc() {
	p := big_project_build()
	fmt.printfln("layers %d, cuts %d, swaps %d, keys %d", LAYERS, CUTS, len(p.swaps), len(p.keys))
	runs :: 50
	start := time.tick_now()
	for i in 0 ..< runs {
		_ = core.frame_build(&p, f64(i * 97 % (CUTS * 48)), context.temp_allocator)
		free_all(context.temp_allocator)
	}
	ms := time.duration_milliseconds(time.tick_since(start)) / runs
	fmt.printfln("frame_build: %.3f ms per frame (budget 16.7 ms at 60 Hz)", ms)
}
