extends "res://levels/act_i/layout/first_clover/woodland.gd"
## Reuse Act I's flower, fan, mushroom and clover builders. Each elevated
## patch has its own soil datum so a stem still flexes around its roots.
const VERGE := preload("res://features/hollow/trail/scenery/verge.gd")

# Pause between plants, never between the vertices of a surface.
# In particular each named mesh still gets a single normals pass.
var _garden: Node
var _normals := -1

# Only the sealed vertex stream goes to the pool. No node, GPU resource
# or random state is touched by the task. Reparenting may leave the tree
# mid-batch, so join exactly once and keep the result on this SurfaceTool.
func _join_normals() -> void:
	if _normals >= 0:
		WorkerThreadPool.wait_for_task_completion(_normals)
		_normals = -1

func _exit_tree() -> void:
	_join_normals()

func _canopy(label: String) -> void:
	if not _garden or _garden._until == 0:
		_plant(label)
		return
	_normals = WorkerThreadPool.add_task(st.generate_normals.bind(false), false, "Hollow clover normals")
	if _normals < 0:
		_plant(label)
		return
	while _normals >= 0 and _garden._until != 0 and not WorkerThreadPool.is_task_completed(_normals):
		await _garden.next_batch
	_join_normals()
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = _commit_mesh()
	item.material_override = pigment
	item.extra_cull_margin = 0.25
	add_child(item)

func _pause_if_due() -> void:
	if _garden and _garden.batch_due():
		await _garden.next_batch

func _place_bed(elevation: float) -> void:
	position.y = elevation
	scale = Vector3.ONE * 20.0
	pigment.shader = GREEN
	pigment.set_shader_parameter("origin", global_position)
	pigment.set_shader_parameter("cm", 5.0)
	pigment.set_shader_parameter("part_bells", true)
	rng.seed = 4811 + int(elevation * 100.0)

func plant(source: Node3D, elevation: float, garden: Node = null) -> void:
	_garden = garden
	_place_bed(elevation)
	if elevation > 1.8:
		await _court()
		await _hazel_turn()
	else:
		await _margins()
		await _sod()
	_hedges(source, elevation > 1.8)
	if elevation > 1.8:
		await _sunrise()
	_garden = null

func follow(feet: Vector3) -> void:
	pigment.set_shader_parameter("foot", to_local(feet) * 100.0)

func _margins() -> void:
	# Tall, cupped leaves frame the ascent, then open into a pool of sky
	# over the narrow branch. The return paths on the east stay clear.
	_start(1.0, 0.68)
	for mark in [[-4.6, 3.8, 4.2, 1.92, 4.1], [5.84, 6.7, 5.0, 2.47, 2.7],
			[-6.6, 8.8, 6.2, 3.48, 1.0], [-6.3, 14.1, 4.7, 2.00, 0.4],
			[6.9, 15.3, 5.5, 2.55, 0.6], [-6.0, 17.4, 5.3, 2.24, 4.0],
			[7.9, 27.3, 5.6, 2.31, 1.7], [-7.5, 30.3, 6.8, 3.68, 3.4]]:
		var base := Vector3(mark[0], 0, -float(mark[1])) * 5.0
		var top := base + Vector3(-signf(base.x) * 0.86, mark[2], 0.15) * 5.0
		_clover(base, top, mark[3] * 5.0, mark[4], true)
		await _pause_if_due()
	await _canopy("CloverCanopies")
	await _pause_if_due()
	_start(5.0, 0.6)
	for place: Vector2 in [Vector2(2.7, 3.2), Vector2(-3.12, 6.3), Vector2(-2.24, 11.4),
			Vector2(-3.82, 13.5), Vector2(-2.95, 16.8), Vector2(4.86, 12.3), Vector2(-4.7, 28.5)]:
		_cluster(place, 11.2)
		await _pause_if_due()
	_plant("BellGroups")
	await _pause_if_due()
	_start(9.0, 0.0)
	for site: Vector2 in [Vector2(-2.57, 4.85), Vector2(2.91, 5.9), Vector2(-2.26, 9.76),
			Vector2(-1.66, 14.86), Vector2(1.89, 15.23), Vector2(-2.95, 27.27)]:
		var hub := Vector3(site.x, 0, -site.y) * 5.0
		_toadstool(hub, 3.94, 2.6, site.y)
		_toadstool(hub + Vector3(-1.23, 0, 2.15), 2.46, 1.91, site.y * 3.1)
		await _pause_if_due()
	_plant("RustCaps")
	await _pause_if_due()
	_start(5.0)
	for place: Vector2 in [Vector2(-1.28, 2.95), Vector2(1.43, 3.61), Vector2(-1.19, 10.63),
			Vector2(-1.89, 12.54), Vector2(0.91, 13.28), Vector2(1.78, 14.88),
			Vector2(-2.41, 17.9), Vector2(-3.12, 27.96), Vector2(3.2, 29.42)]:
		_posy(Vector3(place.x, 0, -place.y) * 5.0, rng.randf_range(0.75, 1.16), place.x < 0)
		await _pause_if_due()
	_plant("CreekSorrel")
	await _pause_if_due()

