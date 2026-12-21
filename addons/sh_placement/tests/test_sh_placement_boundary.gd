extends "res://tests/sandboxed_test.gd"

const TransformScript := preload("res://addons/sh_placement/scripts/sh_placement_transform.gd")
const SelectionScript := preload("res://addons/sh_placement/scripts/sh_placement_selection.gd")
const PreviewScript := preload("res://addons/sh_placement/scripts/sh_placement_preview.gd")
const ColliderBuilder := preload("res://addons/sh_placement/scripts/sh_placement_mesh_collider_builder.gd")
const OperationScript := preload("res://addons/sh_placement/types/sh_placement_operation.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var snapped := TransformScript.snap_position(Vector3(1.14, 3.0, -2.21),
		Vector3(0.5, 0.0, 0.5))
	_check(snapped.is_equal_approx(Vector3(1.0, 3.0, -2.0)),
		"Grid snapping applies only to axes with a positive step")
	var rotated := TransformScript.rotate_y(Quaternion.IDENTITY, 25.0)
	var restored := TransformScript.rotate_y(rotated, -25.0)
	_check(is_equal_approx(absf(restored.dot(Quaternion.IDENTITY)), 1.0),
		"Rotation can be nudged in both directions")
	_check(TransformScript.scale_from_original(Vector3.ONE, 65.0).is_equal_approx(
		Vector3.ONE * 0.65), "Scale percentage is relative to authored size")

	var transforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0)),
		Transform3D(Basis.IDENTITY, Vector3(3.0, 2.0, 0.0)),
		Transform3D(Basis.IDENTITY, Vector3(8.0, 0.0, 0.0)),
	]
	var aligned := TransformScript.align_group(transforms, 1)
	_check(aligned[0].origin.y == aligned[1].origin.y
		and aligned[1].origin.y == aligned[2].origin.y,
		"Group alignment preserves transforms while matching the selected axis")
	var spaced := TransformScript.space_group(transforms, 0)
	_check(is_equal_approx(spaced[1].origin.x, 4.0),
		"Even spacing distributes interior transforms between endpoints")

	var selection = SelectionScript.new()
	selection.select(&"tree-a")
	selection.select(&"flower-b", true)
	selection.toggle(&"tree-a")
	_check(selection.ids() == [&"flower-b"],
		"Selection supports additive and toggle interactions by stable ID")

	var operation = OperationScript.place(&"scenery.flower", Vector3.ZERO)
	_check(operation.kind == OperationScript.Kind.PLACE
		and operation.asset_id == &"scenery.flower",
		"Typed placement intents carry opaque asset IDs without paths")

	var packed := _preview_scene()
	var preview = PreviewScript.new()
	root.add_child(preview)
	var shown: bool = preview.show_scene(packed, Transform3D.IDENTITY)
	var collision := preview.get_child(0).get_node("Collision") as CollisionShape3D
	var mesh_instance := preview.get_child(0).get_node("Mesh") as MeshInstance3D
	_check(shown and collision.disabled and mesh_instance.material_overlay != null,
		"Preview instances are translucent and cannot contribute collision")
	preview.set_valid(false)
	preview.clear()
	_check(preview.get_child_count() == 0,
		"Clearing a candidate releases its preview instance")
	preview.queue_free()
	_verify_mesh_collider_builder()

	_check_addon_boundary()
	print("=== SH_PLACEMENT BOUNDARY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verify_mesh_collider_builder() -> void:
	var fixture_root := Node3D.new()
	root.add_child(fixture_root)
	var visual_root := Node3D.new()
	fixture_root.add_child(visual_root)
	var visual := MeshInstance3D.new()
	visual.mesh = BoxMesh.new()
	visual.scale = Vector3(2.0, 1.0, 0.5)
	visual_root.add_child(visual)
	var collision_parent := Node3D.new()
	fixture_root.add_child(collision_parent)
	var result := ColliderBuilder.build(visual_root, collision_parent)
	var host_layer := 1 << 7
	var body := ColliderBuilder.make_body(result, host_layer)
	if body != null:
		collision_parent.add_child(body)
	_check(result.succeeded and result.triangle_count > 0,
		"The addon builds trimesh geometry from an ordinary Godot mesh")
	_check(body != null and body.collision_layer == host_layer
		and body.scale.is_equal_approx(Vector3.ONE),
		"The host supplies the physics layer and the generated body stays unit scale")
	if is_instance_valid(fixture_root):
		fixture_root.free()


func _preview_scene() -> PackedScene:
	var root_node := Node3D.new()
	var shape := CollisionShape3D.new()
	shape.name = "Collision"
	shape.shape = BoxShape3D.new()
	root_node.add_child(shape)
	shape.owner = root_node
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = BoxMesh.new()
	root_node.add_child(mesh)
	mesh.owner = root_node
	var packed := PackedScene.new()
	packed.pack(root_node)
	root_node.free()
	return packed


func _check_addon_boundary() -> void:
	var directories: Array[String] = [
		"res://addons/sh_placement/scripts",
		"res://addons/sh_placement/types",
		"res://addons/sh_placement/examples",
	]
	var forbidden := ["res://features/", "res://levels/", "res://ui/", "ChibiRunner", "AuthoredWorld"]
	var paths: Array[String] = []
	for directory: String in directories:
		_collect_scripts(directory, paths)
	for path: String in paths:
		var source := FileAccess.get_file_as_string(path)
		for token: String in forbidden:
			_check(not source.contains(token), "%s has no %s dependency" % [path, token])


func _collect_scripts(directory: String, output: Array[String]) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	for file: String in dir.get_files():
		if file.ends_with(".gd"):
			output.append(directory.path_join(file))
	for subdirectory: String in dir.get_directories():
		if subdirectory == "tests":
			continue
		_collect_scripts(directory.path_join(subdirectory), output)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
