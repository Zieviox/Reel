package core

// Rgba is a colour with its opacity: 0 = clear, 255 = solid.
Rgba :: [4]u8

// Subtitle_Look: the three subtitle themes.
//   Box:   text on black line boxes (BBC subtitle guidelines).
//   Movie: text with an edge, no box (Netflix timed text style).
//   Bar:   one bar across the bottom of the picture.
Subtitle_Look :: enum u8 {
	Box,
	Movie,
	Bar,
}

// Edge: the text edge types of CEA-708 that Reel draws.
Edge :: enum u8 {
	None,
	Outline,
	Shadow,
}

// Subtitle_Style is the project's subtitle theme. A look gives the start
// values; every field can then change (FCC 47 CFR 79.103(c) lists the
// same settings: colour, opacity, size, edge, background).
// Sizes follow the picture, so each export size looks the same.
Subtitle_Style :: struct {
	look:      Subtitle_Look,
	size:      f32, // text size, % of the picture's shorter side
	chars:     int, // longest line, in characters
	margin:    f32, // space under the text, % of the picture height
	fg:        Rgba,
	bg:        Rgba, // box or bar
	edge:      Edge,
	edge_fg:   Rgba,
	edge_size: f32, // % of the text size
	name:      bool, // show the speaker's name above the text
	name_fg:   Rgba,
}

// Start values. size 5.5 gives a line height of 7.5% (Noto Sans line is
// 1.362 em; BBC asks 7-8% of the height for 16:9, 4-5% for 9:16, which is
// the same share of the shorter side). chars 42: Netflix line limit.
// margin 5: SMPTE ST 2046-1 title safe area (90%).
SUBTITLE_STYLES := [Subtitle_Look]Subtitle_Style {
	.Box = {.Box, 5.5, 42, 5, WHITE, {0, 0, 0, 191}, .None, BLACK, 8, true, NAME},
	.Movie = {.Movie, 5.5, 42, 5, WHITE, {}, .Outline, BLACK, 8, false, NAME},
	.Bar = {.Bar, 5.5, 42, 5, WHITE, {0, 0, 0, 217}, .None, BLACK, 8, true, NAME},
}

@(private)
WHITE :: Rgba{255, 255, 255, 255}
@(private)
BLACK :: Rgba{0, 0, 0, 255}
@(private)
NAME :: Rgba{240, 160, 104, 255}
