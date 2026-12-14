package core

// Sound_Play is one sound that plays at time t, and where in its file.
Sound_Play :: struct {
	sound:  Id,
	offset: f64, // frames from the start of the file
	gain:   f32,
}

// sounds_find lists the sounds that play at time t (frames).
sounds_find :: proc(p: ^Project, t: f64, allocator := context.allocator) -> []Sound_Play {
	starts := cut_starts_build(p, context.temp_allocator)
	out := make([dynamic]Sound_Play, 0, 8, allocator)
	for s in p.sounds {
		base, ok := sound_base_get(starts, s.cut)
		if !ok {
			continue
		}
		from := f64(base + s.rel)
		if from <= t && t < from + f64(s.length) {
			append(&out, Sound_Play{sound = s.id, offset = t - from, gain = s.gain})
		}
	}
	return out[:]
}

// sound_base_get gives the frame its rel counts from: 0 for a music bed.
sound_base_get :: proc(starts: map[Id]int, cut: Id) -> (int, bool) {
	if cut == 0 {
		return 0, true
	}
	base, ok := starts[cut]
	return base, ok
}
