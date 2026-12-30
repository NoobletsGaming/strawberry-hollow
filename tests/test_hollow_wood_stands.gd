extends "res://tests/sandboxed_test.gd"
## Verify the shore stands against the original placement and colour stream.
## Geometry readback and the bed-partition integration check run only with a
## rendering device. The placement, coverage and RNG checks also run headless.

const WOODS := preload("res://features/hollow/trail/scenery/far_wood.gd")
const DISTANCE := preload("res://features/hollow/art/planting_distance.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			push_error("FAIL: " + label)


func _gpu_available() -> bool:
	# The dummy backend cannot reliably return MultiMesh instance data.
	return DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null


func _reference_put(batches: Array, rng: RandomNumberGenerator, slot: int,
		p: Vector2, level: float, size: float, height: float) -> void:
	var axes := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, height, size))
	batches[slot].append(Transform3D(axes, Vector3(p.x, level, p.y)))


func _reference_side(rng: RandomNumberGenerator, side: int) -> Array:
	var batches: Array = [[], [], [], [], []]
	var start: Vector2 = WOODS.CORNERS[side]
	var end: Vector2 = WOODS.CORNERS[(side + 1) % WOODS.CORNERS.size()]
	var direction := start.direction_to(end)
	var outside := Vector2(direction.y, -direction.x)
	for row in 3:
		var count := ceili(start.distance_to(end) / [10.65, 15.4, 22.3][row])
		for k in count:
			var t := (float(k) + rng.randf_range(.09, .88)) / float(count)
			var depth := float([-6., 3.5, 27.][row]) + rng.randf_range(-4., 5.)
			var point := start.lerp(end, t) + outside * depth
			var level := 2.1 * sin(point.x * .17 + point.y * .038) + 1.56 * cos(point.y * .18)
			var zoom := rng.randf_range(.81, 1.49)
			if row == 0:
				level += 2.5 if side == 1 else .28
				_reference_put(batches, rng, 3 + k % 2, point, level - .2, zoom, rng.randf_range(1.15, 1.95))
				continue
			# The top row has two layers at each station. A low companion
			# fills the space under the taller tree before the next draw.
			if row == 2:
				level += 7.
				zoom *= 1.6
				_reference_put(batches, rng, 3 + k % 2, point, level - 3., 2.06, 2.8)
			else:
				zoom *= .97
				level -= 1.
			var slot := rng.randi_range(0, 2)
			_reference_put(batches, rng, slot, point, level, zoom, zoom * rng.randf_range(.84, 1.06))
	return batches


func _stands() -> void:
	var woods := WOODS.new()
	woods._rng.seed = 431221
	for i in WOODS.MODELS.size():
		woods._batches.append([])
	var reference := RandomNumberGenerator.new()
	reference.seed = 431221
	var total := 0
	for side in WOODS.CORNERS.size():
		var expected := _reference_side(reference, side)
		woods._stand(WOODS.CORNERS[side], WOODS.CORNERS[(side + 1) % WOODS.CORNERS.size()], side)
		_check(woods._rng.state == reference.state, "placement RNG state on side %d" % side)
		var groups: Array = []
		var shades: Array = []
		var expected_nodes := 0
		for slot in WOODS.MODELS.size():
			var poses: Array = woods._batches[slot]
			_check(poses.size() == expected[slot].size(), "slot count on side %d slot %d" % [side, slot])
			for j in mini(poses.size(), expected[slot].size()):
				_check(poses[j].is_equal_approx(expected[slot][j]), "placement on side %d slot %d item %d" % [side, slot, j])
			var partition := WOODS._stands(poses, side)
			groups.append(partition)
			expected_nodes += partition.size()
			var seen := {}
			var start: Vector2 = WOODS.CORNERS[side]
			var axis := start.direction_to(WOODS.CORNERS[(side + 1) % WOODS.CORNERS.size()])
			for cell: int in partition:
				var previous := -1
				for id: int in partition[cell]:
					_check(id >= 0 and id < poses.size() and not seen.has(id) and id > previous,
						"each stand keeps unique source order")
					if id < 0 or id >= poses.size():
						continue
					seen[id] = true
					previous = id
					var p: Vector3 = poses[id].origin
					_check(floori((Vector2(p.x, p.z) - start).dot(axis) / 42.) == cell,
						"stand belongs to its side interval")
			_check(seen.size() == poses.size(), "all source placements are partitioned")
			var colours := PackedColorArray()
			for _pose in expected[slot]:
				colours.append(Color(reference.randf(), 0, 0, 1))
			shades.append(colours)
		# The real flush must consume exactly the original colour draws before
		# the next side is generated. No instance buffer readback is required.
		woods._flush(side)
		_check(woods._rng.state == reference.state, "colour RNG state on side %d" % side)
		var node_count := 0
		for slot in WOODS.MODELS.size():
			_check(woods._batches[slot].is_empty(), "flushed slot is cleared")
			for cell: int in groups[slot]:
				var label := "Beyond_%d_%d_%d" % [side, slot, cell]
				var stand := woods.get_node_or_null(NodePath(label)) as MultiMeshInstance3D
				_check(stand != null, "stand exists " + label)
				if not stand:
					continue
				node_count += 1
				_check(stand.multimesh.mesh == WOODS.MODELS[slot] and stand.material_override == woods._canopy
					and stand.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
					"stand uses the original mesh and material")
				if _gpu_available():
					var ids: Array = groups[slot][cell]
					_check(stand.multimesh.instance_count == ids.size(), "stand instance count")
					for j in ids.size():
						var id: int = ids[j]
						if id >= expected[slot].size() or j >= stand.multimesh.instance_count:
							_check(false, "missing stand index")
							continue
						_check(stand.multimesh.get_instance_transform(j).is_equal_approx(expected[slot][id]),
							"rendered placement remains with its source")
						var actual := stand.multimesh.get_instance_custom_data(j)
						_check(absf(actual.r - shades[slot][id].r) < .006 and absf(actual.a - 1.) < .006,
							"rendered colour remains with its source")
		_check(node_count == expected_nodes, "all stands were mounted")
		total += node_count
	_check(woods.get_child_count() == total, "no extra stand nodes")
	woods.free()


