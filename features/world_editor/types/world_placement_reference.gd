class_name WorldPlacementReference
extends RefCounted

## Stable, typed address for one placement view. Cell coordinates are kept in
## the placement index and deliberately do not form part of this identity.

const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")

var _level_id: StringName
var level_id: StringName:
	get: return _level_id

var _placement_id: StringName
var placement_id: StringName:
	get: return _placement_id

var _expected_asset_id: StringName
var expected_asset_id: StringName:
	get: return _expected_asset_id


func _init(
	value_level_id: StringName = &"",
	value_placement_id: StringName = &"",
	value_expected_asset_id: StringName = &""
) -> void:
	_level_id = value_level_id
	_placement_id = value_placement_id
	_expected_asset_id = value_expected_asset_id


func is_valid() -> bool:
	return WorldFormat.is_canonical_uuid(String(_level_id)) \
		and WorldFormat.is_canonical_uuid(String(_placement_id)) \
		and not String(_expected_asset_id).strip_edges().is_empty()


func same_identity(other: WorldPlacementReference) -> bool:
	return other != null and _level_id == other.level_id and _placement_id == other.placement_id


## Returns the fixed v2 wire shape for an ordered route reference.
func to_wire_record() -> Dictionary:
	return {
		"level_id": String(_level_id),
		"placement_id": String(_placement_id),
		"expected_asset_id": String(_expected_asset_id),
	}


static func from_wire_record(value: Variant) -> WorldPlacementReference:
	if not value is Dictionary or value.size() != 3 \
			or not value.has("level_id") or not value.has("placement_id") \
			or not value.has("expected_asset_id"):
		return null
	if typeof(value.level_id) != TYPE_STRING \
			or typeof(value.placement_id) != TYPE_STRING \
			or typeof(value.expected_asset_id) != TYPE_STRING:
		return null
	var reference := WorldPlacementReference.new(
		StringName(value.level_id), StringName(value.placement_id), StringName(value.expected_asset_id)
	)
	return reference if reference.is_valid() else null
