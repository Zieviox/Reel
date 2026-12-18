package app

import "../core"
import "../snd"

// Sound playback: while the animatic plays, the mixer keeps about 150 ms
// of sound queued ahead. A seek, a pause or a drift over 100 ms clears
// the queue and starts again at the playhead. Silent while scrubbing.

SOUND_AHEAD :: 0.15 // seconds
SOUND_DRIFT :: 0.1

Sound_State :: struct {
	au:   snd.Audio,
	ok:   bool, // the device plays sound
	on:   bool, // sound is queued for this playback
	to:   f64, // animatic seconds queued up to
	pcms: map[core.Id]Pcm_Slot, // decoded files, by media id
}

Pcm_Slot :: struct {
	pcm:   snd.Pcm,
	peaks: []f32, // loudest sample of each 10 ms (the Sound lane's wave)
	stamp: i64,
	ok:    bool,
}

PEAK_FRAMES :: snd.RATE / 100

sound_open :: proc(a: ^App) {
	a.sound.au, a.sound.ok = snd.audio_open()
}

sound_close :: proc(a: ^App) {
	for _, slot in a.sound.pcms {
		delete(slot.pcm.data)
		delete(slot.peaks)
	}
	delete(a.sound.pcms)
	snd.audio_close(&a.sound.au)
}

sound_step :: proc(a: ^App) {
	s := &a.sound
	if !s.ok {
		return
	}
	t := a.play.t / f64(max(a.project.fps, 1))
	if !a.play.playing || a.play.waiting {
		if s.on {
			snd.audio_clear(&s.au)
			s.on = false
		}
		return
	}
	heard := s.to - f64(snd.audio_queued_get(&s.au)) / snd.RATE
	if !s.on || abs(heard - t) > SOUND_DRIFT {
		snd.audio_clear(&s.au)
		s.on, s.to = true, t
	}
	if n := int((t + SOUND_AHEAD - s.to) * snd.RATE); n > 0 {
		sound_mix(a, s.to, n)
		s.to += f64(n) / snd.RATE
	}
}

// sound_mix queues n frames of every sound that plays from `from` (s).
sound_mix :: proc(a: ^App, from: f64, n: int) {
	buf := make([]f32, 2 * n, context.temp_allocator)
	fps := f64(max(a.project.fps, 1))
	for sp in core.sound_spans_build(&a.project, context.temp_allocator) {
		start := sp.start / fps
		end := start + f64(sp.length) / fps
		if end <= from || start >= from + f64(n) / snd.RATE {
			continue
		}
		if pcm, ok := pcm_get(a, sp.media); ok {
			pcm_add(buf, pcm, int((from - start) * snd.RATE), int((end - from) * snd.RATE), sp.gain)
		}
	}
	snd.audio_queue(&a.sound.au, buf)
}

// pcm_add mixes pcm from its frame `at` (negative: it starts later) into
// buf, for at most `left` frames (where the sound ends).
pcm_add :: proc(buf: []f32, pcm: snd.Pcm, at, left: int, gain: f32) {
	for i in 0 ..< min(len(buf) / 2, left) {
		f := at + i
		if f < 0 || f >= pcm.frames {
			continue
		}
		buf[2 * i] += pcm.data[2 * f] * gain
		buf[2 * i + 1] += pcm.data[2 * f + 1] * gain
	}
}

// pcm_get: a sound file decoded.
pcm_get :: proc(a: ^App, id: core.Id) -> (snd.Pcm, bool) {
	slot := pcm_slot_get(a, id)
	return slot.pcm, slot.ok
}

// pcm_slot_get: a sound file decoded with its peaks, again when the file
// changed (stamp).
pcm_slot_get :: proc(a: ^App, id: core.Id) -> Pcm_Slot {
	i := core.media_index_find(&a.project, id)
	if i < 0 || a.project.media[i].kind != .Sound {
		return {}
	}
	m := a.project.media[i]
	slot, found := a.sound.pcms[id]
	if found && slot.stamp == m.stamp {
		return slot
	}
	delete(slot.pcm.data)
	delete(slot.peaks)
	slot = {stamp = m.stamp}
	if m.stamp != 0 {
		slot.pcm, slot.ok = snd.pcm_load(media_path_get(a, m.path))
		slot.peaks = peaks_build(slot.pcm)
	}
	a.sound.pcms[id] = slot
	return slot
}

peaks_build :: proc(pcm: snd.Pcm) -> []f32 {
	peaks := make([]f32, (pcm.frames + PEAK_FRAMES - 1) / PEAK_FRAMES)
	for v, i in pcm.data {
		k := i / 2 / PEAK_FRAMES
		peaks[k] = max(peaks[k], abs(v))
	}
	return peaks
}

// sound_length_get: a sound file's length in animatic frames (2 s when
// it cannot be read).
sound_length_get :: proc(a: ^App, id: core.Id) -> int {
	pcm, ok := pcm_get(a, id)
	if !ok {
		return 2 * a.project.fps
	}
	return max(int(f64(pcm.frames) / snd.RATE * f64(a.project.fps) + 0.5), 1)
}
