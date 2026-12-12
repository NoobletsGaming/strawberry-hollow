extends Node3D
## Owns the visit-local controls, checkpoint selection, and reset boundary for
## the solo Nature Obstacle Course. This scene intentionally has no save,
## progression, LAN, or world-clock binding. It has a world session without
## simulation.

const COURSE_CONTROLS_SCENE := preload("res://levels/nature_obstacle_course/controls/course_controls.tscn")
const RUNNER_AUTOMATIC_REACTIONS_SCRIPT := preload(
	"res://features/runner/expressions/scripts/runner_automatic_reactions.gd"
)
const RESETTABLE_GROUP: StringName = &"nature_course_resettable"
const PLACEMENT_SPOT_GROUP: StringName = &"nature_course_place_spot"
const FALL_RECOVERY_GROUP: StringName = &"nature_course_fall_recovery"
const COURSE_ITEM_ID: StringName = &"material.river_pebble"
const DEFAULT_CAMERA_PITCH := -0.22

## This visit is the only normal route that opts the production runner into
## Adaptive grounded movement. Keep the developer Baseline route in the same
## scene so both profiles use identical fixtures and reset behavior.
@export var adaptive_grounded_movement_enabled := true

@onready var runner: ParkourController = get_node_or_null("Runner") as ParkourController
@onready var checkpoint_root: Node3D = get_node_or_null("Checkpoints") as Node3D

## This visit's world session, created in _ready() and freed with the level. Pass it down; never look it up.
var world_session: WorldSession

var _checkpoints: Array[Marker3D] = []
var _selected_checkpoint_index := 0
var _course_controls: CanvasLayer
var _camera_ctrl: ChibiCameraController
var _touch_hud: TouchControlsHUD
var _runner_automatic_reactions: Node
var _fall_recovery_queued := false


func _ready() -> void:
	world_session = LivingWorld.open(self, &"nature_obstacle_course", runner, false)
	_collect_checkpoints()
	if runner == null:
		push_error("NatureObstacleCourse needs a direct child named Runner.")
		return
	_camera_ctrl = runner.camera_ctrl
	_touch_hud = runner.touch_hud
	if checkpoint_root == null or _checkpoints.is_empty():
		push_error("NatureObstacleCourse needs ordered Marker3D children under Checkpoints.")
		return
	_configure_course_terrain()

	# ParkourController changes the capsule dimensions while sliding. Duplicate
	# the scene resource before the first physics tick so this visit cannot mutate
	# the authored runner resource used by another instance.
	if runner.collision_shape != null and runner.collision_shape.shape != null:
		runner.collision_shape.shape = runner.collision_shape.shape.duplicate(true)
	var developer_baseline := OS.get_cmdline_user_args().has("--nature-baseline")
	runner.adaptive_grounded_movement = adaptive_grounded_movement_enabled and not developer_baseline
	if runner.chibi_input != null:
		runner.chibi_input.set_adaptive_facing_enabled(runner.adaptive_grounded_movement)
	if runner.anim_ctrl != null:
		runner.anim_ctrl.set_adaptive_traversal_enabled(runner.adaptive_grounded_movement)
	_setup_runner_automatic_reactions()

	_course_controls = COURSE_CONTROLS_SCENE.instantiate() as CanvasLayer
	_course_controls.name = "CourseControls"
	_course_controls.call("bind", self, _touch_hud)
	add_child(_course_controls)
	if is_instance_valid(_touch_hud) and _course_controls.has_method("take_pause_page"):
		_touch_hud.bind_course_pause_page(
			_course_controls.call("take_pause_page") as Control
		)
	_bind_course_fixtures()

	_selected_checkpoint_index = 0
	restart_from_checkpoint()


func _configure_course_terrain() -> void:
	var course_terrain := get_node_or_null("Terrain") as Terrain3D
	if course_terrain == null:
		return
	var mouse_viewport := course_terrain.get_node_or_null("MouseViewport") as SubViewport
	if mouse_viewport != null:
		# Course ground contact uses physics. The 2x2 editor-picking viewport is
		# unnecessary at runtime and produces mipmap bounds warnings on Mobile.
		mouse_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
func _collect_checkpoints() -> void:
	_checkpoints.clear()
	if checkpoint_root == null:
		return
	for child in checkpoint_root.get_children():
		if child is Marker3D:
			_checkpoints.append(child as Marker3D)


func get_checkpoint_count() -> int:
	return _checkpoints.size()


func get_checkpoint_id(index: int) -> StringName:
	var checkpoint := _checkpoint_at(index)
	if checkpoint == null:
		return &""
	return StringName(str(checkpoint.get_meta(&"checkpoint_id", checkpoint.name)))


func get_checkpoint_label(index: int) -> String:
	var checkpoint := _checkpoint_at(index)
	if checkpoint == null:
		return ""
	return str(checkpoint.get_meta(&"display_name", checkpoint.name))


func get_selected_checkpoint_index() -> int:
	return _selected_checkpoint_index


func get_active_movement_profile() -> StringName:
	if is_instance_valid(runner) and runner.adaptive_grounded_movement:
		return &"adaptive"
	return &"baseline"


func select_checkpoint(index: int) -> bool:
	if index < 0 or index >= _checkpoints.size():
		return false
	_selected_checkpoint_index = index
	_refresh_controls()
	return true


func cycle_checkpoint(direction: int) -> bool:
	if direction == 0 or _checkpoints.is_empty():
		return false
	var next_index := posmod(_selected_checkpoint_index + direction, _checkpoints.size())
	return select_checkpoint(next_index)