func _cluster(at: Vector2, height: float) -> void:
	var root := Vector3(at.x, 0, -at.y) * 5.0
	var turn := rng.randf_range(0.0, TAU)
	for i in 3:
		_bell(root + _dir(turn + i * 2.09) * 0.92, turn + 1.4 * i, height * (1.0 - 0.18 * i))

func _sod() -> void:
	# The upper landing planes stay clear. Along the faces, thin roots
	# follow folds in the soil and tufts spill over the lip in clusters.
	_start(8, 0.0)
	for place: Vector4 in [
			Vector4(4, 1.10, -2.15, 2.15), Vector4(7, 2.20, -1.8, 1.8),
			Vector4(7.25, 2.20, 1.8, 4.2), Vector4(-9.95, 2.20, -1.8, 1.8),
			Vector4(15.55, 2.20, -1.8, 1.8), Vector4(15.60, 2.20, 1.8, 4.2),
			Vector4(-19.0, 2.20, -1.8, 1.8), Vector4(26.75, 2.20, -2.35, 2.35),
			Vector4(30.5, 2.20, 2.36, 4.80), Vector4(30.5, 2.20, -4.80, -2.36)]:
		var sign_z := signf(place.x)
		var offset := Vector3(0, 0, sign_z)
		for i in ceili((place.w - place.z) * 3.7):
			var x := place.z + 0.26 * i + rng.randf_range(0.0, 0.15)
			# The last landing is also the place to look up into the crown.
			# Leave its central lip clear for the low, forward camera orbit.
			if absf(x) < 0.73 or (is_equal_approx(place.x, 26.75) and absf(x) < 1.82):
				continue
			var lip := Vector3(x, place.y - 0.08, -absf(place.x)) * 5.0 + offset * 0.31
			var mass := rng.randf_range(0.53, 1.12)
			kind = 8.0
			# A low cushion of turf bridges the edge. Thin leaves hang below it
			# in loose groups, exposing the soil between the roots.
			_seed(lip, Vector3(1.03, 0.29, 0.72) * mass, Color("284120"), Color("8b9d42"))
			kind = 7.0
			for j in 3:
				_blade(lip + Vector3(0.18 * j, 0.28, 0), i + j * 2.1, mass * 0.81, 0.072, 0.56, 0.23, Color("c4c946"))
			for j in 3:
				var hanging := lip + Vector3((j - 1) * 0.31, 0.02, sign_z * 0.30)
				var facing := sign_z * PI * 0.5 + (j - 1) * 0.48 + 0.22 * sin(i * 2.1)
				_blade(hanging, facing, (0.91 + 0.24 * sin(i + j)) * mass, 0.095,
					0.62, 1.22, Color("859a3b") if j % 2 else Color("a2af46"))
			if i % 3 == 0:
				kind = 9.0
				var tail := lip + offset * 0.38
				_twig([tail, tail + Vector3(0.15, -0.75, 0), tail + Vector3(0.21, -1.42, 0.02 * sign_z),
					tail + Vector3(-0.03, -2.22, 0.03 * sign_z), tail + Vector3(0.03, -3.10 * mass, 0)],
					[0.14, 0.12, 0.085, 0.05, 0.012], Color("62472d"), Color("8d693d"), 6)
		await _pause_if_due()
	_plant("HangingTurf")
	await _pause_if_due()
	_start(8, 0.0)
	for s: float in [-1.0, 1.0]:
		# The tendrils sit on either side of the swing, leaving its silhouette open.
		for i in 8:
			var x := 3.05 + 0.36 * i
			var root := Vector3(s * x, 5.57 - 0.065 * x * x, -22.06) * 5.0
			var length := rng.randf_range(1.6, 4.8)
			kind = 1.0
			_twig([root + Y * 4.5 + Vector3.FORWARD * 1.85, root, root - Y * length], [0.18, 0.12, 0.03],
				Color("496024"), Color("a4ae46"), 5)
			kind = 8.0
			for j in 4:
				var tip := root - Y * length * j * 0.285 + Vector3(0.31 if j % 2 else -0.31, 0, 0.13)
				_seed(tip, Vector3(0.46, 0.31, 0.16), Color("3b6229"), Color("a6bb40"))
		# Small bent blades instead of billboard rushes in the shallows.
		kind = 4.0
		give = 0.60
		for i in 8:
			var reed := Vector3(s * rng.randf_range(4.43, 4.65), 0.04, -rng.randf_range(19.4, 26.4)) * 5.0
			for j in 5:
				_blade(reed, j * 2.38, rng.randf_range(3.0, 6.1), 0.16, 0.37, 0.17, Color("9ab748"))
		give = 0.0
		await _pause_if_due()
	_plant("CreekTendrils")
	await _pause_if_due()

