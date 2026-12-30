extends "res://tests/sandboxed_test.gd"
## Exercise the actual bank under a manual clock. Render timing belongs to
## the Atlas walk. These checks must also work with the headless renderer.
const INTRO := preload("res://levels/act_i/opening.tscn")

# One background fork gives the real SlipGarden builder a small forest.
# The ordinary walk exercises the full canopy and the actual soil shader.
class Forest extends Node3D:
	const dir := "res://levels/act_i/sunlit_hollow/"
	const shrub_source := preload("res://levels/act_i/sunlit_hollow/art_direction/Botany/Shrub.gd")
	const fern_source := preload("res://levels/act_i/sunlit_hollow/art_direction/Botany/Fern.gd")
	var opening: Node
	var building := false
	var soil := ShaderMaterial.new()
	var back_bark := StandardMaterial3D.new()
	var shrub_shader_lod := StandardMaterial3D.new()
	var fern_shader_lod := StandardMaterial3D.new()

	func plant(scene: Node) -> void:
		opening = scene
		soil.shader = Shader.new()
		# Slip.earth joins the bank to the woodland using this vertex signature.
		soil.shader.code = """shader_type spatial;
varying vec2 p;
void vertex(){p=VERTEX.xz;}
void fragment(){ ALBEDO = vec3(0.5); }"""
		var trunk := CylinderMesh.new()
		trunk.height = 4.0
		var tree := MeshInstance3D.new()
		tree.mesh = trunk
		tree.material_override = back_bark
		tree.position.x = 130.0
		add_child(tree)

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)
	return ok

func _open() -> Node:
	var scene := INTRO.instantiate()
	scene.set("automatic", false)
	scene.set("continue_story", false)
	root.add_child(scene)
	return scene

func _floor_at(scene: Node3D, x: float, north: float) -> Object:
	var origin: Vector3 = scene.trail.mini_point(x, north, 0.0)
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.6, origin - Vector3.UP * 0.6)
	return scene.get_world_3d().direct_space_state.intersect_ray(query).get("collider")

# Grass and foliage are split into spatial beds for culling. Count the
# plants across those beds so a missing or repeated row fails this test.
func _contents(garden: Node3D, forest: Forest) -> Dictionary:
	var counts := {"mould": 0, "grass": 0, "forks": 0, "shrubs": 0, "ferns": 0, "lights": 0}
	for child in garden.get_children():
		if child is MultiMeshInstance3D and child.multimesh and child.multimesh.mesh:
			var plants: int = child.multimesh.instance_count
			if child.material_override == forest.shrub_shader_lod:
				counts.shrubs += plants
			elif child.material_override == forest.fern_shader_lod:
				counts.ferns += plants
			elif child.material_override is ShaderMaterial:
				counts.grass += plants
			else:
				return {}
		elif child is MeshInstance3D and child.mesh and child.name == &"LeafMould":
			counts.mould += 1
		elif child is MeshInstance3D and child.mesh and child.material_override == forest.back_bark:
			counts.forks += 1
		elif child is OmniLight3D:
			counts.lights += 1
		else:
			return {}
	return counts

