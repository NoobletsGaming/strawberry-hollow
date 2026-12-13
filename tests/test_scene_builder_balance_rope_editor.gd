extends "res://tests/sandboxed_test.gd"

const DRAW_TOOL := preload("res://addons/scene_builder/scene_builder_balance_rope.gd")
const POST_SCENE := preload("res://features/stations/balance_rope/balance_rope_post.tscn")
const ROPE_SCENE := preload("res://features/stations/balance_rope/balance_rope.tscn")
const SAVE_PATH := "user://scene_builder_balance_rope_editor_check.tscn"

var _scene_root: Node3D
var _camera: Camera3D
var _draw: RefCounted
var _manager: UndoRedo
var _button: Button
var _status: Label
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_scene_root = Node3D.new()
	_scene_root.name = "BalanceRopeDrawProbe"
	root.add_child(_scene_root)
	_add_ground()
	_camera = Camera3D.new()
	_camera.position = Vector3(0.0, 18.0, 18.0)
	_scene_root.add_child(_camera)
	_camera.look_at(Vector3.ZERO)
	_camera.current = true
	var post_a := _add_post("StartPost", Vector3(-2.0, 0.0, -2.0))
	var post_b := _add_post("FarPost", Vector3(-2.0, 0.0, 2.0))
	var route := ROPE_SCENE.instantiate() as BalanceRope
	route.name = "BalanceRope"
	_scene_root.add_child(route)
	route.owner = _scene_root
	route.set_posts([post_a, post_b])
	_add_unrelated_block()

	_button = Button.new()
	_status = Label.new()
	root.add_child(_button)
	root.add_child(_status)
	_manager = UndoRedo.new()
	_draw = DRAW_TOOL.new()
	_draw.setup(_button, _status, _manager)
	await physics_frame
	await physics_frame

	_verify_existing_post_reuse(route, post_a, post_b)
	await _verify_preview_and_chain(route, post_a, post_b)
	await _verify_finish_and_escape(route)
	_verify_undo_redo(route)
	await _verify_save_reopen_and_move(route)

	_draw.cancel()
	_manager.clear_history()
	_manager.free()
	_scene_root.free()
	_button.free()
	_status.free()
	quit(0 if _failures == 0 else 1)


