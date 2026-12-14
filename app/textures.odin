package app

import core "../core"
import img "../img"
import pf "../platform"

// TEXTURE_MAX keeps big pictures inside GPU and phone memory limits.
TEXTURE_MAX :: 4096

// texture_get gives the texture of an image item, loading it on first use and
// again when the file changed (stamp). A file that fails stays marked.
texture_get :: proc(a: ^App, id: core.Id) -> (pf.Texture, bool) {
	idx := core.media_index_find(&a.project, id)
	if idx < 0 || a.project.media[idx].kind != .Image {
		return {}, false
	}
	im := a.project.media[idx]
	slot, found := a.textures[id]
	if found && slot.stamp == im.stamp {
		return slot.tex, slot.ok
	}
	if found && slot.ok {
		pf.texture_delete(slot.tex)
	}
	slot = texture_load(a, im)
	a.textures[id] = slot
	return slot.tex, slot.ok
}

texture_load :: proc(a: ^App, im: core.Media) -> Slot {
	px, ok := img.pixels_load(media_path_get(a, im.path), context.temp_allocator)
	if !ok || px.w > TEXTURE_MAX || px.h > TEXTURE_MAX {
		return Slot{stamp = im.stamp}
	}
	tex, tok := pf.texture_create(&a.plat, px.data, px.w, px.h)
	return Slot{tex = tex, stamp = im.stamp, ok = tok}
}
