package core

// Clip is derived, never stored: a run of cuts that ends at the first cut
// with wait = true. The last cut always ends a clip.
Clip :: struct {
	first: int, // index of its first cut in Project.cuts
	count: int,
	start: int, // frames, inclusive
	end:   int, // frames, exclusive
}

project_length_get :: proc(p: ^Project) -> int {
	n := 0
	for c in p.cuts {
		n += c.length
	}
	return n
}

cut_index_find :: proc(p: ^Project, id: Id) -> int {
	for c, i in p.cuts {
		if c.id == id {
			return i
		}
	}
	return -1
}

cut_start_get :: proc(p: ^Project, index: int) -> int {
	n := 0
	for c in p.cuts[:index] {
		n += c.length
	}
	return n
}

// cut_find returns the cut that holds frame t. Frames past the end map to
// the last frame of the last cut.
cut_find :: proc(p: ^Project, t: int) -> (index, start: int, ok: bool) {
	for c, i in p.cuts {
		if t < start + c.length {
			return i, start, true
		}
		start += c.length
	}
	if len(p.cuts) == 0 {
		return -1, 0, false
	}
	last := len(p.cuts) - 1
	return last, start - p.cuts[last].length, true
}

clips_get :: proc(p: ^Project, allocator := context.allocator) -> []Clip {
	clips := make([dynamic]Clip, 0, 16, allocator)
	cur := Clip{}
	t := 0
	for c, i in p.cuts {
		cur.count += 1
		t += c.length
		if c.wait || i == len(p.cuts) - 1 {
			cur.end = t
			append(&clips, cur)
			cur = Clip{first = i + 1, start = t}
		}
	}
	return clips[:]
}

clip_find :: proc(clips: []Clip, t: int) -> int {
	for c, i in clips {
		if t < c.end {
			return i
		}
	}
	return len(clips) - 1
}

// cut_starts_build maps every cut id to its start frame.
cut_starts_build :: proc(p: ^Project, allocator := context.allocator) -> map[Id]int {
	m := make(map[Id]int, len(p.cuts), allocator)
	t := 0
	for c in p.cuts {
		m[c.id] = t
		t += c.length
	}
	return m
}
