extends "res://tests/sandboxed_test.gd"

const Builder := preload("res://features/world_editor/collision/world_static_mesh_collider_builder.gd")
const BRIDGE_SCENE := preload("res://assets/environment/woodland/forest/autumn_leaf_bridge.glb")

var _world: Node3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_world = Node3D.new()
	_world.name = "StaticMeshCollisionProbe"
	root.add_child(_world)
	await process_frame

	await _verify_transformed_deck_and_pass_through_twin()
	await _verify_detached_staged_build()
	await _verify_checked_in_autumn_bridge()
	_verify_rejections()

	_world.free()
	await process_frame
	print("World static mesh collider check: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verify_transformed_deck_and_pass_through_twin() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.0, 0.20, 6.0)
	var solid_visual := _make_visual_instance("SolidBridge", mesh, Vector3.ZERO)
	solid_visual.position = Vector3(0.0, 1.0, 0.0)
	solid_visual.rotation.y = deg_to_rad(37.0)
	solid_visual.scale = Vector3(1.75, 1.2, 0.8)
	var pass_through_visual := _make_visual_instance("PassThroughBridge", mesh, Vector3(9.0, 1.0, 0.0))
	pass_through_visual.rotation.y = deg_to_rad(-21.0)
	pass_through_visual.scale = Vector3(1.2, 0.85, 1.5)

	var result: Variant = Builder.build(solid_visual, _world)
	_check(result.succeeded, "a rotated, uniformly scaled static visual builds a trimesh collider: %s" % result.detail)
	if not result.succeeded:
		return
	_check(result.triangle_count > 0, "the generated collider contains triangle faces")
	_check(_is_rigid(result.body_transform.basis), "the physics body transform stays unscaled after baking visual scale")
	var body := Builder.make_body(result, 1)
	_check(body != null and body.scale.is_equal_approx(Vector3.ONE), "the generated StaticBody3D has unit scale")
	if body == null:
		return
	_world.add_child(body)
	var preview := Builder.make_preview(result, _world)
	_check(preview != null and preview.owner == null, "the transient collision overlay has no packed-scene owner")
	await physics_frame
	await physics_frame

	var deck_center: Vector3 = _world.global_transform * result.body_transform * Vector3.ZERO
	var top_hit := _ray_hit(deck_center + Vector3.UP * 3.0, deck_center - Vector3.UP * 3.0)
	_check(not top_hit.is_empty() and top_hit.collider == body,
		"a ray above the rotated and scaled deck hits the instance collision")
	var underpass := _ray_hit(Vector3(0.0, 0.45, 0.0), Vector3(0.0, -0.45, 0.0))
	_check(underpass.is_empty(), "the generated deck leaves the space below it open")
	var twin_point := pass_through_visual.global_position
	var twin_hit := _ray_hit(twin_point + Vector3.UP * 3.0, twin_point - Vector3.UP * 3.0)
	_check(twin_hit.is_empty(), "the unmodified bridge twin remains pass-through")

	preview.queue_free()
	body.queue_free()
	await process_frame


func _verify_checked_in_autumn_bridge() -> void:
	var visual := BRIDGE_SCENE.instantiate() as Node3D
	_check(visual != null, "the checked-in autumn leaf bridge loads as a visual scene")
	if visual == null:
		return
	visual.name = "AutumnLeafBridge"
	_world.add_child(visual)
	visual.position = Vector3(0.0, 0.0, 10.0)
	visual.rotation.y = deg_to_rad(29.0)
	visual.scale = Vector3.ONE * 1.6
	await process_frame
	var result: Variant = Builder.build(visual, _world)
	_check(result.succeeded, "the checked-in visual-only bridge builds collision: %s" % result.detail)
	if not result.succeeded:
		return
	var body := Builder.make_body(result, 1)
	_world.add_child(body)
	await physics_frame
	await physics_frame
	var sample := _highest_upward_face(result.faces)
	_check(not sample.is_empty(), "the bridge has upward-facing walking surface triangles")
	if not sample.is_empty():
		var local_point: Vector3 = sample.point
		var local_normal: Vector3 = sample.normal
		var body_global: Transform3D = _world.global_transform * result.body_transform
		var world_point: Vector3 = body_global * local_point
		var world_normal: Vector3 = (body_global.basis * local_normal).normalized()
		var hit := _ray_hit(world_point + world_normal * 1.0, world_point - world_normal * 1.0)
		_check(not hit.is_empty() and hit.collider == body,
			"the generated collider follows the rotated and scaled leaf-bridge surface")
	body.queue_free()
	visual.queue_free()
	await process_frame


func _verify_detached_staged_build() -> void:
	var prepared_transform := Transform3D(Basis(Vector3.UP, deg_to_rad(28.0)), Vector3(24.0, 2.0, -11.0))
	var stage_root := Node3D.new()
	stage_root.name = "DetachedChunkStage"
	var collision_parent := Node3D.new()
	collision_parent.name = "GeneratedCollision"
	stage_root.add_child(collision_parent)
	var visual := Node3D.new()
	visual.name = "DetachedVisual"
	visual.position = Vector3(3.0, 1.0, 0.0)
	visual.rotation.y = deg_to_rad(-13.0)
	visual.scale = Vector3.ONE * 1.5
	stage_root.add_child(visual)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = BoxMesh.new()
	(mesh_instance.mesh as BoxMesh).size = Vector3(2.0, 0.2, 4.0)
	visual.add_child(mesh_instance)

	var result: Variant = Builder.build(visual, collision_parent, Callable(), prepared_transform)
	_check(result.succeeded,
		"detached staged chunks prepare transformed collision before entering the world: %s" % result.detail)
	if not result.succeeded:
		stage_root.free()
		return
	var body := Builder.make_body(result, 1)
	collision_parent.add_child(body)
	stage_root.transform = prepared_transform
	_world.add_child(stage_root)
	await physics_frame
	await physics_frame
	var deck_center: Vector3 = prepared_transform * visual.position
	var hit := _ray_hit(deck_center + Vector3.UP * 3.0, deck_center - Vector3.UP * 3.0)
	_check(not hit.is_empty() and hit.collider == body,
		"the prebuilt collider matches the staged chunk transform after publication")
	stage_root.queue_free()
	await process_frame


func _verify_rejections() -> void:
	var scaled_parent := Node3D.new()
	scaled_parent.name = "ShearedVisualParent"
	scaled_parent.position = Vector3(16.0, 0.0, 0.0)
	scaled_parent.scale = Vector3(1.7, 1.0, 1.0)
	_world.add_child(scaled_parent)
	var visual := Node3D.new()
	visual.name = "UnsupportedShear"
	visual.rotation.y = deg_to_rad(34.0)
	scaled_parent.add_child(visual)
	var visual_mesh := MeshInstance3D.new()
	visual_mesh.mesh = BoxMesh.new()
	visual.add_child(visual_mesh)
	var scaled_result: Variant = Builder.build(visual, _world)
	_check(not scaled_result.succeeded and scaled_result.code == &"unsupported_transform",
		"the generator rejects sheared instance transforms")

	var required_body := StaticBody3D.new()
	_world.add_child(required_body)
	var required_result: Variant = Builder.build(required_body, _world)
	_check(not required_result.succeeded and required_result.code == &"authored_physics",
		"the generator rejects gameplay scenes that own physics bodies")
	required_body.queue_free()
	scaled_parent.queue_free()
	visual.queue_free()
	await process_frame


func _make_visual_instance(node_name: String, mesh: Mesh, at: Vector3) -> Node3D:
	var placement := Node3D.new()
	placement.name = node_name
	placement.position = at
	_world.add_child(placement)
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = mesh
	placement.add_child(visual)
	return placement


func _highest_upward_face(faces: PackedVector3Array) -> Dictionary:
	var best_height := -INF
	var best := {}
	for index in range(0, faces.size(), 3):
		var a: Vector3 = faces[index]
		var b: Vector3 = faces[index + 1]
		var c: Vector3 = faces[index + 2]
		var cross := (b - a).cross(c - a)
		if cross.length_squared() <= 0.000001:
			continue
		var normal := cross.normalized()
		var center := (a + b + c) / 3.0
		if normal.y > 0.35 and center.y > best_height:
			best_height = center.y
			best = {"point": center, "normal": normal}
	return best


func _ray_hit(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	return _world.get_world_3d().direct_space_state.intersect_ray(query)


func _is_rigid(basis: Basis) -> bool:
	return basis.x.length_squared() > 0.99 and basis.y.length_squared() > 0.99 \
		and basis.z.length_squared() > 0.99 \
		and absf(basis.x.length() - 1.0) < 0.001 \
		and absf(basis.y.length() - 1.0) < 0.001 \
		and absf(basis.z.length() - 1.0) < 0.001


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
