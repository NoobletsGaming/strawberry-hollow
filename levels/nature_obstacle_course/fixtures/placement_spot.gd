extends Area3D

## Visit-local pebble stand. It never writes to a world or building record.

signal placement_availability_changed(available: bool)

const PEBBLE_ID: StringName = &"material.river_pebble"
const COURSE_LAYOUT_ADAPTER := preload(
	"res://levels/nature_obstacle_course/fixtures/course_build_layout_adapter.gd"
)

var runner: ParkourController
var _display: Node3D
var _visit_layout: RefCounted
var _placed_layout_item_id := 0
var _last_available := false


func _enter_tree() -> void:
	add_to_group(&"nature_course_place_spot")
	add_to_group(&"nature_course_resettable")


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	_display = get_node_or_null("PlacedPebble") as Node3D
	_visit_layout = COURSE_LAYOUT_ADAPTER.new(global_position, Vector2.ONE, 0.2)
	if _display != null:
		_display.hide()
	body_entered.connect(_on_body_changed)
	body_exited.connect(_on_body_changed)
	_refresh_availability()


func bind_runner(target: ParkourController) -> void:
	runner = target
	_refresh_availability()


func can_place() -> bool:
	return is_instance_valid(runner) \
		and runner.is_inside_tree() \
		and overlaps_body(runner) \
		and runner.inventory.get_quantity(PEBBLE_ID) > 0 \
		and _display != null \
		and not _display.visible \
		and check_placement_at(global_position).is_empty()


func try_place() -> bool:
	if not can_place():
		return false
	_placed_layout_item_id = int(_visit_layout.call("commit_at", global_position))
	if _placed_layout_item_id <= 0:
		return false
	if runner.inventory.try_remove(PEBBLE_ID, 1) != 1:
		_visit_layout.call("reset")
		_placed_layout_item_id = 0
		return false
	var committed_position: Vector3 = _visit_layout.call(
		"world_position_of", _placed_layout_item_id
	)
	_display.global_position = Vector3(
		committed_position.x, _display.global_position.y, committed_position.z
	)
	_display.show()
	_refresh_availability()
	return true


func reset_fixture() -> void:
	if _visit_layout != null:
		_visit_layout.call("reset")
	_placed_layout_item_id = 0
	if _display != null:
		_display.hide()
	_refresh_availability()


func check_placement_at(world_position: Vector3) -> String:
	if _visit_layout == null:
		return "The course layout is unavailable"
	return str(_visit_layout.call("check_at", world_position))


func committed_placement_count() -> int:
	if _visit_layout == null:
		return 0
	return int(_visit_layout.call("committed_count"))


func _on_body_changed(_body: Node3D) -> void:
	_refresh_availability()


func _refresh_availability() -> void:
	var available := can_place()
	if available == _last_available:
		return
	_last_available = available
	placement_availability_changed.emit(available)