func _court() -> void:
	_start(5.0)
	for mark: Vector2 in [Vector2(-1.44, 7.44), Vector2(-1.46, 9.31), Vector2(1.42, 9.68),
			Vector2(-1.49, 16.12), Vector2(-1.39, 18.48), Vector2(1.47, 18.57),
			Vector2(1.94, 27.34), Vector2(-1.87, 28.06), Vector2(1.96, 30.03),
			Vector2(-1.98, 30.29), Vector2(-4.93, 36.68), Vector2(4.83, 36.75)]:
		_posy(Vector3(mark.x, 0.04, -mark.y) * 5.0, rng.randf_range(0.58, 0.89), mark.y < 18.7)
		await _pause_if_due()
	_plant("LipFlowers")
	await _pause_if_due()
	_start(5.0, 0.74)
	for place: Vector2 in [Vector2(-5.42, 36.49), Vector2(-4.51, 37.25), Vector2(4.32, 37.78),
			Vector2(5.83, 36.67), Vector2(-3.91, 36.41)]:
		_cluster(place, rng.randf_range(8.6, 13.8))
		await _pause_if_due()
	_plant("WelcomeBells")
	await _pause_if_due()
	_start(9.0, 0.0)
	for i in 7:
		var x := -3.9 + 0.28 * i if i < 3 else 3.0 + 0.31 * (i - 3)
		_toadstool(Vector3(x, 0.0, -36.12 - 0.16 * sin(i)) * 5.0,
			rng.randf_range(1.48, 2.26), rng.randf_range(1.16, 1.62), i * 3.6)
		await _pause_if_due()
	_plant("RingOfCaps")
	await _pause_if_due()
	_start(8, 0.0)
	for side: float in [-1.0, 1.0]:
		for i in 22:
			var x := side * (0.51 + 0.225 * i)
			var here := Vector3(x, 0.02, -36.31 - 0.28 * cos(i * 0.67)) * 5.0
			_seed(here, Vector3(1.90, 1.12, 2.0) * rng.randf_range(0.68, 1.35),
				Color("23361b"), Color("889f31"))
		await _pause_if_due()
	_plant("ButtressMoss")
	await _pause_if_due()

