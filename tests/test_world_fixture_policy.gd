extends "res://tests/sandboxed_test.gd"

const Policy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const Intent := preload("res://features/world_editor/fixtures/world_fixture_intent.gd")
const Reference := preload("res://features/world_editor/types/world_placement_reference.gd")
const Catalog := preload("res://features/world_loading/authored_world_catalog.gd")

const LEVEL_ID := "7a000000-0000-4000-8000-000000000001"
const BEAM_ID := "7a000000-0000-4000-8000-000000000002"
const BRIDGE_ID := "7a000000-0000-4000-8000-000000000003"
const ROUTE_ID := "7a000000-0000-4000-8000-000000000004"
const POST_A_ID := "7a000000-0000-4000-8000-000000000005"
const POST_B_ID := "7a000000-0000-4000-8000-000000000006"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var beam := _reference(BEAM_ID, Policy.BALANCE_BEAM_ASSET)
	var bridge := _reference(BRIDGE_ID, Policy.STATIC_BRIDGE_ASSET)
	var route := _reference(ROUTE_ID, Policy.BALANCE_ROPE_ASSET)
	var post_a := _reference(POST_A_ID, Policy.BALANCE_ROPE_POST_ASSET)
	var post_b := _reference(POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET)

	var length_intent := Intent.set_balance_beam_setting(
		beam, Policy.BalanceBeamSetting.LENGTH, 8.25)
	_check(length_intent.validation_code() == &"", "A beam length intent accepts a whitelisted step")
	_check(Policy.beam_override(length_intent.setting) == &"beam_length",
		"Beam setting IDs resolve only to registered override names")
	_check(Intent.set_balance_beam_setting(beam, Policy.BalanceBeamSetting.LENGTH, 8.1)
		.validation_code() == &"value_off_step", "Beam settings reject values off the declared step")
	_check(Intent.set_balance_beam_setting(beam, Policy.BalanceBeamSetting.RADIUS, 1.01)
		.validation_code() == &"value_out_of_range", "Beam settings reject values outside their bounds")
	_check(Intent.set_balance_beam_setting(
		_reference(BEAM_ID, Policy.STATIC_BRIDGE_ASSET), Policy.BalanceBeamSetting.LENGTH, 8.0
	).validation_code() == &"wrong_fixture", "Beam settings cannot target other asset types")

	var collision_intent := Intent.set_bridge_collision_mode(
		bridge, Policy.CollisionMode.MESH_GENERATED)
	_check(collision_intent.validation_code() == &"", "The approved static bridge accepts mesh collision")
	_check(Intent.set_bridge_collision_mode(bridge, 9).validation_code()
		== &"invalid_collision_mode", "Collision mode rejects unlisted numeric values")
	_check(Policy.validate_collision_mode(bridge, 1.5) == &"invalid_collision_mode",
		"Collision mode rejects fractional values at its data boundary")
	_check(Intent.set_bridge_collision_mode(beam, Policy.CollisionMode.MESH_GENERATED)
		.validation_code() == &"unsupported_collider_asset", "Mesh collision stays limited to approved scenery")

	var source_posts: Array[WorldPlacementReference] = [post_a, post_b]
	var route_intent := Intent.set_balance_rope_route(route, source_posts)
	source_posts.clear()
	_check(route_intent.validation_code() == &"", "A route intent accepts two stable typed post references")
	var wire_record := route_intent.route_feature_data()
	_check(wire_record.keys().size() == 2 and wire_record.kind == Policy.BALANCE_ROPE_ROUTE_KIND
		and wire_record.ordered_refs[0].placement_id == POST_A_ID
		and wire_record.ordered_refs[1].placement_id == POST_B_ID,
		"The route wire record contains only the strict ordered_refs union case")
	var returned_posts := route_intent.ordered_posts
	returned_posts.clear()
	_check(route_intent.ordered_posts.size() == 2,
		"Reading a route intent does not expose its mutable internal endpoint list")
	var create_route_intent := Intent.create_balance_rope_route([post_a, post_b])
	_check(create_route_intent.validation_code() == &""
		and create_route_intent.placement_reference == null
		and create_route_intent.route_feature_data().ordered_refs.size() == 2,
		"Connecting posts creates a typed route intent without an inert route placement")
	_check(Intent.set_balance_rope_route(route, [post_a]).validation_code() == &"route_post_count",
		"A route intent enforces the Chibi-specific minimum endpoint count")
	_check(Intent.set_balance_rope_route(route, [post_a, post_a]).validation_code()
		== &"duplicate_post_reference", "A route intent rejects duplicate endpoint identities")
	_check(Intent.set_balance_rope_route(route, [post_a, _reference(
		POST_B_ID, Policy.BALANCE_BEAM_ASSET)]).validation_code()
		== &"invalid_post_reference", "A route intent rejects references to non-post assets")
	_check(Intent.set_balance_rope_route(
		_reference(ROUTE_ID, Policy.BALANCE_ROPE_POST_ASSET), [post_a, post_b]
	).validation_code() == &"wrong_route_asset", "Route data cannot attach to a post placement")
	_check(Intent.set_balance_rope_route(route, [post_a,
		Reference.new("7b000000-0000-4000-8000-000000000001", POST_B_ID,
			Policy.BALANCE_ROPE_POST_ASSET)]).validation_code() == &"invalid_post_reference",
		"A route cannot link across authored levels")
	_verify_catalog_policy()

	print("World fixture policy check: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verify_catalog_policy() -> void:
	var format_catalog: Dictionary = Catalog.format_catalog()
	_check(format_catalog.minor >= 2,
		"Chibi catalog supports fixture schema requirements from minor 2")
	var bridge: Dictionary = format_catalog.assets["scenery.autumn_leaf_bridge"]
	var collision: Dictionary = bridge.overrides.collision_mode
	_check(bridge.min_catalog_minor == 2 and collision.values == [0, 1, 2]
		and collision.min_catalog_minor == 2,
		"The new bridge and its numeric collision choices are versioned in the Chibi catalog")
	var beam: Dictionary = format_catalog.assets["station.balance_beam"]
	_check(not beam.overrides.beam_length.has("min_catalog_minor")
		and beam.overrides.beam_radius.min_catalog_minor == 2,
		"Existing beam length stays at its legacy requirement while new radius tuning is versioned")
	var route_policy: Dictionary = format_catalog.assets["station.balance_rope"].feature_data[
		Policy.BALANCE_ROPE_ROUTE_KIND]
	_check(route_policy.type == "ordered_refs" and route_policy.min_count == 2
		and route_policy.max_count == 32
		and route_policy.target_asset_ids == ["station.balance_rope_post"]
		and route_policy.min_catalog_minor == 2,
		"The game catalog declares route count, post role, and minor version")
	_check(Catalog.is_terrain_attached_asset("scenery.autumn_leaf_bridge")
		and not Catalog.is_terrain_attached_asset("station.balance_beam")
		and not Catalog.is_terrain_attached_asset("station.balance_rope")
		and not Catalog.is_terrain_attached_asset("station.balance_rope_post"),
		"Ground scenery follows sculpted terrain while reusable fixtures stay fixed")
	_check(not format_catalog.assets["scenery.autumn_leaf_bridge"].has("terrain_contact")
		and not format_catalog.assets["station.balance_rope"].has("terrain_contact"),
		"Terrain contact remains game-owned catalog policy, outside the portable format")
	var placeable_ids: Array[String] = []
	for item: Dictionary in Catalog.placement_items():
		placeable_ids.append(str(item.asset_id))
	_check(placeable_ids.has(String(Policy.BALANCE_BEAM_ASSET))
		and placeable_ids.has(String(Policy.STATIC_BRIDGE_ASSET))
		and placeable_ids.has(String(Policy.BALANCE_ROPE_POST_ASSET))
		and not placeable_ids.has(String(Policy.BALANCE_ROPE_ASSET)),
		"Beam, bridge, and rope posts are placeable cards while linked routes stay contextual")


func _reference(placement_id: String, asset_id: StringName) -> WorldPlacementReference:
	return Reference.new(LEVEL_ID, placement_id, asset_id)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
