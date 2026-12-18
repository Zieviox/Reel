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

// Sound_Span is one sound on the whole animatic's time line.
Sound_Span :: struct {
	media:  Id,
	start:  f64, // frames from the animatic's start
	length: int, // frames
	gain:   f32,
}

// sound_spans_build: every sound with its start (the mixer takes the ones
// that overlap the stretch it fills).
sound_spans_build :: proc(p: ^Project, allocator := context.allocator) -> []Sound_Span {
	starts := cut_starts_build(p, context.temp_allocator)
	out := make([dynamic]Sound_Span, 0, len(p.sounds), allocator)
	for s in p.sounds {
		if base, ok := sound_base_get(starts, s.cut); ok {
			append(&out, Sound_Span{s.media, f64(base + s.rel), s.length, s.gain})
		}
	}
	return out[:]
}