func _add_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var shape := BoxShape3D.new()
	shape.size = Vector3(30.0, 0.1, 30.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	ground.add_child(collision)
	_scene_root.add_child(ground)
	ground.owner = _scene_root
	collision.owner = _scene_root
	ground.position.y = -0.05


func _add_post(node_name: String, position: Vector3) -> BalanceRopePost:
	var post := POST_SCENE.instantiate() as BalanceRopePost
	post.name = node_name
	_scene_root.add_child(post)
	post.owner = _scene_root
	post.global_position = position
	return post


func _add_unrelated_block() -> StaticBody3D:
	var block := StaticBody3D.new()
	block.name = "UnrelatedBlock"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 1.0, 1.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	block.add_child(collision)
	_scene_root.add_child(block)
	block.owner = _scene_root
	collision.owner = _scene_root
	block.position = Vector3(4.0, 0.5, 0.0)
	return block


func _verify_existing_post_reuse(route: BalanceRope, post_a: BalanceRopePost, post_b: BalanceRopePost) -> void:
	var screen := _screen_for(post_a.global_position + Vector3.UP * BalanceRopePost.ATTACH_HEIGHT)
	var hit := _raycast(screen)
	_assert(not hit.is_empty() and hit.collider == post_a, "viewport ray hits the existing rope post")
	_draw.begin(_scene_root)
	_hover(screen)
	_assert(_draw.active and _draw._preview != null, "draw mode displays its live first-post preview")
	_assert(_preview_uses_color(DRAW_TOOL.SNAP_COLOR), "hovering an existing rope post highlights it for reuse")
	_click(screen)
	_assert(_draw._has_first and _draw._first_post == post_a, "first click reuses the original post node")
	_assert(_posts_in_scene().size() == 2 and route.posts() == [post_a, post_b], "reusing the first post creates no duplicate")

	var other_screen := _screen_for(Vector3(4.0, 1.0, 0.0))
	var other_hit := _raycast(other_screen)
	_assert(not other_hit.is_empty() and other_hit.collider is StaticBody3D and not other_hit.collider is BalanceRopePost,
		"probe distinguishes an unrelated collider from a rope post")
	_draw.cancel()
	_draw.begin(_scene_root)
	_hover(other_screen)
	_click(other_screen)
	_assert(_draw._has_first and _draw._first_post == null, "unrelated colliders do not snap as rope posts")
	_draw.cancel()


func _verify_preview_and_chain(route: BalanceRope, post_a: BalanceRopePost, post_b: BalanceRopePost) -> void:
	_draw.begin(_scene_root)
	_click(_screen_for(post_a.global_position + Vector3.UP * BalanceRopePost.ATTACH_HEIGHT))
	var point_c := Vector3(2.0, 0.0, -2.0)
	var screen_c := _screen_for(point_c)
	_hover(screen_c)
	_assert(_preview_has_rope_mesh(), "moving the pointer draws the curved rope span preview")
	_assert(_preview_uses_color(DRAW_TOOL.PREVIEW_COLOR), "the uncommitted span uses the live-preview tint")
	var packed_preview := PackedScene.new()
	_assert(packed_preview.pack(_scene_root) == OK, "scene packs while the transient preview is visible")
	var preview_reopen := packed_preview.instantiate() as Node3D
	_assert(preview_reopen.get_node_or_null("BalanceRopeDrawPreview") == null,
		"transient viewport preview is absent from the packed scene")
	preview_reopen.free()

	_click(screen_c, true)
	var post_c := _find_post_at(Vector3(2.0, 0.0, -2.0))
	_assert(post_c != null and _draw.active and _draw._has_first and _draw._first_post == post_c,
		"Ctrl+click commits a span and starts the next one at its end post")
	_assert(route.posts().size() == 3 and route.posts().has(post_a) and route.posts().has(post_b)
		and route.posts().has(post_c), "the chained span shares both existing posts and the new endpoint")
	_assert(_posts_in_scene().size() == 3, "chaining creates only its single new post")


func _verify_finish_and_escape(route: BalanceRope) -> void:
	var point_d := Vector3(2.0, 0.0, 2.0)
	var screen_d := _screen_for(point_d)
	_hover(screen_d)
	_assert(_preview_has_rope_mesh(), "the next chained span previews before placement")
	_click(screen_d)
	var post_d := _find_post_at(point_d)
	_assert(not _draw.active and not _button.button_pressed and _draw._preview == null,
		"plain click commits the span and finishes draw mode")
	_assert(post_d != null and route.posts().size() == 4 and route.posts().has(post_d),
		"plain click adds its endpoint to the shared route")
	_assert(_posts_in_scene().size() == 4, "two committed spans add exactly two posts")

	var before_escape := route.posts().duplicate()
	_draw.begin(_scene_root)
	var endpoint_screen := _screen_for(post_d.global_position + Vector3.UP * BalanceRopePost.ATTACH_HEIGHT)
	_click(endpoint_screen)
	_hover(_screen_for(Vector3(6.0, 0.0, 2.0)))
	_assert(_draw._preview != null, "a new uncommitted span is previewed before Escape")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_draw.forward_input(_camera, escape)
	_assert(not _draw.active and not _button.button_pressed and _draw._preview == null,
		"Escape clears the preview and exits drawing")
	_assert(route.posts() == before_escape and _posts_in_scene().size() == 4,
		"Escape discards only the uncommitted span")


func _verify_undo_redo(route: BalanceRope) -> void:
	var endpoint := _find_post_at(Vector3(2.0, 0.0, 2.0))
	var undone := _manager.undo()
	_assert(undone and _posts_in_scene().size() == 3 and endpoint.get_parent() == null and endpoint.owner == null,
		"one undo removes only the last committed span and its new post")
	_assert(route.posts().size() == 3, "undo restores the prior linked route")
	var redone := _manager.redo()
	_assert(redone and _posts_in_scene().size() == 4 and endpoint.get_parent() == _scene_root,
		"redo restores the same endpoint node")
	_assert(route.posts().size() == 4 and route.posts().has(endpoint), "redo restores the saved post link")


func _verify_save_reopen_and_move(route: BalanceRope) -> void:
	var post_c := _find_post_at(Vector3(2.0, 0.0, -2.0))
	var before := route.geometry.points.duplicate()
	post_c.global_position.y += 0.2
	route.call("_refresh")
	_assert(route.posts().has(post_c) and route.geometry.points != before,
		"moving a connected post keeps the link and refreshes the generated rope path")

	var packed := PackedScene.new()
	_assert(packed.pack(_scene_root) == OK, "the authored route packs after a connected post moves")
	var save_error := ResourceSaver.save(packed, SAVE_PATH)
	_assert(save_error == OK, "the authored route scene saves")
	var loaded := ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	_assert(loaded != null, "the saved route scene reloads from disk")
	if loaded != null:
		var reopened := loaded.instantiate() as Node3D
		root.add_child(reopened)
		await process_frame
		var reopened_route := reopened.get_node_or_null("BalanceRope") as BalanceRope
		_assert(reopened_route != null and reopened_route.posts().size() == 4,
			"all post links resolve after reopening the scene")
		if reopened_route != null and reopened_route.posts().size() == 4:
			var moved_post := reopened_route.posts()[2]
			_assert(is_equal_approx(moved_post.global_position.y, 0.2), "the moved post position survives reopening")
			var before_reopen_move := reopened_route.geometry.points.duplicate()
			moved_post.global_position.x += 0.35
			reopened_route.call("_refresh")
			_assert(reopened_route.posts()[2] == moved_post and reopened_route.geometry.points != before_reopen_move,
				"a reopened post can move and update its existing route link")
		reopened.free()
		await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _screen_for(point: Vector3) -> Vector2:
	return _camera.unproject_position(point)


func _hover(screen: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = screen
	_draw.forward_input(_camera, event)


func _click(screen: Vector2, chain := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.ctrl_pressed = chain
	event.position = screen
	_draw.forward_input(_camera, event)


func _raycast(screen: Vector2) -> Dictionary:
	var origin := _camera.project_ray_origin(screen)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + _camera.project_ray_normal(screen) * 1000.0)
	return _camera.get_world_3d().direct_space_state.intersect_ray(query)


func _posts_in_scene() -> Array[BalanceRopePost]:
	var result: Array[BalanceRopePost] = []
	for child in _scene_root.get_children():
		if child is BalanceRopePost:
			result.append(child)
	return result


func _find_post_at(position: Vector3) -> BalanceRopePost:
	for post in _posts_in_scene():
		if post.global_position.is_equal_approx(position):
			return post
	return null


func _preview_uses_color(expected: Color) -> bool:
	if _draw._preview == null:
		return false
	for child in _draw._preview.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null:
			continue
		var material := mesh.material_override as StandardMaterial3D
		if material != null and material.albedo_color.is_equal_approx(expected):
			return true
	return false


func _preview_has_rope_mesh() -> bool:
	if _draw._preview == null:
		return false
	for child in _draw._preview.get_children():
		var mesh := child as MeshInstance3D
		if mesh != null and mesh.mesh is ArrayMesh and mesh.mesh.get_surface_count() > 0:
			return true
	return false


func _assert(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
