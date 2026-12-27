extends "res://tests/sandboxed_test.gd"
## Exercise the real garden on a tiny bank. The deadlines are deliberately
## expired, so this test needs no renderer, stopwatch or minimum frame rate.
const ADVENTURE := preload("res://features/hollow/adventure.gd")
const GARDEN := preload("res://features/hollow/trail/garden.gd")
const PLAIN := preload("res://features/hollow/trail/scenery/planting.gd")
const WOOD := preload("res://levels/act_i/layout/first_clover/woodland.gd")
const LOW := ["CloverCanopies", "BellGroups", "RustCaps", "CreekSorrel", "HangingTurf", "CreekTendrils"]
const HIGH := ["LipFlowers", "WelcomeBells", "RingOfCaps", "ButtressMoss", "TeaShade",
	"UnderBells", "Stitchwort", "FeltVerge", "PotterCaps", "PorchShade", "EveningBells",
	"ThreadsOfLight", "Verge"]

class Bank extends Node3D:
	var _seat := Vector3(1244, 0, 1189)
	var runner := Node3D.new()
	var study := Node3D.new()
	var _bank_ground := Node3D.new()
	var bank: Node
	var meeting: Node
	var phase := &"bank"
	var continue_story := true
	var _leaving := false
	var stopped := false

	func _is_paused() -> bool:
		return stopped

var stage := Bank.new()
var wood := WOOD.new()
var roof := Node3D.new()
var grass := MeshInstance3D.new()
var crossing: MultiMeshInstance3D
var original: MultiMesh
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> bool:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)
	return ok

func _patch(parent: Node3D, label: String, at: Vector3) -> MultiMeshInstance3D:
	# One instance per clump. The headless renderer may return identity
	# for every per-instance transform, so put the offset on the node.
	var patch := MultiMeshInstance3D.new()
	patch.name = label
	parent.add_child(patch)
	patch.global_position = stage._seat + at
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = 1
	batch.set_instance_transform(0, Transform3D.IDENTITY)
	patch.multimesh = batch
	return patch

func _bank() -> void:
	root.add_child(stage)
	stage.meeting = stage
	stage.bank = stage
	stage.add_child(stage.runner)
	stage.runner.position = stage._seat
	stage.add_child(stage.study)
	stage.add_child(stage._bank_ground)
	wood.name = "FirstClover"
	wood.earth.shader = WOOD.LOAM
	stage.study.add_child(wood)
	roof.name = "ClearingRoof"
	wood.add_child(roof)
	for label in ["Sedge2", "DistantSpires", "Woodrush0", "Woodrush1", "Woodrush2",
			"OuterClover0", "OuterClover1", "OuterClover2", "Fern0", "Fern1", "Fern2"]:
		_patch(wood, label, Vector3(70, 1, -4))
	var slope := Node3D.new()
	slope.name = "SlipGarden"
	stage._bank_ground.add_child(slope)
	crossing = _patch(slope, "AcrossTheSwing", Vector3(0, 2, -24))
	original = crossing.multimesh
	var dye := StandardMaterial3D.new()
	dye.vertex_color_use_as_albedo = true
	grass.material_override = dye
	grass.mesh = ArrayMesh.new()
	stage._bank_ground.add_child(grass)

func _intact() -> bool:
	return roof.visible and grass.visible and crossing.multimesh == original and original.instance_count == 1

func _start(parent: Node3D) -> GARDEN:
	var garden := GARDEN.new()
	garden.hide()
	parent.add_child(garden)
	garden.global_position = stage._seat
	garden._until = -1
	garden._grow(wood)
	return garden

func _to_canopy(garden: GARDEN) -> Node:
	for cut in 64:
		garden.next_batch.emit()
		var bed := garden.get_node_or_null("AlongTheBanks")
		if bed and bed._normals >= 0:
			return bed
	_check(false,"No outstanding clover job on a cold build")
	return null

