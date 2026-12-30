extends "res://tests/sandboxed_test.gd"
## Check the actual porch planting calls, stem and crown meshes, and the
## placed creekstone against the triangulated bank. Unrelated planting is
## skipped so this can run without building the garden.

const BANK := preload("res://features/act_opening/bank_recovery.gd")
const TRAIL := preload("res://features/act_opening/field_trail.gd")
const HEARTS := [
	Vector4(21.10, 26.66, 4.91, 2.05), Vector4(23.53, 28.5, 4.82, 1.94),
	Vector4(22.3, 34.97, 4.16, 2.33), Vector4(23.1, 39.18, 5.9, 2.54),
	Vector4(22.81, 43.4, 4.52, 2.28), Vector4(29.2, 27.0, 5.18, 2.06),
	Vector4(32.66, 31.7, 5.46, 2.19), Vector4(33.5, 36.3, 5.4, 2.3),
	Vector4(32.98, 40.89, 4.84, 1.85), Vector4(32.8, 44.5, 6.65, 2.81),
	Vector4(28.1, 46.9, 6.71, 3.05), Vector4(24.2, 46.7, 5.94, 2.42),
]

class PorchFixture extends "res://features/hollow/trail/scenery/planting.gd":
	var samples: Array[Dictionary] = []
	var active := -1

	func _clover(base: Vector3, hub: Vector3, span: float, heading: float, detail := false, hero := false) -> void:
		active = samples.size()
		samples.append({"base": transform * (base * 0.01), "hub": transform * (hub * 0.01),
			"span": span * 0.2, "hearts": []})
		super._clover(base, hub, span, heading, detail, hero)
		active = -1

	func _twig(points: Array, radii: Array, base: Color, end: Color, sides := 7) -> void:
		var first := count
		super._twig(points, radii, base, end, sides)
		if active < 0 or not is_equal_approx(kind, 1.0):
			return
		var vertices: PackedVector3Array = st.commit_to_arrays()[Mesh.ARRAY_VERTEX]
		var start := Vector3.ZERO
		var tip := Vector3.ZERO
		var clear := true
		for side in sides:
			start += transform * vertices[first + side]
			tip += transform * vertices[first + (points.size() - 1) * sides + side]
		for i in range(first, count):
			var p := transform * vertices[i]
			if p.x >= 18.0 and p.x <= 27.0 and p.y >= 2.2 and p.y <= 4.2 and absf(p.z + 31.0) < 0.7:
				clear = false
			# The walking-floor slab is 3.10 m across. Include the lens at
			# (32.91, 3.42, -36.62) and clearance behind both shoulders.
			if p.x >= 31.0 and p.x <= 34.75 and p.y >= 2.20 and p.y <= 3.95 and absf(p.z + 35.4) < 1.69:
				clear = false
		samples[active]["root_ring"] = start / float(sides)
		samples[active]["tip_ring"] = tip / float(sides)
		samples[active]["path_clear"] = clear

	func _heart(hub: Vector3, direction: Vector3, span: float, lift: float, color: Color, detail: bool) -> void:
		if active < 0:
			return
		var crown: Dictionary = {"hub": transform * (hub * 0.01)}
		# Build the two closest crowns in full. Other crowns retain their
		# authored attachment point without uploading their detailed leaves.
		if active < 2:
			var first := count
			super._heart(hub, direction, span, lift, color, detail)
			var vertices: PackedVector3Array = st.commit_to_arrays()[Mesh.ARRAY_VERTEX]
			var nearest := INF
			var reach := 0.0
			for i in range(first, count):
				var p := transform * vertices[i]
				nearest = minf(nearest, p.distance_to(crown.hub))
				reach = maxf(reach, Vector2(p.x - crown.hub.x, p.z - crown.hub.z).length())
			crown["nearest"] = nearest
			crown["reach"] = reach
		(samples[active]["hearts"] as Array).append(crown)

	func _seed(p: Vector3, radii: Vector3, base: Color, top: Color) -> void:
		if active >= 0 and active < 2:
			super._seed(p, radii, base, top)

	# The rest of the porch builder still runs, without its unrelated meshes.
	func _canopy(_label: String) -> void: pass
	func _pause_if_due() -> void: pass
	func _cluster(_at: Vector2, _height: float) -> void: pass
	func _posy(_p: Vector3, _size: float, _pink: bool) -> void: pass
	func _blade(_base: Vector3, _a: float, _length: float, _width: float, _reach: float, _curl: float, _tint: Color) -> void: pass
	func _plant(_label: String) -> MeshInstance3D: return null
	func _v(p: Vector3, color: Color, uv := Vector2.ZERO) -> void:
		if active >= 0:
			super._v(p, color, uv)
	func _row(sides: int, closed := true, reverse := false) -> void:
		if active >= 0:
			super._row(sides, closed, reverse)
	func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		if active >= 0:
			super._tri(a, b, c, ca, cb, cc)

