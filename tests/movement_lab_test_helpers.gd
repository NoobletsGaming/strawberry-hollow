extends RefCounted

const GYM_SCENE_PATH := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"


static func open_gym(tree: SceneTree, settle_ticks: int = 8) -> Node3D:
	var packed := load(GYM_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var gym := packed.instantiate() as Node3D
	if gym == null:
		return null
	tree.root.add_child(gym)
	tree.current_scene = gym
	for _tick in settle_ticks:
		await tree.physics_frame
	return gym


static func runner(gym: Node) -> ParkourController:
	return gym.get_node_or_null("ChibiRunner") as ParkourController


static func lab(gym: Node) -> Node3D:
	return gym.get_node_or_null("MovementLab") as Node3D


static func route_start(lab_node: Node, marker_name: String) -> Marker3D:
	if lab_node == null:
		return null
	return lab_node.get_node_or_null("RouteStarts/" + marker_name) as Marker3D


static func set_profile(runner_node: ParkourController, adaptive: bool) -> void:
	runner_node.adaptive_grounded_movement = adaptive
	runner_node.chibi_input.set_adaptive_facing_enabled(adaptive)
	if runner_node.anim_ctrl != null:
		runner_node.anim_ctrl.set_adaptive_traversal_enabled(adaptive)


static func respawn_at(runner_node: ParkourController, marker: Marker3D) -> void:
	runner_node.chibi_input.set_touch_move(Vector2.ZERO)
	runner_node.chibi_input.set_touch_jump(false)
	runner_node.velocity = Vector3.ZERO
	runner_node.reset_for_respawn(marker.global_position)
	runner_node.global_rotation = marker.global_rotation
	runner_node.camera_ctrl.yaw = marker.global_rotation.y
	runner_node.camera_ctrl.reset_after_teleport(true)


static func wait_ticks(tree: SceneTree, count: int) -> void:
	for _tick in count:
		await tree.physics_frame
		await tree.process_frame
