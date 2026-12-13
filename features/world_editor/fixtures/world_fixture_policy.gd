class_name WorldFixturePolicy
extends RefCounted

## Game-side limits for the small set of reusable fixtures exposed to Designer
## Mode. Asset IDs and property names stay behind this explicit whitelist.

const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")

enum BalanceBeamSetting {
	LENGTH,
	RADIUS,
}

enum CollisionMode {
	AUTHORED_DEFAULT = 0,
	DISABLED = 1,
	MESH_GENERATED = 2,
}

const BALANCE_BEAM_ASSET := &"station.balance_beam"
const BALANCE_ROPE_ASSET := &"station.balance_rope"
const BALANCE_ROPE_POST_ASSET := &"station.balance_rope_post"
const STATIC_BRIDGE_ASSET := &"scenery.autumn_leaf_bridge"
const BALANCE_ROPE_ROUTE_KIND := &"station.balance_rope_route"
const MIN_ROUTE_POSTS := 2
const MAX_ROUTE_POSTS := 32

const BALANCE_BEAM_SETTINGS: Dictionary = {
	BalanceBeamSetting.LENGTH: {
		"override": &"beam_length",
		"min": 1.0,
		"max": 32.0,
		"step": 0.25,
	},
	BalanceBeamSetting.RADIUS: {
		"override": &"beam_radius",
		"min": 0.05,
		"max": 1.0,
		"step": 0.01,
	},
}


static func beam_override(setting: int) -> StringName:
	var definition: Dictionary = BALANCE_BEAM_SETTINGS.get(setting, {})
	return StringName(definition.get("override", &""))


static func validate_beam_setting(
	reference: WorldPlacementReference,
	setting: int,
	value: Variant
) -> StringName:
	if reference == null or not reference.is_valid() \
			or reference.expected_asset_id != BALANCE_BEAM_ASSET:
		return &"wrong_fixture"
	var definition: Dictionary = BALANCE_BEAM_SETTINGS.get(setting, {})
	if definition.is_empty():
		return &"unsupported_setting"
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return &"invalid_value"
	var numeric := float(value)
	if not is_finite(numeric) or numeric < float(definition.min) \
			or numeric > float(definition.max):
		return &"value_out_of_range"
	var step_count := (numeric - float(definition.min)) / float(definition.step)
	if absf(step_count - roundf(step_count)) > 0.0001:
		return &"value_off_step"
	return &""


static func validate_collision_mode(
	reference: WorldPlacementReference,
	value: Variant
) -> StringName:
	if reference == null or not reference.is_valid() \
			or reference.expected_asset_id != STATIC_BRIDGE_ASSET:
		return &"unsupported_collider_asset"
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return &"invalid_collision_mode"
	var numeric := float(value)
	if not is_finite(numeric) or floorf(numeric) != numeric \
			or numeric < CollisionMode.AUTHORED_DEFAULT \
			or numeric > CollisionMode.MESH_GENERATED:
		return &"invalid_collision_mode"
	return &""


static func validate_rope_route(
	route_reference: WorldPlacementReference,
	ordered_posts: Array[WorldPlacementReference]
) -> StringName:
	if route_reference == null or not route_reference.is_valid() \
			or route_reference.expected_asset_id != BALANCE_ROPE_ASSET:
		return &"wrong_route_asset"
	var posts_error := validate_rope_posts(route_reference.level_id, ordered_posts)
	if not posts_error.is_empty():
		return posts_error
	for post_reference in ordered_posts:
		if route_reference.same_identity(post_reference):
			return &"duplicate_post_reference"
	return &""


static func validate_rope_posts(
	level_id: StringName,
	ordered_posts: Array[WorldPlacementReference]
) -> StringName:
	if not WorldFormat.is_canonical_uuid(String(level_id)):
		return &"invalid_level_reference"
	if ordered_posts.size() < MIN_ROUTE_POSTS or ordered_posts.size() > MAX_ROUTE_POSTS:
		return &"route_post_count"
	var seen_ids: Dictionary = {}
	for post_reference in ordered_posts:
		if post_reference == null or not post_reference.is_valid() \
				or post_reference.level_id != level_id \
				or post_reference.expected_asset_id != BALANCE_ROPE_POST_ASSET:
			return &"invalid_post_reference"
		if seen_ids.has(post_reference.placement_id):
			return &"duplicate_post_reference"
		seen_ids[post_reference.placement_id] = true
	return &""
