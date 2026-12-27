extends "res://tests/sandboxed_test.gd"
## Focused checks for the ride's deferred scenery. No terrain import, frame
## waits, input, global random stream or assumptions about the host's speed.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_woodland()
	quit(1 if failures else 0)

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)
	return ok

const WOOD := preload("res://levels/act_i/sunlit_hollow/hollow_woodland.gd")
const LEGACY := preload("res://levels/act_i/sunlit_hollow/art_direction/Botany/Clover.gd")
const REACH := preload("res://levels/act_i/sunlit_hollow/reach.gd")

# Take the complete placement stream, but skip tessellating hundreds of
# thousands of vertices for the out-of-view beds. Terrain is a known plane.
class Survey extends Node:
	const TRAIL := preload("res://features/act_opening/field_trail.gd").TRAIL
	var trail
	var data
	func get_height(point: Vector3) -> float:
		return point.x * 0.001 - point.z * 0.004

class Recorder extends "res://levels/act_i/sunlit_hollow/hollow_woodland.gd":
	var beds := []
	func clover_bed(records):
		if batch_due():
			await next_batch
		beds.append([records, reach.beds.size(), reach.rng.state])

func _own_wood(wood) -> void:
	# mount normally adopts these two nodes before its first suspension.
	wood.add_child(wood.foliage)
	wood.add_child(wood.daisies)
	wood.clover_mat = StandardMaterial3D.new()

# Outside mount, no frame callback can refresh the deadline. Each signal
# therefore permits exactly one expired slice. An eager call must finish
# before the very first signal. Bound the loop even if a continuation jams.
func _steps(wood, action: Callable, gradual: bool, deadline := 0) -> int:
	wood.building = gradual
	wood._slice_end_usec = deadline
	action.call()
	var steps := 0
	while wood.next_batch.has_connections() and steps < 4096:
		steps += 1
		wood.next_batch.emit()
	return steps

func _placements(gradual: bool) -> Array:
	var wood := Recorder.new()
	_own_wood(wood)
	wood.opening = Survey.new()
	wood.opening.trail = wood.opening
	wood.add_child(wood.opening)
	var terrain := Survey.new()
	terrain.name = "Terrain"
	terrain.data = terrain
	wood.opening.add_child(terrain)
	wood.reach = REACH.new()
	wood.reach.setup(wood)
	var grove := _steps(wood, wood.woodland_colonies, gradual)
	var trail := _steps(wood, wood.reach.undergrowth, gradual)
	_check((grove >= 10 and trail >= 62 and maxi(grove, trail) < 4096) if gradual
		else (grove == 0 and trail == 0), "Grove and trail finish in the requested mode")
	var intact: bool = wood.beds.size() == 72 and wood.reach.beds.size() >= 62 and wood.reach.beds.size() <= 186
	for i in wood.beds.size():
		intact = intact and wood.beds[i][0].size() == (7 if i < 10 else 6)
	if intact:
		# Anchor the original log colonies, independently of the scheduling path.
		for marker in [[0, -1.92, -1.52], [9, 0.07, 3.76]]:
			var base := Vector3(115, 0, -2) - Vector3(1, 0, 2).normalized() * 0.62
			base += Vector3(0.908, 0, 0.419) * marker[1] + Vector3(0.419, 0, -0.908) * marker[2]
			base.y = terrain.get_height(base) - 0.03
			var actual: Vector3 = wood.beds[marker[0]][0][0][0]
			intact = intact and actual.is_equal_approx(base)
	_check(intact, "Original log marks and all 442 clovers across both sides of the trail")
	var result := [wood.beds, wood.fern_sets, wood.shrub_sets, wood.reach.beds, wood.reach.rng.state]
	wood.free()
	return result

func _legacy_surface(records: Array, tier: int) -> ArrayMesh:
	var original := LEGACY.new()
	original.tier = tier
	for record in records:
		original.stalk(record[0], record[1], record[2], record[3])
		for blade in record[4]:
			original.heart(record[1], blade[0], blade[1], blade[2])
	return original.finish()

func _compare_surface(original: ArrayMesh, mesh: ArrayMesh, label: String) -> void:
	if not _check(mesh != null and mesh.get_surface_count() == 1 and mesh.get_aabb() == original.get_aabb()
			and mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES
			and mesh.surface_get_format(0) == original.surface_get_format(0), label + " bounds and format"):
		return
	var before := original.surface_get_arrays(0)
	var after := mesh.surface_get_arrays(0)
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR,
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		if before[channel] == null or before[channel] != after[channel]:
			_check(false, "%s changed mesh channel %s" % [label, channel])

