extends SceneTree

## Footprints as a shared system: a walker with a `FootprintMaker` leaves
## prints on any `FootprintSurface` in its level with no level code, a body
## without a surface takes none, makers keep their own presses, and a respawn
## clears every print. Runs on a bare level with a real `LivingWorld` session.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter footprint_system

const WORLDS := "user://test_footprint_system"

var _checks := 0
var _failures := 0


## Records what the service sends it, and holds a press anywhere.
class RecordingSurface extends FootprintSurface:
	var body: CollisionObject3D
	var steps: Array[Dictionary] = []
	var held := {}
	var clears := 0

	func takes(support_rid: RID) -> bool:
		return is_instance_valid(body) and support_rid == body.get_rid()

	func step(maker: FootprintMaker, side: StringName, position: Vector3, _normal: Vector3,
			_forward: Vector3) -> void:
		steps.append({"maker": maker, "side": side, "position": position})

	func hold(maker: FootprintMaker, side: StringName, position: Vector3, _forward: Vector3) -> bool:
		held[[maker.get_instance_id(), side]] = position
		return true

	func release(maker: FootprintMaker, side: StringName) -> void:
		held.erase([maker.get_instance_id(), side])

	func clear() -> void:
		clears += 1
		steps.clear()
		held.clear()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hub := root.get_node("SaveHub")
	hub.worlds_dir = WORLDS
	_test_trail_holders()
	await _test_level()
	_remove_tree(ProjectSettings.globalize_path(WORLDS))
	print("=== FOOTPRINT SYSTEM: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_trail_holders() -> void:
	var trail := FootprintTrail.new()
	root.add_child(trail)
	trail.press_moss(Vector3.ZERO, Vector3.FORWARD, &"foot_l", 1)
	trail.press_moss(Vector3.RIGHT, Vector3.FORWARD, &"foot_l", 2)
	trail.release_moss(&"foot_l", 1)
	var held: PackedByteArray = trail.get("_held")
	_check(trail.get("_count") == 2 and held[0] == 0 and held[1] == 1,
		"Two walkers' left feet hold their own moss presses: releasing one keeps the other")
	trail.free()


func _test_level() -> void:
	var level := Node3D.new()
	level.name = "FootprintLevel"
	root.add_child(level)
	var walker := _walker(level, "Walker")
	var recorded := _body(level, "Recorded", Vector3.ZERO)
	var surface := RecordingSurface.new()
	surface.body = recorded
	recorded.add_child(surface)
	var overlay_body := _body(level, "Ramp", Vector3(4, 0, 0))
	overlay_body.add_child(OverlayFootprintSurface.new())
	var bare := _body(level, "Bare", Vector3(8, 0, 0))
	var outsider := FootprintMaker.new()
	root.add_child(outsider)

	var session := LivingWorld.open(level, &"footprint_system", null, false)
	var service := FootprintService.of(session)
	await process_frame
	_check(service != null, "Every level session has a footprint service")
	_check(service.makers() == [walker] and walker.service == service,
		"The service finds the walker's maker in its level, and only that one")
	_check(service.surfaces().size() == 2, "The service finds both surfaces placed in the level")

	walker.plant(&"foot_l", Vector3(0, 0.5, 0), Vector3.UP, Vector3.FORWARD, recorded.get_rid())
	_check(surface.steps.size() == 1 and surface.steps[0].maker == walker and surface.steps[0].side == &"foot_l",
		"A walker's step lands on the surface under it, with no level code")

	var cap := overlay_body.get_node("RouteCap") as MeshInstance3D
	walker.plant(&"foot_r", Vector3(4, 0.5, 0), Vector3.UP, Vector3.FORWARD, overlay_body.get_rid())
	_check(cap.material_overlay != null, "An overlay surface draws the print on its RouteCap")
	walker.plant(&"foot_r", Vector3(4, 0.5, 0), Vector3.RIGHT, Vector3.FORWARD, overlay_body.get_rid())
	var receiver := cap.get_node("FootprintOverlayReceiver")
	_check(receiver.active_stamp_count == 1, "A contact on a wall takes no print")

	walker.plant(&"foot_l", Vector3(8, 0.5, 0), Vector3.UP, Vector3.FORWARD, bare.get_rid())
	_check(surface.steps.size() == 1 and receiver.active_stamp_count == 1,
		"A body without a surface takes no print")

	var late_body := _body(level, "LateChunk", Vector3(12, 0, 0))
	var late := RecordingSurface.new()
	late.body = late_body
	late_body.add_child(late)
	var second := _walker(level, "Critter")
	await process_frame
	second.plant(&"foot_r", Vector3(12, 0.5, 0), Vector3.UP, Vector3.FORWARD, late_body.get_rid())
	_check(late.steps.size() == 1 and late.steps[0].maker == second,
		"A surface and a maker added after the level started are found too")

	_check(walker.hold(&"foot_l", Vector3(0, 0.5, 0), Vector3.FORWARD, recorded.get_rid())
		and second.hold(&"foot_l", Vector3(0.3, 0.5, 0), Vector3.FORWARD, recorded.get_rid()),
		"Two walkers hold presses on the same surface")
	walker.release(&"foot_l")
	_check(not walker.held_at(&"foot_l").is_finite() and second.held_at(&"foot_l").is_finite()
		and surface.held.size() == 1, "Lifting one walker's foot keeps the other's press")
	_check(not walker.hold(&"foot_r", Vector3(8, 0.5, 0), Vector3.FORWARD, bare.get_rid()),
		"Nothing is pressed where there is no surface")

	outsider.plant(&"foot_l", Vector3(0, 0.5, 0), Vector3.UP, Vector3.FORWARD, recorded.get_rid())
	_check(outsider.service == null and surface.steps.size() == 1
		and not outsider.hold(&"foot_l", Vector3.ZERO, Vector3.FORWARD, recorded.get_rid()),
		"A maker outside any level with the service leaves nothing")

	walker.reset()
	_check(surface.clears == 1 and late.clears == 1 and surface.held.is_empty()
		and not second.held_at(&"foot_l").is_finite(), "A respawn clears every surface and press in the level")
	_check(receiver.active_stamp_count == 0 and cap.material_overlay == null,
		"The overlay surface restores its mesh when cleared")

	var critter_node := second.get_parent()
	critter_node.queue_free()
	await process_frame
	_check(service.makers() == [walker], "A maker that leaves the level is forgotten")

	level.queue_free()
	await process_frame
	_check(service.makers().is_empty() and service.surfaces().is_empty(),
		"Closing the level's session lets go of its makers and surfaces")
	outsider.free()


func _walker(level: Node3D, name: String) -> FootprintMaker:
	var walker := Node3D.new()
	walker.name = name
	level.add_child(walker)
	var maker := FootprintMaker.new()
	walker.add_child(maker)
	return maker


func _body(level: Node3D, name: String, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.position = at
	level.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 1, 2)
	shape.shape = box
	body.add_child(shape)
	var cap := MeshInstance3D.new()
	cap.name = "RouteCap"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2, 1, 2)
	cap.mesh = mesh
	body.add_child(cap)
	return body


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
