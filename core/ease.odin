package core

// Ease shapes a key segment. The zero value is the default for new keys.
// Ease_In .. Ease_In_Out: W3C CSS Easing Functions Level 1.
// Standard .. Emphasized_Decel: Material 3 easing tokens (Iske m3-numbers.md).
Ease :: enum u8 {
	Ease_In_Out,
	Linear,
	Hold,
	Ease_In,
	Ease_Out,
	Standard,
	Standard_Accel,
	Standard_Decel,
	Emphasized_Accel,
	Emphasized_Decel,
}

// Cubic Bezier control points x1, y1, x2, y2 (ends fixed at 0,0 and 1,1).
Bezier :: [4]f32

EASE_CURVES := [Ease]Bezier {
	.Ease_In_Out      = {0.42, 0, 0.58, 1},
	.Linear           = {0, 0, 1, 1},
	.Hold             = {0, 0, 1, 1},
	.Ease_In          = {0.42, 0, 1, 1},
	.Ease_Out         = {0, 0, 0.58, 1},
	.Standard         = {0.2, 0, 0, 1},
	.Standard_Accel   = {0.3, 0, 1, 1},
	.Standard_Decel   = {0, 0, 0, 1},
	.Emphasized_Accel = {0.3, 0, 0.8, 0.15},
	.Emphasized_Decel = {0.05, 0.7, 0.1, 1},
}

// ease_apply maps segment progress u (0..1) to value progress.
ease_apply :: proc(e: Ease, progress: f32) -> f32 {
	u := clamp(progress, 0, 1)
	switch e {
	case .Hold:
		return 0
	case .Linear:
		return u
	case .Ease_In_Out, .Ease_In, .Ease_Out, .Standard, .Standard_Accel,
	     .Standard_Decel, .Emphasized_Accel, .Emphasized_Decel:
	}
	c := EASE_CURVES[e]
	s := bezier_param_find(u, c[0], c[2])
	return bezier_axis_get(s, c[1], c[3])
}

// bezier_axis_get is one coordinate of the curve at parameter s.
bezier_axis_get :: proc(s, a, b: f32) -> f32 {
	v := 1 - s
	return 3 * v * v * s * a + 3 * v * s * s * b + s * s * s
}

bezier_slope_get :: proc(s, a, b: f32) -> f32 {
	v := 1 - s
	return 3 * v * v * a + 6 * v * s * (b - a) + 3 * s * s * (1 - b)
}

// bezier_param_find finds s with x(s) = x: Newton steps, then bisection.
bezier_param_find :: proc(x, x1, x2: f32) -> f32 {
	s := x
	for _ in 0 ..< 8 {
		err := bezier_axis_get(s, x1, x2) - x
		if abs(err) < 1e-6 && s >= 0 && s <= 1 {
			return s
		}
		d := bezier_slope_get(s, x1, x2)
		if abs(d) < 1e-6 {
			break
		}
		s -= err / d
	}
	return bezier_halving_find(x, x1, x2)
}

bezier_halving_find :: proc(x, x1, x2: f32) -> f32 {
	lo, hi: f32 = 0, 1
	for _ in 0 ..< 40 {
		mid := (lo + hi) / 2
		if bezier_axis_get(mid, x1, x2) < x {
			lo = mid
		} else {
			hi = mid
		}
	}
	return (lo + hi) / 2
}
