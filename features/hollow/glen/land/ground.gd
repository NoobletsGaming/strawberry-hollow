extends RefCounted
## Shared terrain measurements in route coordinates.

const SEASONS := [
	Vector3(1.0, 1.0, 1.0), Vector3(1.05, 0.99, 0.86),
	Vector3(1.15, 0.87, 0.68), Vector3(0.81, 0.90, 0.92),
]
## Centre line around the north bank, ending at the root seat.
const FIELD_PATH := [
	Vector2(47.8, -41.5), Vector2(51.5, -41.9), Vector2(53.5, -41.8),
	Vector2(55.15, -40.8), Vector2(55.9, -39.2), Vector2(56.1, -37.2),
	Vector2(56.1, -35.4),
]

static func field_nearest(point: Vector2) -> Vector2:
	var nearest: Vector2 = FIELD_PATH[0]
	var best := point.distance_squared_to(nearest)
	for i in FIELD_PATH.size() - 1:
		var a: Vector2 = FIELD_PATH[i]
		var b: Vector2 = FIELD_PATH[i + 1]
		var line := b - a
		var q := a + line * clampf((point - a).dot(line) / line.length_squared(), 0.0, 1.0)
		var d := point.distance_squared_to(q)
		if d < best:
			nearest = q
			best = d
	return nearest

## The floor stays level in the glen and rises onto the wooded bank.
static func height(x: float, z: float) -> float:
	var dx := maxf(maxf(34.5 - x, 0.0), x - 48.5)
	var dz := maxf(maxf(-43.0 - z, 0.0), z + 29.0)
	var edge := Vector2(dx, dz).length()
	var rise := smoothstep(0.0, 4.0, edge)
	var folds := 0.44 + 0.22 * sin(x * 1.13 + z * 0.54) + 0.18 * cos(z * 1.23 - x * 0.43)
	var distant := maxf(smoothstep(59.0, 62.0, x), smoothstep(14.0, 17.0, absf(z + 36.0)))
	folds = lerpf(folds, 0.44 + 0.15 * sin(x * 0.22 + z * 0.14), distant)
	var basin := Vector2((x - 52.05) / 2.80, (z + 35.35) / 3.55).length()
	var far_rise := smoothstep(58.5, 70.0, x) * 5.6 + smoothstep(19.0, 32.0, absf(z + 36.0)) * 4.2
	var level := 2.194 + rise * folds + far_rise - 0.92 * (1.0 - smoothstep(0.60, 1.19, basin))
	var p := Vector2(x, z)
	var dist := p.distance_to(field_nearest(p))
	# Broaden the old field shoulder, then retain the original ground through
	# the fern-bank join so that its walking and interaction heights stay fixed.
	var shoulder := 1.0 - smoothstep(53.8, 56.0, x)
	var flatten := lerpf(1.0 - smoothstep(1.12, 2.0, dist),
		1.0 - smoothstep(1.12, 3.10, dist), shoulder) * smoothstep(0.94, 1.10, basin)
	return lerpf(level, 2.194, flatten)

## Match the triangles of the coarser outer terrain sheet under the walk.
static func render_height(x: float, z: float) -> float:
	if x < 62.0 or x >= 80.0 or z < -70.0 or z >= -6.0:
		return height(x, z)
	var dx := 18.0 / 13.0
	var dz := 64.0 / 46.0
	var x0 := 62.0 + floorf((x - 62.0) / dx) * dx
	var z0 := -70.0 + floorf((z + 70.0) / dz) * dz
	var tx := (x - x0) / dx
	var tz := (z - z0) / dz
	var a := height(x0, z0)
	var b := height(x0 + dx, z0)
	var c := height(x0 + dx, z0 + dz)
	var d := height(x0, z0 + dz)
	if tx + tz <= 1.0:
		return a + (b - a) * tx + (d - a) * tz
	return c + (d - c) * (1.0 - tx) + (b - c) * (1.0 - tz)
