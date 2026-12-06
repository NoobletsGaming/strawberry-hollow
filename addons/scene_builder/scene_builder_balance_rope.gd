@tool
extends RefCounted

const POST_SCENE := preload("res://features/stations/balance_rope/balance_rope_post.tscn")
const ROPE_SCENE := preload("res://features/stations/balance_rope/balance_rope.tscn")
const PREVIEW_COLOR := Color(0.43, 0.91, 0.75, 0.78)
const SNAP_COLOR := Color(1.0, 0.79, 0.36, 0.91)
const INVALID_COLOR := Color(1.0, 0.34, 0.27, 0.86)

class Span:
	var posts: Array[BalanceRopePost] = []
	var anchors := PackedVector3Array()
	var heights := PackedFloat32Array()
	var first_route: BalanceRope
	var last_route: BalanceRope
	var first_index := 0
	var last_index := 1
	var error := ""

var active := false
var _scene: Node3D
var _manager: Object
var _button: Button
var _status: Label
var _preview: Node3D
var _has_first := false
var _first_post: BalanceRopePost
var _first_base := Vector3.ZERO


func setup(button: Button, status: Label, manager: Object) -> void:
	_button = button
	_status = status
	_manager = manager


func begin(scene: Node3D) -> void:
	cancel()
	if scene == null:
		return
	_scene = scene
	_button.set_pressed_no_signal(true)
	_status.show()
	_status.text = "Click the ground or an existing balance-rope post."
	active = true


func cancel() -> void:
	_clear_preview()
	active = false
	_has_first = false
	_first_post = null
	_scene = null
	_button.set_pressed_no_signal(false)
	_status.hide()


func forward_input(camera: Camera3D, event: InputEvent) -> EditorPlugin.AfterGUIInput:
	if event is InputEventKey and event.is_pressed() and event.keycode == KEY_ESCAPE:
		cancel()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if not (event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT)) and not event.alt_pressed:
			_update_pointer(camera, event.position, false, event.ctrl_pressed)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.alt_pressed and not event.shift_pressed:
		if event.pressed:
			_update_pointer(camera, event.position, true, event.ctrl_pressed)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	return EditorPlugin.AFTER_GUI_INPUT_PASS


func _update_pointer(camera: Camera3D, screen: Vector2, place: bool, chain: bool) -> void:
	_clear_preview()
	if _has_first and _first_post != null and (not is_instance_valid(_first_post) or not _first_post.is_inside_tree()):
		_has_first = false
		_first_post = null
	var world := camera.get_world_3d()
	var origin := camera.project_ray_origin(screen)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen) * 1000.0)
	var hit := world.direct_space_state.intersect_ray(query)
	_status.text = "Hover over the ground or an existing balance-rope post."
	if hit.is_empty():
		return
	var post := hit.collider as BalanceRopePost
	if post != null and post.owner != _scene:
		_status.text = "Select a balance-rope post owned by this scene."
		return
	if post == null and (hit.normal as Vector3).y < 0.55:
		return
	var base: Vector3 = post.global_position if post != null else hit.position
	_preview = Node3D.new()
	_preview.name = "BalanceRopeDrawPreview"
	_scene.add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	_preview.top_level = true
	_preview.global_transform = Transform3D.IDENTITY
	_draw_post(base, post != null)
	if not _has_first:
		_status.text = "Click to reuse this post." if post != null else "Click to start here."
		if post != null and not _is_route_end(post):
			_status.text = "This post already connects two spans."
			return
		if place:
			_has_first = true
			_first_post = post
			_first_base = base
			_status.text = "Move the pointer to preview the next span."
		return

	var span := _plan_span(post, base)
	var first_anchor := _anchor(_first_post, _first_base)
	var last_anchor := _anchor(post, base)
	if not span.error.is_empty():
		_draw_connector(first_anchor, last_anchor, INVALID_COLOR, 0.024)
		_status.text = span.error
		return
	if _first_post == null:
		_draw_post(_first_base, false)
	var path := BalanceRopePath.new()
	path.build(span.anchors, span.heights)
	var mesh := BalanceRope.make_rope_mesh(path)
	_draw_mesh(mesh, PREVIEW_COLOR)
	_status.text = "Click to finish · Ctrl+click to add another span · Esc to stop"
	if place:
		var last_post := _commit_span(span, base)
		_clear_preview()
		if chain:
			_first_post = last_post
			_first_base = last_post.global_position
			_status.text = "Move the pointer to preview the next span."
		else:
			cancel()


func _route_for(post: BalanceRopePost) -> BalanceRope:
	if post == null:
		return null
	for node in _scene.get_tree().get_nodes_in_group(&"balance_rope_routes"):
		var route := node as BalanceRope
		if route.owner == _scene and route.posts().has(post):
			return route
	return null


func _is_route_end(post: BalanceRopePost) -> bool:
	var route := _route_for(post)
	if route == null:
		return true
	var ordered := route.posts()
	return post == ordered.front() or post == ordered.back()