## Reset the selected checkpoint. Passing an index selects and resets that
## checkpoint in one operation; a negative index keeps the current selection.
func restart_from_checkpoint(index: int = -1) -> bool:
	if index >= 0 and not select_checkpoint(index):
		return false
	var checkpoint := _checkpoint_at(_selected_checkpoint_index)
	if runner == null or checkpoint == null:
		return false

	var chibi_input := runner.chibi_input
	var touch_hud := _touch_hud
	var touch_was_suppressed := false
	if is_instance_valid(touch_hud):
		touch_was_suppressed = touch_hud.is_gameplay_input_suppressed()
		touch_hud.set_gameplay_input_suppressed(true)
	if chibi_input != null:
		chibi_input.set_gameplay_input_suppressed(true)
		chibi_input.clear_touch_input()
		chibi_input.guard_current_look_until_released()
		chibi_input.guard_adaptive_facing_until_released()

	_reset_visit_inventory()
	_reset_course_fixtures()
	var carry_presenter := runner.get_node_or_null("ChibiRigBinder/ChibiCarryPresenter")
	if is_instance_valid(carry_presenter) and carry_presenter.has_method("reset_transient_presentation"):
		carry_presenter.call("reset_transient_presentation")

	var spawn_yaw := checkpoint.global_rotation.y
	var actor_rotation := runner.global_rotation
	actor_rotation.y = spawn_yaw
	runner.global_rotation = actor_rotation
	runner.reset_for_respawn(checkpoint.global_position)
	if is_instance_valid(_runner_automatic_reactions):
		_runner_automatic_reactions.call("reset")
	if is_instance_valid(_camera_ctrl):
		_camera_ctrl.yaw = float(checkpoint.get_meta(&"camera_yaw", spawn_yaw))
		_camera_ctrl.pitch = float(checkpoint.get_meta(&"camera_pitch", DEFAULT_CAMERA_PITCH))
		_camera_ctrl.reset_after_teleport(true)

	if is_instance_valid(touch_hud):
		touch_hud.set_gameplay_input_suppressed(touch_was_suppressed)
	elif chibi_input != null:
		# Releasing suppression snapshots any still-held movement/action buttons
		# and ignores them until release through ChibiInput's existing guard.
		chibi_input.set_gameplay_input_suppressed(false)
	_refresh_controls()
	return true


func try_place_carried_item() -> bool:
	for node in _course_nodes_in_group(PLACEMENT_SPOT_GROUP):
		if not node.has_method("try_place"):
			continue
		if bool(node.call("try_place")):
			return true
	return false


func can_place_carried_item() -> bool:
	if runner == null or runner.inventory == null or runner.inventory.get_quantity(COURSE_ITEM_ID) <= 0:
		return false
	for node in _course_nodes_in_group(PLACEMENT_SPOT_GROUP):
		if node.has_method("can_place") and bool(node.call("can_place")):
			return true
	return false


func return_to_atlas() -> void:
	if not is_instance_valid(_touch_hud):
		return
	_touch_hud.return_to_atlas(&"nature_obstacle_course")


func _checkpoint_at(index: int) -> Marker3D:
	if index < 0 or index >= _checkpoints.size():
		return null
	return _checkpoints[index]


func _reset_visit_inventory() -> void:
	if runner == null or runner.inventory == null:
		return
	var quantity := runner.inventory.get_quantity(COURSE_ITEM_ID)
	if quantity > 0:
		runner.inventory.try_remove(COURSE_ITEM_ID, quantity)


func _reset_course_fixtures() -> void:
	for node in _course_nodes_in_group(RESETTABLE_GROUP):
		if node.has_method("reset_fixture"):
			node.call("reset_fixture")


func _bind_course_fixtures() -> void:
	var wind_field := get_node_or_null("WindField") as RunnerWindField3D
	if runner != null:
		runner.wind_field = wind_field
	for node in _course_nodes_in_group(PLACEMENT_SPOT_GROUP):
		if node.has_method("bind_runner"):
			node.call("bind_runner", runner)
	for node in _course_nodes_in_group(FALL_RECOVERY_GROUP):
		if node is Area3D and not node.body_entered.is_connected(_on_fall_recovery_body_entered):
			node.body_entered.connect(_on_fall_recovery_body_entered)


func _setup_runner_automatic_reactions() -> void:
	if runner == null or not runner.adaptive_grounded_movement \
			or not is_instance_valid(runner.expression_director):
		return
	_runner_automatic_reactions = RUNNER_AUTOMATIC_REACTIONS_SCRIPT.new() as Node
	_runner_automatic_reactions.name = "RunnerAutomaticReactions"
	add_child(_runner_automatic_reactions)
	_runner_automatic_reactions.call("setup", runner, true)


func _on_fall_recovery_body_entered(body: Node3D) -> void:
	if body != runner or _fall_recovery_queued:
		return
	_fall_recovery_queued = true
	call_deferred("_recover_runner_from_fall")


func _recover_runner_from_fall() -> void:
	_fall_recovery_queued = false
	if is_instance_valid(runner) and is_inside_tree():
		restart_from_checkpoint()


func _course_nodes_in_group(group_name: StringName) -> Array[Node]:
	var result: Array[Node] = []
	if not is_inside_tree():
		return result
	for node in get_tree().get_nodes_in_group(group_name):
		if is_instance_valid(node) and is_ancestor_of(node):
			result.append(node)
	return result


func _refresh_controls() -> void:
	if is_instance_valid(_course_controls) and _course_controls.has_method("refresh"):
		_course_controls.call("refresh")
