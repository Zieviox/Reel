package app

import "core:fmt"
import pf "../platform"

// Sizes in dp, from the M3 Compose token files (see design/0-ux-plan.md):
BAR_DP :: 64 // DockedToolbarTokens.ContainerHeight
BAR_SIDE_DP :: 16 // DockedToolbarTokens.ContainerLeadingSpace (Space200)
TOUCH_DP :: 48 // Android and M3 minimum touch target
ICON_DP :: 24 // icon size in an icon button
TRACK_DP :: 16 // SliderTokens.InactiveTrackHeight
HANDLE_W_DP :: 4 // SliderTokens.HandleWidth
HANDLE_H_DP :: 44 // SliderTokens.HandleHeight
LABEL_DP :: 14 // body medium text
TIME_W_DP :: 112 // room for "1:00:00 / 9:59:23" at 14 dp

// Layout of the tucked mode and Preview: the Stage and one bar (play,
// time, seek, Auto, back to the editor).
Layout :: struct {
	stage: pf.Rect,
	bar:   pf.Rect,
	play:  pf.Rect,
	time:  pf.Rect,
	track: pf.Rect, // touch area of the seek bar (48 dp high)
	auto:  pf.Rect,
	back:  pf.Rect, // back to the editor (Tuck and Preview)
}

layout_build :: proc(w, h, dp: f32) -> Layout {
	bar_h := BAR_DP * dp
	l := Layout{stage = {0, 0, w, h - bar_h}, bar = {0, h - bar_h, w, bar_h}}
	t := TOUCH_DP * dp
	y := l.bar.y + (bar_h - t) / 2
	x := BAR_SIDE_DP * dp
	l.play = {x, y, t, t}
	l.time = {l.play.x + t, y, TIME_W_DP * dp, t}
	l.back = {w - BAR_SIDE_DP * dp - t, y, t, t}
	l.auto = {l.back.x - t, y, t, t}
	track_x := l.time.x + l.time.w
	l.track = {track_x, y, max(l.auto.x - track_x - 8 * dp, 0), t}
	return l
}

// frame_fit_get maps the project frame into the stage, centred, whole.
frame_fit_get :: proc(stage: pf.Rect, pw, ph: int) -> (scale: f32, area: pf.Rect) {
	scale = min(stage.w / f32(pw), stage.h / f32(ph))
	fw, fh := f32(pw) * scale, f32(ph) * scale
	area = {stage.x + (stage.w - fw) / 2, stage.y + (stage.h - fh) / 2, fw, fh}
	return
}

rect_has :: proc(r: pf.Rect, x, y: f32) -> bool {
	return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h
}

// track_frame_get turns an x on the seek bar into a frame.
track_frame_get :: proc(track: pf.Rect, x: f32, length: int) -> int {
	if track.w <= 0 || length <= 0 {
		return 0
	}
	u := clamp((x - track.x) / track.w, 0, 1)
	return min(int(u * f32(length)), length - 1)
}

track_x_get :: proc(track: pf.Rect, frame: f64, length: int) -> f32 {
	if length <= 0 {
		return track.x
	}
	return track.x + track.w * f32(clamp(frame / f64(length), 0, 1))
}

// time_format writes frames as seconds:frames, with minutes when needed
// (for example 12:05, or 1:02:05).
time_format :: proc(frames, fps: int, allocator := context.temp_allocator) -> string {
	rate := max(fps, 1)
	f := frames % rate
	s := frames / rate
	if s >= 60 {
		return fmt.aprintf("%d:%02d:%02d", s / 60, s % 60, f, allocator = allocator)
	}
	return fmt.aprintf("%d:%02d", s, f, allocator = allocator)
}
