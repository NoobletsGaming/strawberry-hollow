extends RefCounted
## Visit-only bridge between the course's carried pebble and BuildLayout.
## This layout is rebuilt on course reset and is never registered with SaveHub.

const PEBBLE_ITEM := preload("res://features/items/inventory/river_pebble.tres")
const PEBBLE_ID: StringName = &"material.river_pebble"
const STAND_SURFACE_ID: StringName = &"course_pebble_stand"
const GROUND_KIND: StringName = &"ground"

var layout: BuildLayout
var placed_item_id := 0

var _stand_center := Vector3.ZERO
var _stand_size := Vector2.ONE
var _surface_height := 0.2


func _init(stand_center: Vector3, stand_size: Vector2, surface_height: float) -> void:
	_stand_center = stand_center
	_stand_size = stand_size
	_surface_height = surface_height
	_rebuild_layout()


func check_at(world_position: Vector3) -> String:
	return layout.check(_placement_at(world_position))


func commit_at(world_position: Vector3) -> int:
	if not check_at(world_position).is_empty():
		return 0
	placed_item_id = layout.commit(_placement_at(world_position))
	return placed_item_id


func world_position_of(item_id: int) -> Vector3:
	if item_id <= 0 or not layout.ids().has(item_id):
		return Vector3.ZERO
	return layout.world_of(item_id).origin


func committed_count() -> int:
	return layout.ids().size()


func reset() -> void:
	placed_item_id = 0
	_rebuild_layout()


func _placement_at(world_position: Vector3) -> Dictionary:
	return {
		"id": 0,
		"def": PEBBLE_ID,
		"owner": BuildLayout.LEVEL,
		"surface": STAND_SURFACE_ID,
		"at": Vector2(world_position.x, world_position.z),
		"yaw": 0.0,
	}


func _rebuild_layout() -> void:
	layout = BuildLayout.new()
	var pebble := BuildItemDef.new()
	pebble.id = PEBBLE_ID
	pebble.display_name = PEBBLE_ITEM.display_name
	pebble.noun = "pebble"
	pebble.category = &"small"
	pebble.scene = PEBBLE_ITEM.carry_scene
	pebble.size = Vector3(0.18, 0.08, 0.18)
	pebble.fits_on = [GROUND_KIND]
	layout.add_def(pebble)

	var stand := BuildSurfaceDef.new()
	stand.id = STAND_SURFACE_ID
	stand.kind = GROUND_KIND
	stand.label = "marked stand"
	stand.height = _surface_height
	stand.area = Rect2(
		Vector2(_stand_center.x, _stand_center.z) - _stand_size * 0.5,
		_stand_size
	)
	layout.add_level_surface(stand)
	layout.clear_history()