func _floor_beds() -> void:
	# Partitioning calls MultiMesh.get_instance_transform(), so only perform
	# this integration check on a real rendering device.
	var wood := Node3D.new()
	wood.scale = Vector3.ONE * 20.
	root.add_child(wood)
	var specs := []
	var names := ["Pincushion0", "Sedge0", "Sprigs0", "Grit0", "Riverstone0", "WoodSorrel0", "Fern0", "OuterClover0", "Woodrush0"]
	var distances := [16.4, 16.4, 19., 19., 26.8, 35.6, 52.8, 0., 0.]
	var poses: Array[Transform3D] = []
	for x: float in [-2.4, -.6, .7, 2.7]:
		poses.append(Transform3D(Basis.IDENTITY, Vector3(x, 0, .3)))
	for i in names.size():
		var shape := BoxMesh.new()
		shape.size = Vector3.ONE * .1
		var source := MultiMesh.new()
		source.transform_format = MultiMesh.TRANSFORM_3D
		source.mesh = shape
		source.instance_count = poses.size()
		for j in poses.size():
			source.set_instance_transform(j, poses[j])
		var patch := MultiMeshInstance3D.new()
		patch.name = names[i]
		patch.multimesh = source
		patch.material_override = StandardMaterial3D.new()
		patch.material_overlay = StandardMaterial3D.new()
		wood.add_child(patch)
		specs.append({"mesh": shape, "distance": distances[i], "material": patch.material_override,
			"overlay": patch.material_overlay, "shadow": i >= 4})
	DISTANCE.floor_plants(wood)
	for spec: Dictionary in specs:
		var found := {}
		var count := 0
		for child in wood.get_children():
			var bed := child as MultiMeshInstance3D
			if not bed or not bed.multimesh or bed.multimesh.mesh != spec.mesh:
				continue
			count += 1
			var d: float = spec.distance
			_check(is_equal_approx(bed.visibility_range_end, d)
				and is_equal_approx(bed.visibility_range_end_margin, minf(1.8, d * .08)),
				"distance and fade match plant size")
			_check(bed.material_override == spec.material and bed.material_overlay == spec.overlay,
				"partition preserves material")
			_check(bed.cast_shadow == (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if spec.shadow
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "partition preserves shadow policy")
			for j in bed.multimesh.instance_count:
				var pose := bed.multimesh.get_instance_transform(j)
				var matched := -1
				for k in poses.size():
					if pose.is_equal_approx(poses[k]):
						matched = k
						break
				_check(matched >= 0 and not found.has(matched), "partition preserves each transform once")
				found[matched] = true
		_check(count == poses.size() and found.size() == poses.size(), "all separated beds are present")
	wood.free()


func _run() -> void:
	_stands()
	# These setters are scene properties and require no instance-buffer reads.
	var item := MeshInstance3D.new()
	for distance: float in [0., 16.4, 19., 26.8, 35.6, 52.8]:
		DISTANCE.reach(item, distance)
		_check(is_equal_approx(item.visibility_range_end, distance)
			and is_equal_approx(item.visibility_range_end_margin, minf(1.8, distance * .08)),
			"visibility distance and fade")
	item.free()
	if _gpu_available():
		_floor_beds()
	else:
		print("Wood stand GPU readback and floor-bed integration skipped on dummy backend")
	print("Hollow wood stands: ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