func _walk(scene: Node) -> void:
	var bank = scene.bank
	var original: Transform3D = scene.runner.global_transform
	var ride_eye: Camera3D = scene.ride.get_node("Vehicle/Camera")
	var paper: Node3D = bank._paper
	_check(scene.prepare_covered_bank(0) and is_instance_valid(bank.study) and bank._bank_ground == null,
		"The study gets a separate draw from the slope")
	var study: Node3D = bank.study
	scene.advance(4.0)
	scene.finish_covered_bank()
	_check(scene.phase == &"ride" and is_zero_approx(scene.elapsed) and not study.visible and ride_eye.current,
		"An interrupted cover restores the ride without taking a story step")
	for part in 3:
		_check(scene.prepare_covered_bank(part), "Covered step %d" % part)
		await process_frame
	await physics_frame
	await physics_frame
	_check(scene.runner.global_transform.is_equal_approx(original) and bank.phase == &"waiting"
		and not bank.is_miniature and is_zero_approx(bank.elapsed) and not bank.control_restored
		and not bank._flash.visible and not bank._sound.playing and not bank._limits.visible
		and bank._paper == paper and scene.meeting.phase == &"idle" and scene._bank_eye.current,
		"The covered camera cannot trigger a fall, map, sound or meeting")
	_check(_floor_at(scene, 55.0, 20.0) == null and not study.can_process()
		and not study.get_node("CatchingRoot").can_process() and not bank._bank_ground.can_process(),
		"Neither the moss floor, catching root nor slope is live behind the cover")
	scene.finish_covered_bank()
	scene.finish_covered_bank()
	_check(ride_eye.current and scene._bank_eye == null and not study.visible
		and not bank._bank_ground.visible and study == bank.study, "The real camera and hidden study survive cancellation")
	var forest := Forest.new()
	scene.add_child(forest)
	forest.plant(scene)
	scene._slip.prepare_next(forest)
	var ground: Node3D = bank._bank_ground
	var garden := ground.get_node("SlipGarden") as Node3D
	_check(not scene._slip.complete and not garden.is_visible_in_tree()
		and garden.get_child_count() == 0, "A staged slope does not publish a partial forest")
	scene._slip.prepare_next(forest)
	var cover := garden.get_children()
	var staged := {"mould": 1, "grass": 192 * 7, "forks": 0, "shrubs": 0, "ferns": 0, "lights": 0}
	_check(_contents(garden, forest) == staged and not scene._slip.complete and not garden.is_visible_in_tree(),
		"One more draw prepares just the leaf mould and all 1,344 grass tufts under cover")
	scene._on_ride_finished()
	# The actual brochure arrives well after the covered study is built.
	var brochure := paper.duplicate() as Node3D
	brochure.get_child(1).name = "MumsInk"
	scene.add_child(brochure)
	scene._brochure = brochure
	scene._woodland = forest
	scene._start_bank()
	scene._woodland = null
	var finished := garden.get_children()
	var expected := {"mould": 1, "grass": 192 * 7, "forks": 48, "shrubs": 3 * 94, "ferns": 3 * 65, "lights": 2}
	_check(study == bank.study and ground == bank._bank_ground and garden == ground.get_node("SlipGarden")
		and scene._slip.complete and garden.is_visible_in_tree() and finished.slice(0, cover.size()) == cover
		and _contents(garden, forest) == expected,
		"The slip keeps the original ground cover and adds 48 forks, all six rows of plants and two lights")
	_check(bank.is_miniature and bank.phase == &"slip" and bank._paper != paper and bank._paper != brochure
		and bank._paper.has_node("MumsInk") and bank._limits.visible and bank.study.visible,
		"Only the real slip copies the three-panel ink map and activates the bank")
	await physics_frame
	await physics_frame
	_check(_floor_at(scene, 55.0, 20.0) == study.get_node("MossFloor")
		and study.get_node("CatchingRoot").can_process() and bank._bank_ground.can_process(),
		"Contact returns on the original floor and root")
	scene.advance(8.0)
	_check(bank.phase == &"map" and bank._paper.visible, "The map still unfolds during recovery")
	scene.advance(4.1)
	_check(scene.phase == &"small" and bank.control_restored and scene.meeting.phase == &"idle",
		"The landing returns control before the first meeting")
	scene.set_player_position(scene.trail.mini_point(190,45,0))
	scene.advance(0.05)
	_check(scene.phase == &"meeting" and not study.get_node("MeetingProps").visible,
		"Only reaching the clearing swaps the study for the performers")
	scene.replay()
	await physics_frame
	await physics_frame
	_check(scene.phase == &"ride" and not study.visible and not garden.is_visible_in_tree()
		and _floor_at(scene, 55.0, 20.0) == null and study.get_node("MeetingProps").visible,
		"Replay restores the hidden survey without live contacts")
	scene._on_ride_finished()
	scene._start_bank()
	_check(bank.study == study and bank._bank_ground == ground and bank.phase == &"slip"
		and is_zero_approx(bank.elapsed) and garden == ground.get_node("SlipGarden")
		and garden.get_children() == finished and _contents(garden, forest) == expected,
		"Replay reuses the completed bank and every garden node")

func _run() -> void:
	var scene := _open()
	await _walk(scene)
	scene.free()
	await process_frame
	var direct := _open()
	direct._on_ride_finished()
	direct._start_bank()
	_check(direct.bank.is_miniature and direct.bank.study.visible and direct.bank._bank_ground.visible
		and not direct.prepare_covered_bank(0), "Direct entry needs no cover and cannot start a late warmup")
	direct.free()
	await process_frame
	var interrupted := _open()
	interrupted.prepare_covered_bank(0)
	interrupted.prepare_covered_bank(1)
	interrupted.prepare_covered_bank(2)
	var temporary: WeakRef = weakref(interrupted._bank_eye)
	interrupted.free()
	await process_frame
	_check(temporary.get_ref() == null, "Leaving under the clouds also frees the temporary camera")
	print("HOLLOW_BANK_FRAME ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