func _interrupt() -> void:
	var story := ADVENTURE.new()
	stage.add_child(story)
	story.setup(stage, stage)
	story.set_process(false)
	var garden := _start(story)
	story._garden = garden
	var first := _to_canopy(garden)
	if not first:
		story.free()
		return
	_check(not garden._prepared and garden.next_batch.has_connections() and first._normals >= 0
		and _intact(), "A cold build really suspends on a clover job")
	stage.stopped = true
	story._process(0.05)
	await process_frame
	_check(garden._until == -1 and _intact() and first.get_child_count() == 0,
		"Pausing cannot publish a clover mesh or resume hidden construction")
	story.reset()
	await process_frame
	await process_frame
	_check(not is_instance_valid(garden) and not is_instance_valid(first) and story._garden == null
		and story.get_child_count() == 0 and _intact(), "Replay discards the suspended child and all waits")
	story.free()
	stage.stopped = false

func _same_surface(a: ArrayMesh, b: ArrayMesh) -> bool:
	if a == null or b == null or a.get_surface_count() != 1 or b.get_surface_count() != 1 \
			or a.get_aabb() != b.get_aabb() or a.surface_get_format(0) != b.surface_get_format(0) \
			or a.surface_get_primitive_type(0) != b.surface_get_primitive_type(0):
		return false
	var left := a.surface_get_arrays(0)
	var right := b.surface_get_arrays(0)
	if left[Mesh.ARRAY_VERTEX] == null or left[Mesh.ARRAY_INDEX] == null:
		return false
	for channel in Mesh.ARRAY_MAX:
		if left[channel] != right[channel]:
			return false
	return true

func _compare(bed: Node3D, height: float, names: Array) -> void:
	# A direct call always bypasses the optional reuse layer.
	var direct := PLAIN.new()
	stage.add_child(direct)
	direct.global_position = stage._seat
	direct.plant(wood, height)
	var order := []
	var hedges := 0
	var same: bool = direct.rng.state == bed.rng.state and direct.rng.seed == bed.rng.seed \
		and direct.get_child_count() == bed.get_child_count() and direct.global_transform == bed.global_transform
	for item in direct.get_children():
		var other := bed.get_node_or_null(NodePath(String(item.name)))
		if not other or other.get_index() != item.get_index() or other.material_override != bed.pigment \
				or other.extra_cull_margin != item.extra_cull_margin:
			same = false
			continue
		if item is MeshInstance3D:
			order.append(String(item.name))
			if not (other is MeshInstance3D and _same_surface(item.mesh as ArrayMesh, other.mesh as ArrayMesh)):
				_check(false, "Changed mesh channel or bounds in " + String(item.name))
				same = false
		elif item is MultiMeshInstance3D:
			hedges += 1
			same = same and other is MultiMeshInstance3D and item.multimesh.mesh == other.multimesh.mesh \
				and item.multimesh.instance_count == other.multimesh.instance_count \
				and item.multimesh.buffer == other.multimesh.buffer
	_check(same and order == names and hedges == (1 if height > 1.8 else 9),
		"Identical seeded geometry, layers, hedges and final random state for " + String(bed.name))
	direct.free()

func _cold_transfer() -> void:
	var holder := Node3D.new()
	stage.add_child(holder)
	var garden := _start(stage)
	var first := _to_canopy(garden)
	if first:
		garden.reparent(holder)
		garden.setup(stage)
		_check(garden._prepared and garden._beds.size() == 2 and first._normals == -1
			and not garden.next_batch.has_connections(), "Reparent and immediate handoff joins the outstanding job")
		_compare(first, 0.02, LOW)
		_compare(garden._beds[1],2.20,HIGH)
		garden.reset()
	holder.free()
	if is_instance_valid(garden):
		garden.free()
	_check(_intact(), "Cold transfer leaves the same bank on reset")
	if GARDEN.PLANTING != PLAIN:
		# Empty the visiting session's shelf without disconnecting its exit.
		var cache: Dictionary = root.get_meta(&"_hollow_planting_meshes")
		cache.clear()

