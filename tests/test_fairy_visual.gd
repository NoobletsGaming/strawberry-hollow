extends "res://tests/sandboxed_test.gd"

const FAIRY_SCENE: PackedScene = preload("res://features/fairies/fairy_visual.tscn")
const REQUIRED_BONES := ["root", "body", "head", "arm_l", "arm_r", "wing_l", "wing_r", "leg_l", "leg_r"]

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fairy := FAIRY_SCENE.instantiate() as FairyVisual
	root.add_child(fairy)
	await process_frame
	var scale_node := fairy.get_node_or_null("MeterScale") as Node3D
	_check(fairy.rotation.y > 3.0, "fairy visual faces Chibi's forward convention")
	_check(scale_node != null and scale_node.scale.is_equal_approx(Vector3.ONE * 0.01), "centimeter conversion is applied once on visual child")

	var skeleton := _find_type(fairy, "Skeleton3D") as Skeleton3D
	_check(skeleton != null and skeleton.get_bone_count() == 9, "imported Pip skeleton has nine bones")
	if skeleton != null:
		for bone_name in REQUIRED_BONES:
			_check(skeleton.find_bone(bone_name) >= 0, "Pip skeleton includes %s" % bone_name)

	var player := _find_type(fairy, "AnimationPlayer") as AnimationPlayer
	_check(player != null, "imported Pip AnimationPlayer is present")
	if player != null:
		var imported := player.get_animation_library(&"")
		_check(imported != null and imported.has_animation(&"Anim_Pip_HoverWave"), "authored hover clip imported")
		_check(imported != null and imported.has_animation(&"Anim_Pip_Celebrate"), "authored celebrate clip imported")
		var hover := player.get_animation(&"fairy_runtime/hover")
		var celebrate := player.get_animation(&"fairy_runtime/celebrate")
		_check(hover != null and hover.loop_mode == Animation.LOOP_LINEAR, "private hover clip loops")
		_check(celebrate != null and celebrate.loop_mode == Animation.LOOP_NONE, "private celebrate clip is one-shot")
		_check(player.current_animation == &"fairy_runtime/hover", "hover starts automatically")
		fairy.play_celebrate()
		_check(player.current_animation == &"fairy_runtime/celebrate", "play_celebrate plays celebrate")
		fairy.play_hover()
		_check(player.current_animation == &"fairy_runtime/hover", "play_hover returns to hover")
		fairy.play_celebrate()
		player.advance(player.current_animation_length + 0.1)
		_check(player.current_animation == &"fairy_runtime/hover", "finished celebrate returns to hover")

	var height := _visual_height(fairy)
	_check(absf(height - 0.615) < 0.03, "visual height %.3fm matches the 0.615m Pip reference" % height)
	print("Fairy visual checks: %d failures; height %.3fm" % [failures, height])
	quit(1 if failures > 0 else 0)


func _find_type(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for child in node.get_children():
		var result := _find_type(child, type_name)
		if result != null:
			return result
	return null


func _visual_height(node: Node3D) -> float:
	var min_y := INF
	var max_y := -INF
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_meshes(node, mesh_nodes)
	for mesh_node in mesh_nodes:
		var bounds := mesh_node.get_aabb()
		for corner_index in range(8):
			var corner := Vector3(
				bounds.position.x + (bounds.size.x if corner_index & 1 else 0.0),
				bounds.position.y + (bounds.size.y if corner_index & 2 else 0.0),
				bounds.position.z + (bounds.size.z if corner_index & 4 else 0.0)
			)
			var world_corner := mesh_node.global_transform * corner
			min_y = minf(min_y, world_corner.y)
			max_y = maxf(max_y, world_corner.y)
	return max_y - min_y


func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, result)


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: %s" % description)
