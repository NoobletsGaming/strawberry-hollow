class_name WorldFixtureIntent
extends RefCounted

## Closed command types for fixture tuning and linked-rope edits. The editor
## passes these typed values to the registered fixture adapter; it never
## accepts a free-form override dictionary or route-ID string.

enum Kind {
	BALANCE_BEAM_SETTING,
	BRIDGE_COLLISION_MODE,
	BALANCE_ROPE_ROUTE,
	CREATE_BALANCE_ROPE_ROUTE,
}

const FixturePolicy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const FEATURE_KIND := &"fixture.settings"

var _kind := -1
var kind: int:
	get: return _kind

var _placement_reference: WorldPlacementReference
var placement_reference: WorldPlacementReference:
	get: return _placement_reference

var _setting := -1
var setting: int:
	get: return _setting

var _number := 0.0
var number: float:
	get: return _number

var _collision_mode := -1
var collision_mode: int:
	get: return _collision_mode

var _ordered_posts: Array[WorldPlacementReference] = []
var ordered_posts: Array[WorldPlacementReference]:
	get: return _ordered_posts.duplicate()


static func set_balance_beam_setting(
	reference: WorldPlacementReference,
	setting: int,
	value: float
) -> WorldFixtureIntent:
	var intent := WorldFixtureIntent.new()
	intent._kind = Kind.BALANCE_BEAM_SETTING
	intent._placement_reference = reference
	intent._setting = setting
	intent._number = value
	return intent


static func set_bridge_collision_mode(
	reference: WorldPlacementReference,
	mode: int
) -> WorldFixtureIntent:
	var intent := WorldFixtureIntent.new()
	intent._kind = Kind.BRIDGE_COLLISION_MODE
	intent._placement_reference = reference
	intent._collision_mode = mode
	return intent


static func set_balance_rope_route(
	route_reference: WorldPlacementReference,
	ordered_posts: Array[WorldPlacementReference]
) -> WorldFixtureIntent:
	var intent := WorldFixtureIntent.new()
	intent._kind = Kind.BALANCE_ROPE_ROUTE
	intent._placement_reference = route_reference
	intent._ordered_posts = ordered_posts.duplicate()
	return intent


static func create_balance_rope_route(
	ordered_posts: Array[WorldPlacementReference]
) -> WorldFixtureIntent:
	var intent := WorldFixtureIntent.new()
	intent._kind = Kind.CREATE_BALANCE_ROPE_ROUTE
	intent._ordered_posts = ordered_posts.duplicate()
	return intent


func validation_code() -> StringName:
	match _kind:
		Kind.BALANCE_BEAM_SETTING:
			if _collision_mode != -1 or not _ordered_posts.is_empty():
				return &"malformed_intent"
			return FixturePolicy.validate_beam_setting(
				_placement_reference, _setting, _number)
		Kind.BRIDGE_COLLISION_MODE:
			if _setting != -1 or _number != 0.0 or not _ordered_posts.is_empty():
				return &"malformed_intent"
			return FixturePolicy.validate_collision_mode(
				_placement_reference, _collision_mode)
		Kind.BALANCE_ROPE_ROUTE:
			if _setting != -1 or _number != 0.0 or _collision_mode != -1:
				return &"malformed_intent"
			return FixturePolicy.validate_rope_route(
				_placement_reference, _ordered_posts)
		Kind.CREATE_BALANCE_ROPE_ROUTE:
			if _placement_reference != null or _setting != -1 \
					or _number != 0.0 or _collision_mode != -1:
				return &"malformed_intent"
			var level_id: StringName = &""
			if not _ordered_posts.is_empty() and _ordered_posts[0] != null:
				level_id = _ordered_posts[0].level_id
			return FixturePolicy.validate_rope_posts(level_id, _ordered_posts)
	return &"unknown_intent"


## Converts the route union case at the wire boundary. All reference records
## are generated from typed stable IDs in their authored order.
func route_feature_data() -> Dictionary:
	if _kind not in [Kind.BALANCE_ROPE_ROUTE, Kind.CREATE_BALANCE_ROPE_ROUTE] \
			or validation_code() != &"":
		return {}
	var ordered_refs: Array[Dictionary] = []
	for reference in _ordered_posts:
		ordered_refs.append(reference.to_wire_record())
	return {
		"kind": String(FixturePolicy.BALANCE_ROPE_ROUTE_KIND),
		"ordered_refs": ordered_refs,
	}