func _hazel_turn() -> void:
	_start(1.0, 0.68)
	for place in [[6.3, 35.72, 3.78, 1.8], [9.5, 37.2, 4.32, 1.65],
			[12.34, 37.48, 3.4, 1.41], [15.07, 37.32, 4.1, 1.68],
			[18.85, 35.6, 4.3, 2.10], [20.34, 36.26, 5.04, 2.16],
			[17.06, 26.95, 4.8, 1.68], [13.5, 27.59, 3.6, 1.78], [7.7, 29.65, 4.2, 1.63]]:
		var base := Vector3(place[0], -1.1, -float(place[1])) * 5.0
		var top := base + Vector3(-0.17, place[2] + 1.1, 0.16 * sin(base.x)) * 5.0
		_clover(base, top, place[3] * 5.0, base.z * 3.1, true)
		await _pause_if_due()
	await _canopy("TeaShade")
	await _pause_if_due()
	_start(5.0, 0.65)
	for p: Vector2 in [Vector2(5.36, 34.68), Vector2(8.38, 35.06), Vector2(13.65, 35.93),
			Vector2(17.43, 36.19), Vector2(16.12, 36.97), Vector2(16.91, 28.08), Vector2(8.00, 30.9)]:
		_cluster(p, rng.randf_range(5.3, 9.1))
		await _pause_if_due()
	_plant("UnderBells")
	await _pause_if_due()
	_start(5.0, 0.44)
	for p: Vector2 in [Vector2(5.5, 31.31), Vector2(6.28, 31.31), Vector2(7.9, 34.14),
			Vector2(9.73, 34.38), Vector2(10.6, 29.28), Vector2(13.34, 30.21), Vector2(14.57, 34.32),
			Vector2(16.9, 33.51), Vector2(17.18, 33.68), Vector2(17.63, 31.04), Vector2(15.02, 29.31)]:
		_posy(Vector3(p.x, 0.01, -p.y) * 5.0, rng.randf_range(0.62, 1.16), p.x > 14.0)
		await _pause_if_due()
	_plant("Stitchwort")
	await _pause_if_due()
	_start(8.0, 0.0)
	for i in 86:
		var row := 0 if i < 20 else 1 if i < 41 else 2 if i < 61 else 3
		var x := 4.93 + (i % 20) * 0.26 if row < 2 else 10.07 + (i % 21) * 0.385
		var d := float([31.1, 34.41, 36.08, 28.98][row]) + 0.083 * sin(i * 0.75)
		var size := rng.randf_range(0.55, 1.32)
		var here := Vector3(x, -0.06, -d) * 5.0
		_seed(here, Vector3(1.5, 1.11, 1.25) * size, Color("263714"), Color("8eae42"))
		for j in 4:
			_blade(here, j * 2.35, rng.randf_range(0.7, 1.94), 0.1, 0.36, 0.1, Color("9bbb59"))
		await _pause_if_due()
	_plant("FeltVerge")
	await _pause_if_due()
	_start(9.0, 0.0)
	for i in 9:
		var root := Vector3(13.85 + i * 0.44, 0, -35.8 + sin(i * 0.85) * 0.18) * 5.0
		_toadstool(root, rng.randf_range(1.4, 2.8), rng.randf_range(0.88, 1.93), i * 1.49)
		await _pause_if_due()
	_plant("PotterCaps")
	await _pause_if_due()