func _check_beds(placements: Array) -> void:
	var woods := [WOOD.new(), WOOD.new()]
	for wood in woods:
		_own_wood(wood)
	var count := 0
	var elapsed := [0, 0, 0]
	for size in [6, 27, 1, 6]:
		var records := []
		for j in size:
			records.append(placements[10 + floori((count + j) / 6.0)][0][(count + j) % 6])
		count += size
		var start := Time.get_ticks_usec()
		var originals := []
		for tier in 3:
			originals.append(_legacy_surface(records, tier))
		elapsed[2] += Time.get_ticks_usec() - start
		for mode in 2:
			var wood = woods[mode]
			start = Time.get_ticks_usec()
			var steps := _steps(wood, wood.clover_bed.bind(records), mode == 1)
			elapsed[mode] += Time.get_ticks_usec() - start
			_check((steps >= size * 3 and steps < 4096) if mode else steps == 0,
				"%d clovers, gradual=%d, %d yields" % [size, mode, steps])
			if not _check(wood.foliage.totals[0] == count, "Exactly one complete bed published"):
				continue
			var batch: Array = wood.foliage.batches[-1]
			_check(batch[0].size() == 3 and batch[2] == [Transform3D.IDENTITY]
				and is_equal_approx(batch[3][0][1], 0.165) and batch[5] == 0 and batch[6] == size,
				"Three levels share the original LOD target, origin and plant count")
			for tier in 3:
				_compare_surface(originals[tier], batch[0][tier].mesh, "%d stems, tier %d" % [size, tier])
	print("WOODLAND us for 40 plants, eager/sliced/reference geometry: ", elapsed)
	var sliced = woods[1]
	var action: Callable = sliced.clover_bed.bind([placements[10][0][0]])
	_check(_steps(sliced, action, true, Time.get_ticks_usec() + 60_000_000) == 0
		and sliced.foliage.totals[0] == 41, "A spare budget does not cost an extra frame")
	for wood in woods:
		wood.free()

func _check_pollen() -> void:
	var wood := WOOD.new()
	_own_wood(wood)
	wood.scene = wood
	wood.rays = ShaderMaterial.new()
	wood.rays.shader = Shader.new()
	wood.rays.shader.code = "shader_type spatial; uniform float phase;"
	var quad := QuadMesh.new()
	for i in 32:
		var mote := MeshInstance3D.new()
		mote.mesh = quad
		wood.add_child(mote)
		wood.motes.append([mote, Vector3(i, 1, 0), i * 0.41, 0.036])
	var pool := []
	var valid := true
	for landing in 5:
		wood.center_hit = Vector3(115 + landing, 0, -2)
		wood.landing_at = 3.0 * landing
		wood.release_pollen()
		if wood.motes.size() != 64 or wood.get_child_count() != 66:
			valid = false
			break
		for i in 32:
			var row: Array = wood.motes[32 + i]
			if landing == 0:
				pool.append(row[0])
			var axis: Vector3 = wood.forward * cos(i * 2.4) + wood.across * sin(i * 2.4)
			var start: Vector3 = wood.center_hit + axis * (0.14 + 0.22 * absf(sin(i * 17.0))) + Vector3.UP * 0.105
			valid = valid and row[0] == pool[i] and row[0].position.is_equal_approx(start)
			valid = valid and row[4].is_equal_approx(axis * 0.42)
		wood.animate_air((wood.landing_at + 0.35) * TAU / 6.0)
		for particle in pool:
			valid = valid and particle.visible and particle.scale.x > 0.001
		wood.animate_air((wood.landing_at + 1.7) * TAU / 6.0)
		for particle in pool:
			valid = valid and not particle.visible
	_check(valid, "Five log landings reuse 32 motes, reset the impulse and fade away")
	wood.free()

func _check_woodland() -> void:
	var baseline := _placements(false)
	_check(baseline == _placements(true), "All authored clovers, ferns, shrubs, flowers and random draws survive slicing")
	if failures == 0 and baseline[0].size() == 72:
		_check_beds(baseline[0])
	_check_pollen()