func _staged() -> Dictionary:
	var garden := _start(stage)
	var cuts := 0
	var hidden := true
	while garden.next_batch.has_connections() and cuts < 2048:
		hidden = hidden and not garden.is_visible_in_tree() and _intact()
		for child in garden.get_children():
			if child is PLAIN and child._normals >= 0:
				child._join_normals()
		garden.next_batch.emit()
		cuts += 1
	var record := {}
	if _check(cuts > LOW.size() + HIGH.size() and cuts < 2048 and hidden and _intact()
			and garden._prepared and garden._beds.size() == 2 and not garden.next_batch.has_connections(),
			"Both cold beds finish out of sight across %d yields" % cuts):
		garden.setup(stage)
		_check(garden.is_visible_in_tree() and not roof.visible and not grass.visible
			and crossing.multimesh != original and crossing.multimesh.instance_count == 0,
			"Only handoff clears the roof, grass and crossing")
		for i in 2:
			var bed := garden._beds[i]
			_compare(bed, 0.02 if i == 0 else 2.20, LOW if i == 0 else HIGH)
			for part in bed.get_children():
				if part is MeshInstance3D:
					record[part.name] = [part.mesh.get_instance_id(), bed.pigment.get_instance_id()]
	garden.reset()
	garden.free()
	_check(_intact(), "Teardown restores the original live meshes and visibility")
	return record

func _jump(record: Dictionary) -> void:
	# Resume partway through a pending build with no intervening frame.
	var source := wood.get_node("Sedge2") as MultiMeshInstance3D
	source.multimesh.mesh = BoxMesh.new()
	var garden := _start(stage)
	garden.next_batch.emit()
	garden.setup(stage)
	var ready := garden._prepared and garden._beds.size() == 2 and not garden.next_batch.has_connections()
	if _check(ready, "A large clock step finishes all outstanding work synchronously"):
		var sedge := garden.get_node("Gathering/Sedge2") as MultiMeshInstance3D
		_check(sedge.multimesh.mesh == source.multimesh.mesh, "Borrowed clumps use the current woodland")
		if GARDEN.PLANTING != PLAIN:
			# Hedges share no tree state with the last visit. Compare every
			# borrowed transform and generated surface in restored order too.
			_compare(garden._beds[0], 0.02, LOW)
			_compare(garden._beds[1], 2.20, HIGH)
			var hits := 0
			for bed in garden._beds:
				for part in bed.get_children():
					if part is MeshInstance3D and record.has(part.name):
						var prior: Array = record[part.name]
						if part.mesh.get_instance_id() == prior[0] and bed.pigment.get_instance_id() != prior[1] \
								and part.material_override == bed.pigment:
							hits += 1
			_check(hits == LOW.size() + HIGH.size(), "Only the immutable meshes cross visits")
	garden.reset()
	garden.free()
	_check(_intact(), "Synchronous completion leaves no replacement masks")

func _unload() -> void:
	var story := ADVENTURE.new()
	stage.add_child(story)
	story.setup(stage, stage)
	story.set_process(false)
	stage._leaving = true
	story._process(0.05)
	_check(story._garden == null, "An Atlas exit suppresses new work")
	stage._leaving = false
	story._process(0.05)
	var garden := story._garden
	_check(is_instance_valid(garden) and not garden.is_visible_in_tree() and _intact(),
		"The live bank stages a hidden garden without changing the view")
	story._process(0.05)
	var room := story._workroom
	_check(is_instance_valid(room) and not room.is_visible_in_tree() and room._route == null
		and room._clock == 0 and room.builder != null and _intact(),
		"Residents wait offstage without a route or a live clock")
	story.reset()
	_check(not is_instance_valid(room) and story._workroom == null, "Replay frees the waiting workroom")
	story._process(0.05)
	story._process(0.05)
	room = story._workroom
	garden = story._garden
	story.free()
	await process_frame
	await process_frame
	_check(not is_instance_valid(room) and not is_instance_valid(garden)
		and _intact(), "Unloading owns every pending batch")

func _run() -> void:
	_bank()
	await _interrupt()
	_cold_transfer()
	var record := _staged()
	if not record.is_empty():
		_jump(record)
	await _unload()
	stage.free()
	print("HOLLOW_MAP_PAUSE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