func _sunrise() -> void:
	# Preserve all of the old variation upstream. Shade leaves lift away
	# from the low approach, flowers follow the inside turn to her door.
	rng.seed = 592745
	_start(1.0, 0.68)
	for w in [[21.10,26.66,4.91,2.05], [23.53,28.5,4.82,1.94], [22.3,34.97,4.16,2.33],
			[23.1,39.18,5.9,2.54],[22.81,43.4,4.52,2.28],[29.2,27.0,5.18,2.06],
			[32.66,31.7,5.46,2.19],[33.5,36.3,5.4,2.3,38.4],[32.98,40.89,4.84,1.85],
			[32.8,44.5,6.65,2.81],[28.1,46.9,6.71,3.05],[24.2,46.7,5.94,2.42]]:
		var point := Vector3(w[0], 0, -float(w[1])) * 5.0
		var hub := point + Vector3(signf(27.0-w[0]) * 3.51, float(w[2]) * 5.0, 0.9)
		# At the Glen gate, put the root on the bank behind the bellflowers.
		# The extra depth bends the stem away from the walk and its return
		# view without disturbing the three hearts that shade the crossing.
		if w.size() == 5:
			point.z = -float(w[4]) * 5.0
		# The crowns frame the porch, but their roots stand off the terrace.
		# Bury each stem below the lowest slope triangle at these twelve marks.
		point.y = (-0.32 - 2.20) * 5.0
		_clover(point, hub, float(w[3]) * 5.0, rng.randf_range(0, TAU), true)
		await _pause_if_due()
	await _canopy("PorchShade")
	await _pause_if_due()
	_start(5.0, 0.62)
	for p in [Vector2(21.87, 28.76), Vector2(22.1, 33.93), Vector2(24.6, 29.25),
			Vector2(22.2, 38.4), Vector2(31.77, 34.18), Vector2(31.96, 39.88), Vector2(30.68, 45.84)]:
		_cluster(p, rng.randf_range(5.8, 10.6))
		await _pause_if_due()
	_plant("EveningBells")
	await _pause_if_due()
	_start(9.0, 0.0)
	for p in [Vector2(18.68, 30.02), Vector2(21.47, 32.16), Vector2(23.25, 32.02),
			Vector2(25.35, 30.43), Vector2(28.16, 33.7), Vector2(28.23, 33.95),
			Vector2(24.34, 35.17), Vector2(25.54, 37.75), Vector2(25.65, 39.81),
			Vector2(28.20, 39.78), Vector2(28.43, 39.73), Vector2(30.81, 38.68),
			Vector2(30.93, 41.93), Vector2(24.4, 44.9), Vector2(29.8,45.11)]:
		_posy(Vector3(p.x, 0.01, -p.y) * 5.0, rng.randf_range(0.61, 1.19), true)
		await _pause_if_due()
	_plant("ThreadsOfLight")
	await _pause_if_due()
	_start(8.0, 0.0)
	for mark: Vector4 in [Vector4(18,29.66,31.5,29.66),Vector4(18,32.34,24,32.34),
			Vector4(23.96,32.43,23.96,45.47),Vector4(23.98,45.55,31.52,45.55),
			Vector4(31.53,29.77,31.53,45.40)]:
		var a := Vector2(mark.x, mark.y)
		var b := Vector2(mark.z, mark.w)
		var count := ceili(a.distance_to(b) * 3.11)
		# Preserve the four original draws per plot. Join the moss first,
		# then grow individual shoots so they never interrupt the strip.
		var samples := PackedVector4Array()
		for i in count:
			samples.append(Vector4(rng.randf_range(0.59, 1.29), rng.randf_range(0.7, 1.95),
				rng.randf_range(0.7, 1.95), rng.randf_range(0.7, 1.95)))
			VERGE.row(self, a, b, i, count)
			await _pause_if_due()
		for i in count:
			VERGE.sprig(self, a, b, i, count, samples[i])
			await _pause_if_due()
	_plant("Verge")
	await _pause_if_due()

