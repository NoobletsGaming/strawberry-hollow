extends RefCounted
## Low turf along the edges of the Sunrise walk. Coordinates a and b are
## (east, north) in the planting layout. Surface samples are in its centimetres.
## The strip is buried at both sides and at the ends. It never moves the floor.

const UP := Vector3.UP
const SHADE := Color("465736")
const TOP := Color("96a555")
const WIDTH_SAMPLES := [-1.0, -0.76, -0.5, -0.25, 0.0, 0.25, 0.5, 0.76, 1.0]
const STEPS := 3

static func _phase(a: Vector2, b: Vector2, t: float) -> float:
	return a.distance_to(b) * 5.0 * t + a.x * 1.713 + a.y * 0.827

static func surface(a: Vector2, b: Vector2, t: float, u: float) -> Vector3:
	var direction := (b - a).normalized()
	var side := Vector3(-direction.y, 0.0, -direction.x)
	var span := a.distance_to(b) * 5.0
	var phase := _phase(a, b, t)
	var centre := a.lerp(b, t)
	var wander := 0.12 * sin(phase * 0.71) + 0.075 * sin(phase * 1.59 + 1.2)
	var width := 1.23 + 0.25 * sin(phase * 0.63 + 0.4) + 0.16 * cos(phase * 1.31)
	width *= 1.0 + 0.13 * u * sin(phase * 0.47)
	var arch := pow(maxf(0.0, cos(clampf(u, -1.0, 1.0) * PI * 0.5)), 0.86)
	var swell := 0.83 + 0.16 * sin(phase * 1.17) + 0.10 * cos(phase * 0.48 + 0.7)
	# Shallow, irregular worn patches break the crest into cushions without
	# making a line of separate balls. Fade into the soil at each end.
	var wear := 0.65 + 0.35 * smoothstep(-0.85, -0.20,
		sin(phase * 0.48) + 0.35 * sin(phase * 1.17))
	var ends := smoothstep(0.0, 0.9, span * t) * smoothstep(0.0, 0.9, span * (1.0 - t))
	var height := -0.44 + 1.06 * arch * swell * wear * ends
	height += arch * ends * (0.048 * sin(phase * 2.94 + u * 3.2) - 0.02)
	return Vector3(centre.x * 5.0, height, -centre.y * 5.0) + side * (wander + u * width)

## Append one section to the planting SurfaceTool. Adjacent sections share
## rows, so call in increasing index order before appending any leaf geometry.
## The planting generator supplies _v and _row and owns the surface and pigment.
static func row(bed, a: Vector2, b: Vector2, index: int, count: int) -> void:
	bed.kind = 8.0
	bed.give = 0.0
	for j in STEPS + 1:
		if index > 0 and j == 0:
			continue
		var t := (float(index) + float(j) / STEPS) / count
		var phase := _phase(a, b, t)
		for sample: float in WIDTH_SAMPLES:
			var arch := pow(maxf(0.0, cos(sample * PI * 0.5)), 0.86)
			var tone := clampf(0.12 + 0.71 * arch + 0.055 * sin(phase * 0.79 + sample), 0.0, 1.0)
			bed._v(surface(a, b, t, sample), SHADE.lerp(TOP, tone), Vector2(sample, t))
		if index > 0 or j > 0:
			bed._row(WIDTH_SAMPLES.size(), false, true)

## Place a few short leaves in the sheltered portions of the ridge. The three
## lengths and mass come from the original planting RNG draws at each site.
## This helper never draws from that RNG, preserving all later planting.
static func sprig(bed, a: Vector2, b: Vector2, index: int, count: int, seed: Vector4) -> void:
	var t := (float(index) + 0.40) / count
	var phase := _phase(a, b, t)
	_fuzz(bed, a, b, index, count, phase, seed)
	if sin(phase * 0.86) + 0.48 * sin(phase * 1.87) < -0.12:
		return
	var direction := (b - a).normalized()
	var side := Vector3(-direction.y, 0.0, -direction.x)
	var angle := atan2(side.z, side.x)
	var offset := 0.31 * sin(phase * 0.67)
	var root := surface(a, b, t, offset)
	root.y = maxf(-0.16, root.y) - 0.06
	bed.kind = 7.0
	bed.give = 0.10
	for j in 3:
		var length := Vector3(seed.y, seed.z, seed.w)[j] * (0.48 + 0.18 * seed.x)
		var base := root + side * (float(j) - 1.0) * 0.075
		var turn := angle + (float(j) - 1.0) * 0.84 + 0.27 * sin(phase * 0.73)
		var color: Color = [Color("798947"), Color("89934d"), Color("718343")][j]
		bed._blade(base, turn, length, 0.081, 0.65, 0.39, color)
	bed.kind = 8.0
	bed.give = 0.0

## The turf edge catches the light in scattered fans. The rich tips grow
## from the same crest as the broad shoots and don't enter the walk cycle.
static func _fuzz(bed, a: Vector2, b: Vector2, index: int, count: int, phase: float, seed: Vector4) -> void:
	bed.kind = 7.0
	bed.give = 0.0
	for group in 4:
		var angle := phase * 2.93 + group * 2.4 + seed.w
		var t := (index + (group + 0.5) * 0.25) / count
		var u := 0.51 * sin(angle * 0.75 + seed.z)
		var root := surface(a, b, t, u) - UP * 0.075
		if root.y < -0.096:
			continue
		var hair := 0.19 + 0.041 * sin(angle * 3.0 + seed.y)
		var tip := Color("879543").lerp(Color("bdd171"), 0.48 + 0.37 * cos(angle))
		for j in 4:
			var out := Vector3(cos(angle), 0, sin(angle))
			var base := root + out * (0.057 + 0.022 * j)
			var point := base + UP * hair + out * 0.055
			var side := out.cross(UP) * 0.053
			bed._tri(base - side, base + side, point, SHADE, SHADE, tip)
			angle += 2.39996
	bed.kind = 8.0
