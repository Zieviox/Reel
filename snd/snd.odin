// Package snd is the sound wrapper: SDL3 audio (the output stream, WAV
// files) and stb_vorbis (OGG files). Nothing else imports them. Sound in
// Reel is 48 kHz stereo f32, interleaved.
package snd

import "core:c"
import "core:c/libc"
import "core:mem"
import "core:strings"
import sdl "vendor:sdl3"
import "vendor:stb/vorbis"

RATE :: 48000

// Pcm: decoded sound, stereo frames (data has 2 floats per frame).
Pcm :: struct {
	data:   []f32,
	frames: int,
}

Audio :: struct {
	stream: ^sdl.AudioStream,
}

// audio_open starts the default output. False: no sound on this device
// (Reel goes on silent).
audio_open :: proc() -> (Audio, bool) {
	if !sdl.InitSubSystem({.AUDIO}) {
		return {}, false
	}
	spec := sdl.AudioSpec{.F32, 2, RATE}
	s := sdl.OpenAudioDeviceStream(sdl.AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, nil, nil)
	if s == nil {
		return {}, false
	}
	sdl.ResumeAudioStreamDevice(s)
	return {s}, true
}

audio_close :: proc(au: ^Audio) {
	if au.stream != nil {
		sdl.DestroyAudioStream(au.stream)
	}
	au^ = {}
}

// audio_queue adds samples after the ones still to play.
audio_queue :: proc(au: ^Audio, samples: []f32) {
	sdl.PutAudioStreamData(au.stream, raw_data(samples), c.int(len(samples) * size_of(f32)))
}

// audio_queued_get: frames still to play.
audio_queued_get :: proc(au: ^Audio) -> int {
	return int(sdl.GetAudioStreamQueued(au.stream)) / (2 * size_of(f32))
}

audio_clear :: proc(au: ^Audio) {
	sdl.ClearAudioStream(au.stream)
}

// pcm_load decodes a WAV or OGG file (a path, an APK asset or a
// content:// address).
pcm_load :: proc(path: string, allocator := context.allocator) -> (Pcm, bool) {
	if strings.has_suffix(strings.to_lower(path, context.temp_allocator), ".ogg") {
		return ogg_load(path, allocator)
	}
	spec: sdl.AudioSpec
	buf: [^]u8
	n: u32
	if !sdl.LoadWAV(strings.clone_to_cstring(path, context.temp_allocator), &spec, &buf, &n) {
		return {}, false
	}
	defer sdl.free(buf)
	return pcm_convert(&spec, buf, c.int(n), allocator)
}

ogg_load :: proc(path: string, allocator: mem.Allocator) -> (Pcm, bool) {
	size: c.size_t
	data := sdl.LoadFile(strings.clone_to_cstring(path, context.temp_allocator), &size)
	if data == nil {
		return {}, false
	}
	defer sdl.free(data)
	channels, rate: c.int
	out: [^]c.short
	frames := vorbis.decode_memory(([^]byte)(data), c.int(size), &channels, &rate, &out)
	if frames < 0 || out == nil {
		return {}, false
	}
	defer libc.free(out)
	spec := sdl.AudioSpec{.S16, channels, rate}
	return pcm_convert(&spec, ([^]u8)(out), frames * channels * size_of(c.short), allocator)
}

// pcm_convert: any SDL sample format to 48 kHz stereo f32.
pcm_convert :: proc(spec: ^sdl.AudioSpec, buf: [^]u8, n: c.int, allocator: mem.Allocator) -> (Pcm, bool) {
	dst := sdl.AudioSpec{.F32, 2, RATE}
	out: [^]u8
	out_n: c.int
	if !sdl.ConvertAudioSamples(spec, buf, n, &dst, &out, &out_n) {
		return {}, false
	}
	defer sdl.free(out)
	samples := make([]f32, int(out_n) / size_of(f32), allocator)
	mem.copy(raw_data(samples), out, int(out_n))
	return {samples, len(samples) / 2}, true
}
