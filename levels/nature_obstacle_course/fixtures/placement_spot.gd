extends Area3D

## Visit-local pebble stand. It never writes to a world or building record.

signal placement_availability_changed(available: bool)

const PEBBLE_ID: StringName = &"material.river_pebble"

var runner: ParkourController
var _display: Node3D
var _last_available := false


func _enter_tree() -> void:
	add_to_group(&"nature_course_place_spot")
	add_to_group(&"nature_course_resettable")


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	_display = get_node_or_null("PlacedPebble") as Node3D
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
		and not _display.visible


func try_place() -> bool:
	if not can_place():
		return false
	if runner.inventory.try_remove(PEBBLE_ID, 1) != 1:
		return false
	_display.show()
	_refresh_availability()
	return true


func reset_fixture() -> void:
	if _display != null:
		_display.hide()
	_refresh_availability()


func _on_body_changed(_body: Node3D) -> void:
	_refresh_availability()


func _refresh_availability() -> void:
	var available := can_place()
	if available == _last_available:
		return
	_last_available = available
	placement_availability_changed.emit(available)