func _plan_span(last: BalanceRopePost, last_base: Vector3) -> Span:
	var span := Span.new()
	span.first_route = _route_for(_first_post)
	span.last_route = _route_for(last)
	if last != null and last == _first_post:
		span.error = "Choose a different end post."
		return span
	if span.first_route != null and span.first_route == span.last_route:
		span.error = "Choose a post outside this route to keep the chain open."
		return span
	if not _is_route_end(_first_post) or not _is_route_end(last):
		span.error = "This post already connects two spans."
		return span
	if span.first_route != null:
		span.posts.assign(span.first_route.posts())
		if span.posts.front() == _first_post:
			span.posts.reverse()
	else:
		span.posts.append(_first_post)
	span.first_index = span.posts.size() - 1
	span.last_index = span.posts.size()
	if span.last_route != null:
		var tail := span.last_route.posts()
		if tail.back() == last:
			tail.reverse()
		span.posts.append_array(tail)
	else:
		span.posts.append(last)
	for i in span.posts.size():
		var post := span.posts[i]
		span.anchors.append(_anchor(post, _first_base if i == span.first_index else last_base))
		span.heights.append(post.grip_height() if post != null else BalanceRopePost.GRIP_HEIGHT)
	span.error = BalanceRopePath.validation_error(span.anchors)
	return span


func _commit_span(span: Span, last_base: Vector3) -> BalanceRopePost:
	_create_undo_action()
	if span.posts[span.first_index] == null:
		span.posts[span.first_index] = _record_new_post(_first_base)
	if span.posts[span.last_index] == null:
		span.posts[span.last_index] = _record_new_post(last_base)
	var route := span.first_route if span.first_route != null else span.last_route
	if route == null:
		route = ROPE_SCENE.instantiate() as BalanceRope
		_record_new_node(route)
	else:
		_manager.add_undo_property(route, &"post_paths", route.post_paths.duplicate())
	_add_do_method(route, &"set_posts", [span.posts])
	if span.first_route != null and span.last_route != null:
		var merged := span.last_route
		var parent := merged.get_parent()
		_add_do_method(parent, &"remove_child", [merged])
		_add_undo_method(parent, &"add_child", [merged, true])
		_manager.add_undo_property(merged, &"owner", _scene)
		_manager.add_undo_reference(merged)
	_manager.commit_action()
	return span.posts[span.last_index]


func _create_undo_action() -> void:
	if _manager.get_class() != "UndoRedo":
		_manager.create_action("Place balance rope span", UndoRedo.MERGE_DISABLE, _scene)
	else:
		_manager.create_action("Place balance rope span", UndoRedo.MERGE_DISABLE)


func _record_new_post(base: Vector3) -> BalanceRopePost:
	var post := POST_SCENE.instantiate() as BalanceRopePost
	_record_new_node(post)
	_manager.add_do_property(post, &"global_position", base)
	return post


func _record_new_node(node: Node3D) -> void:
	_add_do_method(_scene, &"add_child", [node, true])
	_manager.add_do_property(node, &"owner", _scene)
	_manager.add_undo_property(node, &"owner", null)
	_add_undo_method(_scene, &"remove_child", [node])
	_manager.add_do_reference(node)


func _add_do_method(target: Object, method: StringName, arguments: Array) -> void:
	_add_action_method(&"add_do_method", target, method, arguments)


func _add_undo_method(target: Object, method: StringName, arguments: Array) -> void:
	_add_action_method(&"add_undo_method", target, method, arguments)


func _add_action_method(manager_method: StringName, target: Object, method: StringName, arguments: Array) -> void:
	if _manager.get_class() == "UndoRedo":
		_manager.call(manager_method, Callable(target, method).bindv(arguments))
	else:
		var call_arguments: Array = [target, method]
		call_arguments.append_array(arguments)
		_manager.callv(manager_method, call_arguments)


func _anchor(post: BalanceRopePost, base: Vector3) -> Vector3:
	return post.attachment() if post != null else base + Vector3.UP * BalanceRopePost.ATTACH_HEIGHT


func _draw_post(base: Vector3, snapped: bool) -> void:
	var height := BalanceRopePost.ATTACH_HEIGHT + BalanceRopePost.GRIP_HEIGHT
	_draw_connector(base, base + Vector3.UP * (height + 0.15),
		SNAP_COLOR if snapped else PREVIEW_COLOR, 0.10 if snapped else 0.062)
	var marker := SphereMesh.new()
	marker.radius = 0.12
	marker.height = 0.24
	marker.radial_segments = 12
	marker.rings = 5
	_draw_mesh(marker, SNAP_COLOR if snapped else PREVIEW_COLOR).position = base + Vector3.UP * BalanceRopePost.ATTACH_HEIGHT


func _draw_connector(start: Vector3, end: Vector3, tint: Color, radius: float) -> void:
	var offset := end - start
	if offset.length_squared() < 0.00001:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = offset.length()
	mesh.radial_segments = 12
	mesh.rings = 1
	var item := _draw_mesh(mesh, tint)
	item.position = start.lerp(end, 0.5)
	item.basis = Basis(Quaternion(Vector3.UP, offset.normalized()))


func _draw_mesh(mesh: Mesh, tint: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.add_child(item)
	return item


func _clear_preview() -> void:
	if is_instance_valid(_preview):
		_preview.free()
	_preview = null
