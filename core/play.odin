package core

// Play_State is the playback machine. The editor preview, the tucked bar
// and the exported player all use play_apply, so they behave the same.
Play_State :: struct {
	t:        f64, // frames
	playing:  bool,
	waiting:  bool, // stopped at the end of a clip, a click continues
	finished: bool,
	auto:     bool, // play straight through clip ends (visual novel Auto)
}

Play_Input :: struct {
	dt:    f64, // seconds since the last call
	click: bool, // go to the start of the next clip
	back:  bool, // go to the start of the previous clip
}

play_apply :: proc(p: ^Project, s: Play_State, input: Play_Input) -> Play_State {
	clips := clips_get(p, context.temp_allocator)
	if len(clips) == 0 {
		return Play_State{finished = true, auto = s.auto}
	}
	ci := clip_find(clips, int(s.t))
	if input.click {
		return play_jump_apply(clips, ci + 1, s)
	}
	if input.back {
		return play_jump_apply(clips, max(ci - 1, 0), s)
	}
	if !s.playing || s.waiting || s.finished {
		return s
	}
	return play_advance_apply(clips, ci, s, input.dt * f64(p.fps))
}

play_jump_apply :: proc(clips: []Clip, ci: int, s: Play_State) -> Play_State {
	if ci >= len(clips) {
		last := clips[len(clips) - 1]
		return Play_State{t = f64(last.end - 1), finished = true, auto = s.auto}
	}
	return Play_State{t = f64(clips[ci].start), playing = true, auto = s.auto}
}

// play_advance_apply moves time on, and stops at a clip end unless Auto.
play_advance_apply :: proc(clips: []Clip, ci: int, s: Play_State, frames: f64) -> Play_State {
	n := s
	n.t = s.t + frames
	end := f64(clips[ci].end)
	if n.t < end {
		return n
	}
	last := ci == len(clips) - 1
	if s.auto && !last {
		return n
	}
	n.t = end - 1
	n.playing = false
	n.waiting = !last
	n.finished = last
	return n
}
