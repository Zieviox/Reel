package core

import "core:math"

// Affine is a 2D transform: x' = a*x + c*y + e, y' = b*x + d*y + f.
// Stored as {a, b, c, d, e, f}.
Affine :: [6]f32

AFFINE_IDENTITY :: Affine{1, 0, 0, 1, 0, 0}

// affine_apply gives m then n applied to a point as m(n(point)).
affine_apply :: proc(m, n: Affine) -> Affine {
	return Affine {
		m[0] * n[0] + m[2] * n[1],
		m[1] * n[0] + m[3] * n[1],
		m[0] * n[2] + m[2] * n[3],
		m[1] * n[2] + m[3] * n[3],
		m[0] * n[4] + m[2] * n[5] + m[4],
		m[1] * n[4] + m[3] * n[5] + m[5],
	}
}

translation_build :: proc(x, y: f32) -> Affine {
	return Affine{1, 0, 0, 1, x, y}
}

scaling_build :: proc(s: f32) -> Affine {
	return Affine{s, 0, 0, s, 0, 0}
}

rotation_build :: proc(degrees: f32) -> Affine {
	r := math.to_radians(degrees)
	c, s := math.cos(r), math.sin(r)
	return Affine{c, s, -s, c, 0, 0}
}

affine_point_apply :: proc(m: Affine, x, y: f32) -> [2]f32 {
	return {m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]}
}

// affine_invert: the transform that undoes m (identity when m squashes
// everything to a line).
affine_invert :: proc(m: Affine) -> Affine {
	det := m[0] * m[3] - m[1] * m[2]
	if abs(det) < 1e-12 {
		return AFFINE_IDENTITY
	}
	a, b, c, d := m[3] / det, -m[1] / det, -m[2] / det, m[0] / det
	return Affine{a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])}
}
