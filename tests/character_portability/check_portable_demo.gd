extends "res://tests/sandboxed_test.gd"
## Runtime checks for the portable player, a second bare actor, and the scene's
## native animation integration.

const DEMO_SCENE := "res://tests/character_portability/portable_demo.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(DEMO_SCENE) as PackedScene
	if not _check(packed != null, "Standalone course scene loads"):
		_finish()
		return
	var demo := packed.instantiate()
	root.add_child(demo)
	await process_frame
	await physics_frame

	var player := demo.get_node_or_null("Player") as ChibiPlayer
	var bare_actor := demo.get_node_or_null("BareActor") as Node3D
	var has_player := _check(player != null, "Course creates the ChibiPlayer wrapper")
	var has_bare_actor := _check(bare_actor != null, "Course creates a separate bare Chibi actor")
	if not has_player or not has_bare_actor:
		_finish()
		return

	var chibi := player.chibi
	_check(chibi != null and chibi.name == "Chibi", "Public chibi property points at child Chibi")
	_check(player.get_node_or_null("CameraRig") != null, "Wrapper owns CameraRig")
	_check(player.is_processing_unhandled_input(), "Enabled wrapper receives local input")

	var player_cameras := player.find_children("*", "Camera3D", true, false)
	var bare_cameras := bare_actor.find_children("*", "Camera3D", true, false)
	_check(player_cameras.size() == 1, "Wrapper supplies exactly one camera")
	_check(bare_cameras.is_empty(), "Bare actor has no camera")
	if player_cameras.size() == 1:
		var camera := player_cameras[0] as Camera3D
		_check(camera.current, "Wrapper camera becomes the active camera")
	_check(not bare_actor.is_processing_input() and not bare_actor.is_processing_unhandled_input(),
		"Bare actor does not claim local input")

	var animation_trees := chibi.find_children("*", "AnimationTree", true, false)
	_check(animation_trees.size() == 1, "Chibi has one native AnimationTree")
	if animation_trees.size() == 1:
		_check((animation_trees[0] as AnimationTree).active,
			"Native AnimationTree is active in the clean project")
	var animation_players := chibi.find_children("*", "AnimationPlayer", true, false)
	_check(animation_players.size() == 1, "Imported Chibi model has one AnimationPlayer")
	if animation_players.size() == 1:
		var animation_player := animation_players[0] as AnimationPlayer
		_check(animation_player.has_animation("chibi/Idle"), "Preset exposes its stable idle clip")
		_check(animation_player.has_animation("chibi/Jog_Fwd"), "Preset exposes its stable jog clip")
		_check(animation_player.has_animation("chibi/Run_Fwd"), "Preset exposes its stable forward run clip")
		var presenter := chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
		_check(presenter._clip_sources.get(&"Run_Fwd") == &"native", "Minimal install uses the embedded forward run")
		_check(
			is_equal_approx(presenter._directional_cycle_distance(&"Run", Vector2.DOWN, 4.8), 1.52448),
			"Minimal install keeps the embedded run's original cycle distance"
		)
		var graph := presenter.animation_tree.tree_root as AnimationNodeStateMachine
		var locomotion := graph.get_node(&"Locomotion") as AnimationNodeBlendTree
		var run_space := locomotion.get_node(&"RunDirections") as AnimationNodeBlendSpace2D
		var run_node: AnimationNodeAnimation
		for index in run_space.get_blend_point_count():
			if run_space.get_blend_point_name(index) == &"Run_Fwd":
				run_node = run_space.get_blend_point_node(index) as AnimationNodeAnimation
				break
		_check(
			run_node != null and run_node.play_mode == AnimationNodeAnimation.PLAY_MODE_BACKWARD,
			"Embedded forward run keeps its reversed playback"
		)

	var skeleton := chibi.get_node_or_null("VisualPivot/ChibiModel/Armature/Skeleton3D") as Skeleton3D
	_check(skeleton != null, "Portable Chibi retains its imported Skeleton3D")
	if skeleton != null:
		var pose_modifier := skeleton.get_node_or_null("PoseModifier") as ShPoseModifier3D
		_check(pose_modifier != null, "Portable rig includes the single ordered pose modifier")
		if pose_modifier != null:
			var motion_script := pose_modifier.acting_adapter.get_script() as Script if pose_modifier.acting_adapter != null else null
			_check(
				motion_script != null
					and motion_script.resource_path == "res://features/character/chibi_accessory_motion.gd",
				"Accessory motion adapter resolves from the portable character files"
			)
		_check(skeleton.find_bone("scarf_b_01") >= 0, "Portable rig includes the scarf motion bone")
		_check(skeleton.find_bone("ahoge_01") >= 0, "Portable rig includes the sprout motion bone")

	var animation_presenter := chibi.get_node_or_null("AnimationPresenter")
	var exposes_wind_velocity := false
	if animation_presenter != null:
		for property: Dictionary in animation_presenter.get_property_list():
			if property.get("name") == "wind_velocity" and property.get("type") == TYPE_VECTOR3:
				exposes_wind_velocity = true
				break
	_check(exposes_wind_velocity, "Portable presenter exposes world-space wind velocity")

	var player_start := chibi.global_position
	var bare_start := bare_actor.global_position
	player.call("set_touch_move", Vector2(0.0, -1.0))
	for _frame in 60:
		await physics_frame
	var player_distance := chibi.global_position.distance_to(player_start)
	var bare_distance := bare_actor.global_position.distance_to(bare_start)
	_check(player_distance > 0.8, "Portable wrapper moves its child in the clean project")
	_check(bare_distance < 0.05, "Touch movement does not steer the bare actor")

	player.call("reset_player")
	await physics_frame
	player.call("set_controls_enabled", false)
	var disabled_position := chibi.global_position
	player.call("set_touch_move", Vector2(0.0, -1.0))
	for _frame in 30:
		await physics_frame
	_check(chibi.global_position.distance_to(disabled_position) < 0.05,
		"Disabled wrapper ignores local movement input")

	player.call("reset_player")
	await physics_frame
	_check(chibi.global_position.distance_to(player_start) < 0.1,
		"reset_player restores the wrapper's original foot position")
	var resolved_velocity: Vector3 = chibi.get("velocity")
	_check(resolved_velocity.length() < 0.1, "reset_player clears resolved movement")
	_check(bare_actor.global_position.distance_to(bare_start) < 0.05,
		"Resetting the player leaves the bare actor independent")

	_finish()


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition


func _finish() -> void:
	print("=== CHIBI PLAYER PORTABILITY DEMO: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
