package iske

import "core:fmt"
import "core:math"
import "core:strconv"

// Colours from the seeds without Material's colour library
// (impl/js/src/tint.js and fillModes in colours.js): each default surface,
// text and outline colour keeps its tone and takes the hue of a seed, with a
// little colour. Tone is CIELAB L*, which is exactly HCT's tone.

TINT_NEUTRAL := []string {
	"surface", "on-surface", "surface-container", "surface-container-high",
	"surface-container-highest", "surface-container-low", "inverse-surface", "inverse-on-surface",
}
TINT_VARIANT := []string{"on-surface-variant", "outline", "outline-variant"}

// FROM_PRIMARY: roles built from primary's hue: name, light tone, dark tone,
// chroma (-1: primary's own).
FROM_PRIMARY := []struct {
	name:              string,
	light, dark, chroma: f64,
} {
	{"on-primary", 100, 20, -1},
	{"inverse-primary", 80, 40, -1},
	{"secondary-container", 90, 30, 16},
	{"on-secondary-container", 10, 90, 16},
}

D65 :: [3]f64{0.95047, 1, 1.08883}
TO_XYZ :: matrix[3, 3]f64{0.4124, 0.3576, 0.1805, 0.2126, 0.7152, 0.0722, 0.0193, 0.1192, 0.9505}
TO_RGB :: matrix[3, 3]f64{3.2406, -1.5372, -0.4986, -0.9689, 1.8758, 0.0415, 0.0557, -0.204, 1.057}
LAB_E :: 216.0 / 24389
LAB_K :: 24389.0 / 27

srgb_lin :: proc(c: f64) -> f64 {
	return c / 12.92 if c <= 0.04045 else math.pow((c + 0.055) / 1.055, 2.4)
}

srgb_gam :: proc(c: f64) -> f64 {
	return 12.92 * c if c <= 0.0031308 else 1.055 * math.pow(c, 1 / 2.4) - 0.055
}

lab_f :: proc(t: f64) -> f64 {
	return math.cbrt(t) if t > LAB_E else (LAB_K * t + 16) / 116
}

lab_fi :: proc(t: f64) -> f64 {
	return t * t * t if t * t * t > LAB_E else (116 * t - 16) / LAB_K
}

hex_is :: proc(s: string) -> bool {
	_, ok := strconv.parse_int(s[1:] if len(s) == 7 else "x", 16)
	return len(s) == 7 && s[0] == '#' && ok
}

// lch: #hex to L*, chroma, hue in radians.
lch :: proc(hex: string) -> [3]f64 {
	rgb: [3]f64
	for i in 0 ..< 3 {
		v, _ := strconv.parse_int(hex[1 + 2 * i:3 + 2 * i], 16)
		rgb[i] = srgb_lin(f64(v) / 255)
	}
	xyz := TO_XYZ * rgb
	x, y, z := lab_f(xyz[0] / D65[0]), lab_f(xyz[1] / D65[1]), lab_f(xyz[2] / D65[2])
	a, b := 500 * (x - y), 200 * (y - z)
	return {116 * y - 16, math.hypot(a, b), math.atan2(b, a)}
}

// hex_of: L*, chroma, hue to #hex, giving up chroma until it fits in sRGB.
hex_of :: proc(L, c, h: f64) -> string {
	for k := c; k >= 0; k -= 0.5 {
		y := (L + 16) / 116
		lab := [3]f64{y + k * math.cos(h) / 500, y, y - k * math.sin(h) / 200}
		rgb := TO_RGB * [3]f64{lab_fi(lab[0]) * D65[0], lab_fi(lab[1]) * D65[1], lab_fi(lab[2]) * D65[2]}
		rgb = {srgb_gam(rgb[0]), srgb_gam(rgb[1]), srgb_gam(rgb[2])}
		fits := min(rgb[0], rgb[1], rgb[2]) >= -0.001 && max(rgb[0], rgb[1], rgb[2]) <= 1.001
		if fits || k < 0.5 {
			q := [3]int{}
			for v, i in rgb {
				q[i] = int(math.round(clamp(v, 0, 1) * 255))
			}
			return fmt.aprintf("#%02x%02x%02x", q[0], q[1], q[2])
		}
	}
	return ""
}

// seed_for: the seed for one mode (0 light, 1 dark): %neutral's for that
// mode, else %primary's at 1/8 of its chroma.
seed_for :: proc(out: ^Sheet, mode: int) -> ([3]f64, bool) {
	mine := mode == (0 if out.main == "light" else 1)
	n := out.given["neutral"]
	ns := (n.main if mine else n.other)
	if ns == "" {
		ns = n.dark if mode == 1 else n.light
	}
	if hex_is(ns) {
		return lch(ns), true
	}
	p := out.given["primary"]
	ps := p.main if mine || p.other == "" else p.other
	if !hex_is(ps) {
		return {}, false
	}
	l := lch(ps)
	return {0, l[1] / 8, l[2]}, true
}

// tint_roles tints the neutral roles you didn't write, in both modes, and
// builds the roles that follow primary's hue.
tint_roles :: proc(out: ^Sheet) {
	for mode in 0 ..< 2 {
		seed, ok := seed_for(out, mode)
		if !ok {
			continue
		}
		roles_tint(out, TINT_NEUTRAL, min(seed[1], 6), seed[2], mode)
		roles_tint(out, TINT_VARIANT, min(seed[1] * 2, 12), seed[2], mode)
	}
	if "primary" in out.given {
		primary_roles(out)
	}
}

roles_tint :: proc(out: ^Sheet, names: []string, c, h: f64, mode: int) {
	for n in names {
		if n in out.given {
			continue
		}
		pair := out.roles[n]
		pair[mode] = hex_of(lch(pair[mode])[0], c, h)
		out.roles[n] = pair
	}
}

primary_roles :: proc(out: ^Sheet) {
	for r in FROM_PRIMARY {
		if r.name in out.given {
			continue
		}
		pair := out.roles[r.name]
		for mode in 0 ..< 2 {
			p := lch(out.roles["primary"][mode])
			c := p[1] if r.chroma < 0 else min(p[1], r.chroma)
			pair[mode] = hex_of(r.dark if mode == 1 else r.light, c, p[2])
		}
		out.roles[r.name] = pair
	}
}

// fill_modes: a colour you wrote: your value in the main mode; the other is
// yours too, or the role's default (Material's library is not here).
fill_modes :: proc(out: ^Sheet, name: string) {
	g := out.given[name]
	light := out.main == "light"
	main := (g.light if light else g.dark)
	if main == "" {
		main = g.main
	}
	given := (g.dark if light else g.light)
	if given == "" {
		given = g.other
	}
	mine := main if main != "" else given
	if mine == "" {
		return
	}
	built := given
	if built == "" {
		built = role_default(name, 1 if light else 0)
	}
	if built == "" {
		built = mine
	}
	out.roles[name] = {mine, built} if light else {built, mine}
}

role_default :: proc(name: string, mode: int) -> string {
	for r in ROLES {
		if r[0] == name {
			return r[1 + mode]
		}
	}
	return ""
}