class DoorFixture extends "res://features/hollow/trail/garden.gd":
	func _place(scene: PackedScene, at: Vector3, size: Vector3, yaw: float) -> void:
		if scene == STONE:
			super._place(scene, at, size, yaw)

var failures := 0
var bank
var offset := Vector3.ZERO

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)

# Match the two triangles in BankRecovery._build_bank, not just the
# continuous height function between its 0.7-unit samples.
func _ground(p: Vector3) -> float:
	var q := (p + offset) / 20.0
	var x := -35.0 + floorf((q.x + 35.0) / 0.7) * 0.7
	var z := -35.0 + floorf((q.z + 35.0) / 0.7) * 0.7
	var u := (q.x - x) / 0.7
	var v := (q.z - z) / 0.7
	var a: float = bank._ground_height(x, z)
	var b: float = bank._ground_height(x + 0.7, z)
	var c: float = bank._ground_height(x, z + 0.7)
	var d: float = bank._ground_height(x + 0.7, z + 0.7)
	var h := a + (b - a) * u + (c - a) * v
	if u + v > 1.0:
		h = d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
	return h * 20.0 - offset.y

func _check_heart(sample: Dictionary, i: int) -> void:
	var mark: Vector4 = HEARTS[i]
	var base: Vector3 = sample.base
	var hub: Vector3 = sample.hub
	var expected_hub := Vector3(mark.x + signf(27.0 - mark.x) * 0.702, 2.2 + mark.z, -mark.y + 0.18)
	var label := "Porch clover %d" % i
	var root_depth := 38.4 if i == 7 else mark.y
	_check(Vector2(base.x - mark.x, base.z + root_depth).length() < 0.025
		and hub.distance_to(expected_hub) < 0.035, label + " keeps its authored crown")
	var clearance := base.y - _ground(base)
	_check(clearance >= -0.85 and clearance <= -0.025, label + " is rooted below the actual bank (%.3f m)" % clearance)
	if not _check_sample(sample, label):
		return
	var root_ring: Vector3 = sample.root_ring
	var tip_ring: Vector3 = sample.tip_ring
	_check(root_ring.distance_to(base) < 0.002 and tip_ring.distance_to(hub) < 0.002,
		label + " real stem rings meet root and crown")
	_check(bool(sample.path_clear), label + " stem leaves the walking lane clear")
	for crown: Dictionary in sample.hearts:
		_check((crown.hub as Vector3).distance_to(hub) < 0.002, label + " leaf joins the crown")
		if i < 2:
			_check(float(crown.nearest) < 0.035 and float(crown.reach) > 0.70 * float(sample.span)
				and float(crown.reach) < 1.5 * float(sample.span), label + " real leaf reaches out from its hub")

func _check_sample(sample: Dictionary, label: String) -> bool:
	var ok := sample.has("root_ring") and sample.has("tip_ring") and (sample.hearts as Array).size() == 3
	_check(ok, label + " has a real stem and three crowns")
	return ok

func _run() -> void:
	var trail := TRAIL.new()
	var seat: Vector3 = trail.mini_point(220, 55, 0)
	offset = seat - trail.mini_point(0, 0, 0)
	trail.free()
	bank = BANK.new()
	# The lightweight sampler never calls setup(), which normally parents
	# these two nodes. Own them here so the fixture leaves no orphan nodes.
	bank.add_child(bank._wisp)
	bank.add_child(bank._thought)
	var bed := PorchFixture.new()
	root.add_child(bed)
	bed._place_bed(2.2)
	await bed._sunrise()
	_check(bed.samples.size() == HEARTS.size(), "All twelve authored porch clovers are present")
	for i in mini(bed.samples.size(), HEARTS.size()):
		_check_heart(bed.samples[i], i)
	bed.free()
	var door := DoorFixture.new()
	root.add_child(door)
	door._frame_door()
	var stones := door.find_children("*", "MeshInstance3D", true, false)
	if not stones.is_empty():
		var stone := stones[0] as MeshInstance3D
		var bounds := stone.global_transform * stone.mesh.get_aabb()
		var lane := AABB(Vector3(18, 2.2, -31.6), Vector3(9, 2.0, 1.2))
		_check(not bounds.intersects(lane), "The creekstone leaves the walking lane clear")
		_check(bounds.end.y >= 2.50 and bounds.end.y <= 2.85, "The creekstone keeps a low mossy crown")
		var lowest_gap := INF
		var buried := 0
		for surface in stone.mesh.get_surface_count():
			var vertices: PackedVector3Array = stone.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				var p := stone.global_transform * vertex
				if p.y > 0.8:
					continue
				var gap := p.y - _ground(p)
				lowest_gap = minf(lowest_gap, gap)
				if gap < 0.0:
					buried += 1
		_check(lowest_gap < -0.025 and buried > 0, "Actual creekstone vertices enter the bank (%.3f m)" % lowest_gap)
	else:
		_check(false, "The actual creekstone is present")
	door.free()
	bank.free()
	print("HOLLOW_PORCH_ANCHORS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