func _hedges(source: Node3D, high: bool) -> void:
	# Share First Clover geometry, including the root pivots, UVs and
	# vertex pigment. All positions are seeded; stepping back is stable.
	if high:
		var tufts: Array[Transform3D] = []
		for mark in [[1.58, 7.11, 9.91], [1.58, 15.73, 18.91], [2.15, 26.92, 30.42]]:
			for i in 23:
				var d := rng.randf_range(mark[1], mark[2])
				var x := float(mark[0]) * (-1.0 if i % 2 == 0 else 1.0)
				if x > 0 and ((d > 7.25 and d < 9.0) or (d > 15.6 and d < 17.0)):
					continue
				tufts.append(_site(Vector3(x + rng.randf_range(-0.10, 0.09), 0.01, -d) * 5.0,
					rng.randf_range(0.18, 0.44), rng.randf() * TAU))
		_patch(source, "Sedge2", tufts)
		return
	for group in 3:
		var grass: Array[Transform3D] = []
		var shade: Array[Transform3D] = []
		var curls: Array[Transform3D] = []
		for j in 91:
			var side := -1.0 if j % 2 == 0 else 1.0
			var d := rng.randf_range(4.0, 46.0)
			var x := rng.randf_range(7.8, 13.4) * side
			if x > 0 and d > 26.4 and d < 38.4:
				x += 27.1
			grass.append(_site(Vector3(x, -0.50, -d) * 5.0, rng.randf_range(1.28, 3.05), j * 1.23))
			if j % 3 == 0:
				shade.append(_site(Vector3(x + side * 2.36, -0.52, -d) * 5.0,
					rng.randf_range(1.2, 2.66), j * 2.43))
			if j < 27:
				var foot := Vector3(side * rng.randf_range(5.22, 6.93), 0.01, -d)
				if foot.x > 0 and d > 28 and d < 37.5:
					foot.x += 29.2
				if d > 18 and d < 28:
					foot.y = 0.92
				curls.append(_site(foot * 5.0, rng.randf_range(0.69, 1.77), j * 2.5))
		_patch(source, "Woodrush" + str(group), grass)
		_patch(source, "OuterClover" + str(group), shade)
		_patch(source, "Fern" + str(group), curls)

static func court_site(site: Transform3D, shape: AABB, bed: Transform3D, salt: int) -> Transform3D:
	# The tall clovers beside the western bough can reach across the bridge.
	# Move only those plants whose crowns enter the courtyard's viewing space.
	var root := bed * site.origin
	if root.x > -4.0 or root.x < -21.0 or root.z > -25.0 or root.z < -42.0:
		return site
	var bounds := (bed * site) * shape
	var court := AABB(Vector3(-8.15,3.0,-38.0), Vector3(6.3,6.3,8.9))
	if not bounds.intersects(court):
		return site
	var west := -8.65 - 0.55 * (0.5 + 0.5 * sin(float(salt) * 2.39996))
	var shifted := site
	shifted.origin += bed.basis.inverse() * Vector3(west - bounds.end.x,0,0)
	return shifted

## Give the sprung camera room to pass behind the loom. Tall rushes on
## the far side can reach several metres beyond their roots. Move only
## overhangs, keeping their height, seed, bend, and the edge of the bed.
static func loom_site(site: Transform3D, shape: AABB, bed: Transform3D, salt: int) -> Transform3D:
	var root := bed * site.origin
	if root.x < 4.0 or root.x > 21.0 or root.z > -37.5:
		return site
	var bounds := (bed * site) * shape
	var room := AABB(Vector3(8.35, 2.26, -38.53), Vector3(7., 3.65, 5.52))
	if not bounds.intersects(room):
		return site
	var margin := .31 + .32 * (1. + sin(float(salt) * 2.39996))
	var shifted := site
	shifted.origin += bed.basis.inverse() * Vector3(0, 0, room.position.z - margin - bounds.end.z)
	return shifted

func _patch(source: Node3D, label: String, sites: Array[Transform3D]) -> void:
	var original := source.get_node(label) as MultiMeshInstance3D
	var bundle := MultiMesh.new()
	bundle.transform_format = MultiMesh.TRANSFORM_3D
	bundle.mesh = original.multimesh.mesh
	bundle.instance_count = sites.size()
	for i in sites.size():
		var site := sites[i]
		if label.begins_with("OuterClover") or label.begins_with("Woodrush"):
			site = court_site(site, bundle.mesh.get_aabb(), transform, i)
			site = loom_site(site, bundle.mesh.get_aabb(), transform, i)
		bundle.set_instance_transform(i, site)
	var patch := MultiMeshInstance3D.new()
	patch.name = label
	patch.material_override = pigment
	patch.multimesh = bundle
	patch.extra_cull_margin = 0.25
	add_child(patch)
