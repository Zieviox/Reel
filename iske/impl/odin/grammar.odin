package iske

import "core:strings"

// Iske grammar tables (the same as impl/js/src/grammar.js): letters,
// modifiers, drawer sides, default colours, M3 type scale, icons.

// ROLES: default colour roles, [light, dark].
ROLES := [][3]string {
	{"primary", "#2457d6", "#aec6ff"},
	{"on-primary", "#ffffff", "#002a77"},
	{"secondary-container", "#dbe2f9", "#3f4759"},
	{"on-secondary-container", "#141b2c", "#dbe2f9"},
	{"surface", "#fbfbff", "#1b1b1f"},
	{"on-surface", "#1b1b1f", "#e3e2e6"},
	{"on-surface-variant", "#44474f", "#c4c6d0"},
	{"outline", "#74777f", "#5d5f67"},
	{"error", "#ba1a1a", "#ffb4ab"},
	{"on-error", "#ffffff", "#690005"},
	{"surface-container", "#edeef4", "#26262a"},
	{"surface-container-high", "#e7e8ef", "#323236"},
	{"surface-container-highest", "#e1e2e9", "#35343a"},
	{"surface-container-low", "#f3f3fa", "#1b1b1f"},
	{"outline-variant", "#c4c6d0", "#44474f"},
	{"toggle-on", "#2457d6", "#4a72d6"},
	{"toggle-knob", "#ffffff", "#ffffff"},
	{"inverse-surface", "#303034", "#e3e2e6"},
	{"inverse-on-surface", "#f2f0f4", "#303034"},
	{"inverse-primary", "#aec6ff", "#2457d6"},
	{"ok", "#2e7d4f", "#5fcf8c"},
	{"warn", "#9a6400", "#e8b04b"},
}

MODS := []string {
	"c", "ct", "cd", "m", "k", "e", "ec", "i", "n", "ac", "as", "ae", "ab", "at", "hd", "ht", "of", "st", "sr",
	"ts", "bn", "gd", "nm", "pl", "bu", "fl", "ml", "bd", "ad", "sh", "sv", "shv", "svh",
}

SIZES := [6]f64{0, 12, 14, 16, 22, 24}
LINES := [6]f64{0, 16, 20, 24, 28, 32}
GAPS := [5]f64{0, 4, 8, 16, 24}

// NAMED_ICONS: "i@./name" names that draw a Material Symbol.
NAMED_ICONS := [][2]string {
	{"folder", "folder"},
	{"settings", "settings"},
	{"file", "description"},
	{"files", "file_copy"},
	{"attach", "attach_file"},
	{"help", "help"},
	{"search", "search"},
	{"chat", "chat"},
	{"key", "key"},
	{"palette", "palette"},
	{"plugin", "extension"},
	{"image", "image"},
	{"layers", "layers"},
	{"subtitles", "subtitles"},
	{"music", "music_note"},
	{"camera", "videocam"},
	{"movie", "movie"},
}

// ICONS: symbols a layout writes, and the Material Symbol each stands for.
ICONS := [][2]string {
	{"?", "help"},
	{"✕", "close"},
	{"×", "close"},
	{"‹", "arrow_back"},
	{"▷", "play_arrow"},
	{"▶", "play_arrow"},
	{"⋮", "more_vert"},
	{"+", "add"},
	{"📌", "push_pin"},
	{"☰", "menu"},
	{"✓", "check"},
	{"⌕", "search"},
	{"›", "chevron_right"},
	{"▾", "arrow_drop_down"},
	{"⌄", "expand_more"},
	{"🔍", "search"},
	{"⌃", "expand_less"},
	{"▴", "arrow_drop_up"},
	{"⋮⋮", "drag_indicator"},
	{"✎", "edit"},
	{"◂", "chevron_left"},
	{"⊕", "add_circle"},
	{"⤢", "open_in_full"},
	{"■", "stop"},
	{"▸", "chevron_right"},
	{"↻", "refresh"},
	{"⋯", "more_horiz"},
	{"↑", "arrow_upward"},
	{"↓", "arrow_downward"},
	{"⧉", "content_copy"},
	{"❝", "format_quote"},
	{"↗", "open_in_new"},
	{"↶", "undo"},
	{"↷", "redo"},
	{"⏸", "pause"},
	{"⏮", "skip_previous"},
	{"⏭", "skip_next"},
	{"◆", "diamond"},
	{"▦", "grid_view"},
	{"▤", "view_timeline"},
	{"🗑", "delete"},
	{"🖼", "image"},
	{"💬", "subtitles"},
	{"♪", "music_note"},
	{"✥", "open_with"},
	{"−", "remove"},
	{"⇄", "swap_horiz"},
	{"⛶", "fit_screen"},
	{"←", "arrow_back"},
	{"→", "arrow_forward"},
	{"⇪", "ios_share"},
}

mod_known :: proc(id: string) -> bool {
	for m in MODS {
		if m == id {
			return true
		}
	}
	return drawer_is(id)
}

// drawer_is: d, then f (full), then one side s, e, u or b (^df?[seub]?$).
drawer_is :: proc(id: string) -> bool {
	s := id
	if len(s) == 0 || s[0] != 'd' {
		return false
	}
	s = s[1:]
	if len(s) > 0 && s[0] == 'f' {
		s = s[1:]
	}
	if len(s) > 0 && strings.index_byte("seub", s[0]) >= 0 {
		s = s[1:]
	}
	return len(s) == 0
}

// pair_find looks a key up in a table of pairs.
pair_find :: proc(list: [][2]string, key: string) -> (string, bool) {
	for p in list {
		if p[0] == key {
			return p[1], true
		}
	}
	return "", false
}
