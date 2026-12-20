extends "res://tests/sandboxed_test.gd"
## Issue #172's four-cell First Steps pilot, shared Atlas entry and disposable
## playtest regression. The optional Atlas leg requires the scratch pack to
## bundle the private fixture under res://authored_worlds/first_steps_review.

const Format := preload("res://addons/sh_world_format/world_format.gd")
const Loader := preload("res://features/world_loading/authored_world_loader.gd")
const Brush := preload("res://addons/sh_terrain/brush.gd")
const TerrainIntent := preload("res://features/terrain/authoring/terrain_stroke_intent.gd")
const TerrainAdapterScript := preload("res://features/terrain/authoring/terrain_authoring_adapter.gd")
const FoliageIntent := preload("res://features/vegetation/brush_authoring/foliage_stroke_intent.gd")
const FoliageAdapterScript := preload("res://features/vegetation/brush_authoring/foliage_world_authoring_adapter.gd")
const FoliageLibrary := preload("res://features/vegetation/brush_authoring/my_brushes_library.gd")
const EditScript := preload("res://features/world_authoring/edits/world_authoring_edits.gd")
const EditPort := preload("res://features/world_editor/world_designer_edit_port.gd")
const AtlasScene := preload("res://ui/menu/atlas/atlas_preview.tscn")

const SOURCE_FIXTURE := "res://tests/fixtures/first_steps_pilot"
const BUNDLED_FIXTURE := "res://authored_worlds/first_steps_review"
const TITLE := "res://ui/menu/main_menu.tscn"
const LEVEL_ID := "a4a71921-ec1b-496a-a172-000000000172"
const REVISION_ID := "c8d9f234-074c-4ef8-bef8-000000000172"
const MANIFEST_SHA256 := "2eff9cbb954c14b449f5f2aeb1b92debd30ce7168df623fd7c0a33d3d442863f"
const WALKABLE_BRIDGE_ID := "17a00000-0000-4000-8000-000000000007"
const PASS_THROUGH_BRIDGE_ID := "17a00000-0000-4000-8000-000000000008"
const BEAM_ID := "17a00000-0000-4000-8000-000000000004"
const SHRUB_ID := "17a00000-0000-4000-8000-000000000001"
const VIOLET_ID := "17a00000-0000-4000-8000-000000000014"
const BRUSH_STROKE_ID := "17200000-0000-4000-8000-000000000001"
const BRUSH_SEED := 172
const CELLS := [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0)]

var _checks := 0
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	var exercise_atlas := args.has("--exercise-atlas")
	var source := BUNDLED_FIXTURE if FileAccess.file_exists(BUNDLED_FIXTURE.path_join("world.json")) else SOURCE_FIXTURE
	var manifest_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(source.path_join("world.json")))
	if not _check(manifest_value is Dictionary, "read the pilot manifest"):
		_finish()
		return
	var manifest: Dictionary = manifest_value
	_check(manifest.get("level_id") == LEVEL_ID and manifest.get("revision_id") == REVISION_ID
		and FileAccess.get_sha256(source.path_join("world.json")) == MANIFEST_SHA256,
		"fixture identity and content hash are stable")
	_check(_manifest_cells(manifest) == CELLS, "manifest owns exactly the four signed 64 m cells")
	var fixture_snapshot := _read_snapshot(source, manifest)
	if fixture_snapshot.is_empty():
		_finish()
		return
	_check(_validate_authored_route(fixture_snapshot),
		"terrain, creek water, route materials and stable placements are authored across cell seams")

	var local_path := "user://authored_worlds/first_steps_pilot_%d" % OS.get_process_id()
	if not _copy_world(source, local_path, manifest):
		_check(false, "copy pilot fixture into the sandboxed local-world folder")
		_finish()
		return
	var local_prepared := Loader.prepare_local(local_path)
	if not _check(local_prepared.ok, "shared loader validates local pilot: %s" % local_prepared.detail):
		_finish()
		return
	_check(local_prepared.data.manifest.level_id == LEVEL_ID
		and local_prepared.data.manifest.revision_id == REVISION_ID
		and local_prepared.data.chunks.size() == 4,
		"local loader preserves the pilot revision and all signed chunks")
	_check(_round_trip(local_prepared.data), "pilot encodes and reopens with identical chunks and IDs")

	if not await _boot_title_and_atlas():
		_finish()
		return
	var prepared: Dictionary
	var world: Node
	if exercise_atlas:
		if not FileAccess.file_exists(BUNDLED_FIXTURE.path_join("world.json")):
			_check(false, "--exercise-atlas requires the scratch pack's bundled first_steps_review source")
			_finish()
			return
		if not await _launch_pinned_pilot(manifest):
			_finish()
			return
		var pin_result := Loader.prepare_pinned(_pilot_pin())
		if not _check(pin_result.ok, "shared loader reopens the exact pinned pilot: %s" % pin_result.detail):
			_finish()
			return
		prepared = pin_result.data
		world = current_scene
	else:
		_check(true, "normal Title → Atlas opens before the local fixture path")
		var staged := await Loader.stage(local_prepared.data, self)
		if not _check(staged.ok, "shared entry stages the local pilot: %s" % staged.detail):
			_finish()
			return
		if not _check(Loader.activate(staged.data, self) == OK, "shared entry activates the local pilot"):
			_finish()
			return
		prepared = local_prepared.data
		world = staged.data.root as Node

	var scene_deadline := Time.get_ticks_msec() + 30000
	while current_scene != world and Time.get_ticks_msec() < scene_deadline:
		await process_frame
	if not _check(current_scene == world, "activated pilot becomes SceneTree current_scene"):
		_finish()
		return
	if not await _wait_for_publication(world):
		_finish()
		return
	if not await _verify_world(world, exercise_atlas):
		_finish()
		return
	await _exercise_disposable_edits(world, prepared, source)
	if not _ok:
		_finish()
		return
	if not await _walk_woodland_route(world):
		_finish()
		return
	await _save_capture()
	_check(FileAccess.get_sha256(source.path_join("world.json")) == MANIFEST_SHA256
		and FileAccess.get_sha256(local_path.path_join("world.json")) == MANIFEST_SHA256,
		"route playtest and reset leave bundled and copied source bytes unchanged")
	_finish()


func _boot_title_and_atlas() -> bool:
	var startup := str(ProjectSettings.get_setting("application/run/main_scene", TITLE))
	if not _check(change_scene_to_file(startup) == OK, "normal game startup scene opens"):
		return false
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == TITLE:
			break
	var title := current_scene
	if not _check(title != null and title.scene_file_path == TITLE, "normal startup reaches Title"):
		return false
	var play := title.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	play.pressed.emit()
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var atlas := title.get_node_or_null("AtlasPreview") as Control
		if is_instance_valid(atlas) and atlas.is_visible_in_tree() and not bool(title.get("_transitioning")):
			return _check(true, "Title Play opens the normal Roaming Atlas")
	return _check(false, "Title Play opens the normal Roaming Atlas")


func _launch_pinned_pilot(manifest: Dictionary) -> bool:
	var title := current_scene
	var overlay_path := _write_atlas_overlay(manifest)
	if not _check(not overlay_path.is_empty(), "write a test-only Atlas overlay under user://tests"):
		return false
	var old_atlas := title.get_node_or_null("AtlasPreview") as Control
	if old_atlas != null:
		old_atlas.queue_free()
		await process_frame
	var overlay := AtlasScene.instantiate() as Control
	overlay.name = "AtlasPreview"
	overlay.set("catalog_path", overlay_path)
	overlay.world_launch_requested.connect(Callable(title, "_launch_world"))
	overlay.back_requested.connect(Callable(title, "_return_to_title"))
	title.add_child(overlay)
	title.set("_atlas_preview", overlay)
	await process_frame
	await process_frame
	if not _check(overlay.visible and overlay.get("selected_destination_id") == &"bad_first_steps_review",
		"temporary Atlas opens on the deliberately wrong pilot hash"):
		return false
	var launch := overlay.get_node("DesignCanvas/Postcard/LaunchButton") as BaseButton
	launch.grab_focus()
	launch.pressed.emit()
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene == title and overlay.visible and not bool(title.get("_transitioning")):
			break
	if not _check(current_scene == title and overlay.visible
		and overlay.get("selected_destination_id") == &"bad_first_steps_review"
		and root.gui_get_focus_owner() == launch,
		"rejected hash restores Atlas selection and Play focus"):
		return false
	overlay.call("_set_selected_destination", &"first_steps_review")
	await process_frame
	if not _check(overlay.get("selected_destination_id") == &"first_steps_review" and not launch.disabled,
		"valid pilot postcard is selectable after rejection"):
		return false
	launch.pressed.emit()
	deadline = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene != title:
			break
	if not _check(current_scene != null and current_scene != title,
		"valid pinned retry enters the shared authored-world root"):
		return false
	return await _wait_for_publication(current_scene)


func _verify_world(world: Node, pinned: bool) -> bool:
	if not _check(is_instance_valid(world) and world.has_method("authoring_context"),
		"pilot is the current shared authored-world root"):
		return false
	var context: Dictionary = world.call("authoring_context")
	var streamer := context.get("streamer") as WorldChunkStreamer
	var player := world.get("runner") as ChibiPlayer
	var runner := player.chibi if player != null else null
	if not _check(streamer != null and runner != null, "shared streamer and Chibi are present"):
		return false
	_check(context.get("source_kind") == (&"pinned" if pinned else &"local")
		and context.get("authoring_service") == null,
		"pilot opens as a read-only source before the throwaway playtest")
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if runner.is_on_floor() and streamer.get_loaded_cells().size() == CELLS.size():
			break
	_check(runner.is_on_floor() and streamer.get_loaded_cells() == CELLS,
			"spawn grounds Chibi with all four pilot cells streamed")
	_check(_find_placement(world, SHRUB_ID) != null
		and _find_placement(world, VIOLET_ID) != null,
		"stable woodland placements resolve through the shared asset catalog")
	var beam := _find_placement(world, BEAM_ID) as ParkourBalanceBeam
	_check(beam != null and is_equal_approx(beam.beam_length, 8.0)
		and is_equal_approx(beam.beam_radius, 0.25)
		and beam.global_position.distance_to(Vector3(-42.0, 0.42, -12.0)) < 0.05,
		"tuned eight-metre balance beam loads at its authored transform")
	var walkable := _find_placement(world, WALKABLE_BRIDGE_ID) as Node3D
	var pass_through := _find_placement(world, PASS_THROUGH_BRIDGE_ID) as Node3D
	var walkable_chunk := walkable.get_parent() if walkable != null else null
	var generated := walkable_chunk.get_node_or_null("GeneratedMeshCollision") as StaticBody3D \
		if walkable_chunk != null else null
	_check(walkable != null and generated != null and _has_enabled_collider(generated)
		and generated.get_parent() == walkable_chunk,
		"walkable leaf bridge has a generated collision sibling on its cell")
	var pass_has_collider := _has_enabled_physics_collider(pass_through) if pass_through != null else true
	var generated_count := _count_named(world, "GeneratedMeshCollision")
	_check(pass_through != null and not pass_has_collider and generated_count == 1,
		"bridge twin keeps pass-through mode without a second generated collider (enabled=%s, generated=%d)"
		% [pass_has_collider, generated_count])
	_check(runner.global_position.distance_to(Vector3(-4.0, 1.5, -4.0)) < 1.5,
		"woodland route starts beside the oversized foliage clearing")
	return _ok


func _exercise_disposable_edits(world: Node, prepared: Dictionary, fixture_source: String) -> void:
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	if not _check(policy != null, "developer opt-in policy is available"):
		return
	for _press in range(3):
		policy.call("record_title_berry_press")
	if not _check(bool(policy.call("is_developer_mode_enabled")),
		"three deliberate Berry confirmations enable a disposable playtest"):
		return
	var save_scopes_before := _world_scope_hashes()
	if not _check(bool(world.call("begin_playtest", prepared)),
		"local or pinned pilot opens an isolated playtest overlay"):
		return
	var context: Dictionary = world.call("authoring_context")
	var edits = context.get("edits")
	var authority := context.get("authority") as RefCounted
	var playtest: RefCounted = context.get("playtest") as RefCounted
	var start_snapshot: Dictionary = edits.snapshot()
	var source_bytes := FileAccess.get_sha256(fixture_source.path_join("world.json"))
	var terrain_adapter := _feature_adapter(context.get("feature_adapters", []), &"terrain")
	var foliage_adapter := _feature_adapter(context.get("feature_adapters", []), &"foliage")
	var adapters_ready: bool = terrain_adapter != null and foliage_adapter != null \
		and terrain_adapter.get_script() == TerrainAdapterScript \
		and foliage_adapter.get_script() == FoliageAdapterScript
	var port := EditPort.new(edits, [terrain_adapter, foliage_adapter]) as WorldDesignerEditPort
	if not _check(adapters_ready,
		"shared terrain and Forest Floor foliage adapters are registered on the pilot root"):
		port.close()
		return
	var raise := TerrainIntent.new(Brush.RAISE,
		[Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, 1.0)],
		{"radius_m": 2.0, "strength": 1.0, "height_rate_m_per_m": 0.2}) as TerrainStrokeIntent
	var raise_result := await _apply_intent(port, authority, raise, "raise across the signed origin")
	if raise_result == null:
		port.close()
		return
	_check(raise_result.affected_cells.size() == 4,
		"terrain raise edits all four signed chunks in one seam-crossing stroke")
	var raised_snapshot: Dictionary = edits.snapshot()
	_check(raised_snapshot.chunks != start_snapshot.chunks,
		"terrain change is visible only in the disposable workspace")

	var paint := TerrainIntent.new(Brush.PAINT, [Vector3(6.0, 0.0, 6.0)], {
		"radius_m": 2.0, "strength": 1.0, "texture_id": 3,
		"allowed_texture_ids": [0, 1, 2, 3, 4],
	}) as TerrainStrokeIntent
	if await _apply_intent(port, authority, paint, "paint mossy stone terrain") == null:
		port.close()
		return
	var painted: Dictionary = edits.snapshot()
	var control := Brush.sample_control(painted, context.get("terrain_baseline_snapshot"), Vector2(6.0, 6.0))
	_check(control.ok and _control_has_texture(int(control.data.control_u32), 3),
		"terrain paint places the Mossy Stone swatch from the woodland palette")

	var recipe: Dictionary = FoliageLibrary.new().default_recipe()
	var foliage := FoliageIntent.new(FoliageIntent.Operation.PAINT,
		[Vector3(12.0, 0.0, 12.0), Vector3(15.0, 0.0, 12.0)], recipe,
		2.8, 1.4, 2, true, BRUSH_SEED, BRUSH_STROKE_ID) as FoliageStrokeIntent
	var before_foliage: Dictionary = edits.snapshot()
	var first_plan := foliage_adapter.build_patch_plan(foliage, before_foliage)
	var replay_plan := foliage_adapter.build_patch_plan(foliage, before_foliage)
	_check(first_plan != null and replay_plan != null
		and first_plan.changed_chunks == replay_plan.changed_chunks,
		"seeded Forest Floor foliage layer produces stable placement records")
	if await _apply_intent(port, authority, foliage, "paint a Forest Floor foliage layer") == null:
		port.close()
		return
	var foliage_snapshot: Dictionary = edits.snapshot()
	var painted_records := _painted_records(foliage_snapshot)
	var species: Dictionary = {}
	for record: Dictionary in painted_records:
		species[record.asset_id] = true
	_check(painted_records.size() >= 2 and species.size() >= 2,
		"foliage layer adds multiple stable placements from the shared recipe")

	var height := Brush.sample_height(foliage_snapshot, Vector2(-6.0, -2.0))
	var move := EditScript.MovePlacement.new(StringName(SHRUB_ID),
		Vector3(-6.0, float(height.data.height_m), -2.0))
	if await _apply_intent(port, authority, move, "move the oversized leaf shrub") == null:
		port.close()
		return
	var moved := _find_record(edits.snapshot(), SHRUB_ID)
	_check(not moved.is_empty() and is_equal_approx(float(moved.position_m[0]), 58.0),
		"authored shrub placement moves inside its signed owner cell")
	_check(playtest != null and not playtest.has_method("save_named")
		and playtest.get("workspace") == edits and not edits.dirty_cells().is_empty()
		and context.get("authoring_service") == null,
		"terrain, paint, foliage and placement edits stay in a non-publishing workspace")

	if not _check(bool(world.call("reset_playtest")), "pilot playtest reset succeeds"):
		port.close()
		return
	context = world.call("authoring_context")
	playtest = context.get("playtest") as RefCounted
	var reset_workspace = playtest.get("workspace") if playtest != null else null
	_check(reset_workspace != null and reset_workspace.snapshot().chunks == start_snapshot.chunks
		and reset_workspace.dirty_cells().is_empty(),
		"reset restores exact chunk payloads and clears every disposable edit")
	var restored_shrub := _find_placement(world, SHRUB_ID) as Node3D
	_check(restored_shrub != null and restored_shrub.global_position.distance_to(Vector3(-7.0, 0.0, -2.0)) < 0.25,
		"reset restores the shrub's authored placement transform")
	var restored_beam := _find_placement(world, BEAM_ID) as ParkourBalanceBeam
	var restored_bridge := _find_placement(world, WALKABLE_BRIDGE_ID) as Node3D
	var restored_collision := restored_bridge.get_parent().get_node_or_null("GeneratedMeshCollision") \
		if restored_bridge != null else null
	var restored_pass_bridge := _find_placement(world, PASS_THROUGH_BRIDGE_ID) as Node3D
	_check(restored_beam != null and is_equal_approx(restored_beam.beam_length, 8.0)
		and is_equal_approx(restored_beam.beam_radius, 0.25)
		and restored_bridge != null and restored_collision != null
		and _has_enabled_collider(restored_collision)
		and restored_pass_bridge != null and not _has_enabled_physics_collider(restored_pass_bridge),
		"reset rebuilds the tuned beam and both bridge collision modes")
	_check(bool(world.call("end_playtest")), "pilot playtest exits without publishing a revision")
	_check(save_scopes_before == _world_scope_hashes()
		and FileAccess.get_sha256(fixture_source.path_join("world.json")) == source_bytes,
		"ending the playtest leaves world-save and source fixture bytes unchanged")
	var ended_context: Dictionary = world.call("authoring_context")
	_check(ended_context.get("source_kind") == prepared.get("source_kind")
		and ended_context.get("edits") == null and ended_context.get("authoring_service") == null,
		"ending the playtest restores the original read-only pilot entry")
	port.close()


func _walk_woodland_route(world: Node) -> bool:
	var player := world.get("runner") as ChibiPlayer
	var runner := player.chibi if player != null else null
	var streamer := world.get("streamer") as WorldChunkStreamer
	if not _check(runner != null and streamer != null, "route has a live Chibi and streamer"):
		return false
	var pose := Transform3D(Basis.IDENTITY, Vector3(-4.0, 1.5, -4.0))
	player.travel_to(pose)
	player.orient_camera_to(pose)
	for _frame in range(120):
		await physics_frame
		if runner.is_on_floor():
			break
	if not _check(runner.is_on_floor(), "Chibi settles at the route start"):
		return false
	(world.get_node("TouchControlsHUD") as TouchControlsHUD).chibi_input.set_touch_mode(true)
	var route: Array[Dictionary] = [
		{"action": &"move_left", "target": Vector2(-16.0, -4.0), "cell": Vector2i(-1, -1)},
		{"action": &"move_forward", "target": Vector2(-16.0, -8.0), "cell": Vector2i(-1, -1)},
		{"action": &"move_back", "target": Vector2(-16.0, 28.0), "cell": Vector2i(-1, 0)},
		{"action": &"move_right", "target": Vector2(8.0, 28.0), "cell": Vector2i(0, 0)},
		{"action": &"move_right", "target": Vector2(32.0, 28.0), "cell": Vector2i(0, 0)},
		{"action": &"move_forward", "target": Vector2(32.0, -10.0), "cell": Vector2i(0, -1)},
		{"action": &"move_right", "target": Vector2(36.0, -10.0), "cell": Vector2i(0, -1)},
	]
	var visited: Dictionary = {Vector2i(-1, -1): true}
	var crossed_bridge := false
	for segment: Dictionary in route:
		var target: Vector2 = segment.target
		var start := Vector2(runner.global_position.x, runner.global_position.z)
		var direction := target - start
		var expected_axis := Vector2.LEFT if segment.action == &"move_left" else \
			(Vector2.RIGHT if segment.action == &"move_right" else \
			(Vector2.UP if segment.action == &"move_forward" else Vector2.DOWN))
		if direction.dot(expected_axis) < 0.0:
			_check(false, "walk route segment points in the authored control direction")
			return false
		var max_frames := clampi(ceil((direction.length() / 4.0) * 60.0) + 90, 120, 900)
		Input.action_press(segment.action)
		for _frame in range(max_frames):
			await physics_frame
			var position := runner.global_position
			visited[Format.cell_for_position(position)] = true
			if segment.action == &"move_back" and absf(position.x + 16.0) < 2.0 \
					and position.z > 17.0 and position.z < 24.0 and runner.is_on_floor():
				crossed_bridge = true
			if not runner.is_on_floor():
				break
			if Vector2(position.x, position.z).distance_to(target) < 1.5:
				break
		Input.action_release(segment.action)
		var reached := Vector2(runner.global_position.x, runner.global_position.z).distance_to(target) < 2.5
		if not _check(reached and runner.is_on_floor(),
			"walk woodland route to %s in %s (stopped at %s)" % [target, segment.cell,
				runner.global_position]):
			return false
		_check(streamer.is_chunk_ready(segment.cell), "route cell %s stays streamed" % segment.cell)
	if not _check(visited.size() == 4 and crossed_bridge,
		"route traverses the bridge and all four signed chunk owners"):
		return false
	_check(_find_placement(world, "17a00000-0000-4000-8000-000000000013") != null,
		"woodland route ends within sight of the ancient oak landmark")
	return _ok


func _apply_intent(port: WorldDesignerEditPort, authority: RefCounted,
		intent: Variant, label: String) -> WorldDesignerEditResult:
	var stamp := port.workspace_stamp()
	var preview := port.preview_intent(intent, stamp, authority)
	if not _check(preview.succeeded, "%s preview: %s" % [label, preview.message]):
		if intent is RefCounted:
			print("Pilot intent type=%s script=%s is_move=%s" % [
				type_string(typeof(intent)), intent.get_script().resource_path,
				intent is EditScript.MovePlacement])
		return null
	var ready := await port.prepare_preview(preview.token, authority)
	if not _check(ready.succeeded, "%s stages its touched cells: %s" % [label, ready.message]):
		port.cancel_preview(preview.token, authority)
		return null
	var applied := await port.apply(preview.token, stamp, authority)
	if not _check(applied.succeeded and applied.receipt_id > 0,
		"%s commits to the disposable workspace: %s" % [label, applied.message]):
		return null
	await process_frame
	await physics_frame
	return applied


func _pilot_pin() -> Dictionary:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUNDLED_FIXTURE.path_join("world.json")))
	return {
		"source_key": "first_steps_review",
		"level_id": str(manifest.level_id),
		"revision_id": str(manifest.revision_id),
		"manifest_sha256": FileAccess.get_sha256(BUNDLED_FIXTURE.path_join("world.json")),
	}


func _write_atlas_overlay(manifest: Dictionary) -> String:
	var path := "user://tests/first_steps_pilot_atlas_%d.json" % OS.get_process_id()
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests")) != OK \
			and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://tests")):
		return ""
	var good_pin := _pilot_pin()
	var bad_pin := good_pin.duplicate(true)
	bad_pin.manifest_sha256 = "0".repeat(64)
	var records := [
		_atlas_record("bad_first_steps_review", "Bad Pilot", bad_pin),
		_atlas_record("first_steps_review", "First Steps Pilot", good_pin),
	]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify({"default_destination": "bad_first_steps_review", "destinations": records}, "\t"))
	file.flush()
	file.close()
	return path


func _atlas_record(id: String, title: String, pin: Dictionary) -> Dictionary:
	return {
		"id": id,
		"position": [390.0 if id == "bad_first_steps_review" else 500.0, 320.0],
		"pin": {"image": "res://ui/menu/art/atlas/pins/intro.png", "scale": 0.75},
		"sticker": "res://ui/menu/art/atlas/postcards/lake.png",
		"title": title,
		"tagline": "A private four-cell review route.",
		"description": "Test-only source for the First Steps pilot.",
		"enabled": true,
		"solo": true,
		"scene": "",
		"world": pin,
	}


func _read_snapshot(fixture: String, manifest: Dictionary) -> Dictionary:
	var chunks: Dictionary = {}
	for record: Dictionary in manifest.get("chunks", []):
		var cell := Vector2i(int(record.cell[0]), int(record.cell[1]))
		var path := fixture.path_join(str(record.file))
		if FileAccess.get_sha256(path) != record.sha256:
			_check(false, "chunk %s matches its content address" % cell)
			return {}
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			_check(false, "chunk %s is valid JSON" % cell)
			return {}
		chunks[cell] = parsed
	return {"manifest": manifest, "chunks": chunks}


func _validate_authored_route(snapshot: Dictionary) -> bool:
	var chunks: Dictionary = snapshot.chunks
	if not _check(chunks.size() == 4, "fixture has four content-addressed chunks"):
		return false
	var path_control := Brush.sample_control(snapshot, snapshot, Vector2(-16.0, -8.0))
	var creek_control := Brush.sample_control(snapshot, snapshot, Vector2(-16.0, 20.0))
	var bank_control := Brush.sample_control(snapshot, snapshot, Vector2(-16.0, 17.0))
	var has_water := false
	for chunk: Dictionary in chunks.values():
		if chunk.has("water_volume_samples_m3"):
			for value: Variant in chunk.water_volume_samples_m3:
				has_water = has_water or float(value) > 0.0
	var ids := _all_placement_ids(snapshot)
	return _check(path_control.ok and _control_has_texture(path_control.data.control_u32, 1)
		and creek_control.ok and _control_has_texture(creek_control.data.control_u32, 2)
		and bank_control.ok and _control_has_texture(bank_control.data.control_u32, 3)
		and has_water,
		"warm path, cool creek, moss bank and a shallow water channel read in terrain data") \
		and _check(ids.size() == 45 and ids.has(WALKABLE_BRIDGE_ID)
		and ids.has(PASS_THROUGH_BRIDGE_ID) and ids.has(BEAM_ID),
		"45 stable placements layer the crossing, path foliage, bridge twins and tuned beam")


func _manifest_cells(manifest: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for record: Dictionary in manifest.get("chunks", []):
		cells.append(Vector2i(int(record.cell[0]), int(record.cell[1])))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y)
	return cells


func _copy_world(source: String, target: String, manifest: Dictionary) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target.path_join("chunks"))) != OK \
			and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(target.path_join("chunks"))):
		return false
	for record: Dictionary in manifest.chunks:
		var relative: String = record.file
		var file := FileAccess.open(target.path_join(relative), FileAccess.WRITE)
		if file == null:
			return false
		file.store_buffer(FileAccess.get_file_as_bytes(source.path_join(relative)))
		file.flush()
		file.close()
	var manifest_file := FileAccess.open(target.path_join("world.json"), FileAccess.WRITE)
	if manifest_file == null:
		return false
	manifest_file.store_buffer(FileAccess.get_file_as_bytes(source.path_join("world.json")))
	manifest_file.flush()
	manifest_file.close()
	return true


func _round_trip(data: Dictionary) -> bool:
	var encoded := {"manifest": data.manifest.duplicate(true), "chunks": {}}
	var output := "user://authored_worlds/first_steps_roundtrip_%d" % OS.get_process_id()
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.path_join("chunks"))) != OK:
		return false
	var manifest: Dictionary = encoded.manifest
	for record: Dictionary in manifest.chunks:
		var cell := Vector2i(int(record.cell[0]), int(record.cell[1]))
		var bytes: PackedByteArray = Format.encode_chunk(data.chunks[cell])
		var digest := Format.sha256_hex(bytes)
		record.file = "chunks/%s.json" % digest
		record.sha256 = digest
		var file := FileAccess.open(output.path_join(record.file), FileAccess.WRITE)
		if file == null:
			return false
		file.store_buffer(bytes)
		file.flush()
		file.close()
	var manifest_file := FileAccess.open(output.path_join("world.json"), FileAccess.WRITE)
	if manifest_file == null:
		return false
	manifest_file.store_buffer(Format.encode_manifest(manifest))
	manifest_file.flush()
	manifest_file.close()
	var reopened := Loader.prepare_local(output)
	return reopened.ok and reopened.data.chunks == data.chunks \
		and reopened.data.manifest.level_id == LEVEL_ID


func _wait_for_publication(world: Node) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(world) and world.has_method("is_publication_ready") \
				and bool(world.call("is_publication_ready")):
			return _check(current_scene == world, "authored-world publication makes the pilot current")
	return _check(false, "pilot root publishes its world session")


func _all_placement_ids(snapshot: Dictionary) -> Dictionary:
	var result := {}
	for chunk: Dictionary in snapshot.chunks.values():
		for record: Dictionary in chunk.get("placements", []):
			result[str(record.get("placement_id", ""))] = true
	return result


func _feature_adapter(adapters: Array, kind: StringName) -> WorldAuthoringFeatureAdapter:
	for adapter_value: Variant in adapters:
		var adapter := adapter_value as WorldAuthoringFeatureAdapter
		if adapter != null and adapter.feature_kind == kind:
			return adapter
	return null


func _find_placement(node: Node, placement_id: String) -> Node:
	if str(node.get_meta("placement_id", "")) == placement_id:
		return node
	for child: Node in node.get_children():
		var found := _find_placement(child, placement_id)
		if found != null:
			return found
	return null


func _find_record(snapshot: Dictionary, placement_id: String) -> Dictionary:
	for chunk: Dictionary in snapshot.chunks.values():
		for record: Dictionary in chunk.get("placements", []):
			if str(record.get("placement_id", "")) == placement_id:
				return record
	return {}


func _painted_records(snapshot: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for chunk: Dictionary in snapshot.chunks.values():
		for record: Dictionary in chunk.get("placements", []):
			if float(record.get("overrides", {}).get("brush_origin", 0.0)) == 1.0:
				result.append(record)
	return result


func _has_enabled_collider(node: Node) -> bool:
	if node is CollisionShape3D and node.shape != null and not node.disabled:
		return true
	for child: Node in node.get_children():
		if _has_enabled_collider(child):
			return true
	return false


func _has_enabled_physics_collider(node: Node) -> bool:
	if node is CollisionShape3D and node.shape != null and not node.disabled:
		var object := node.get_parent() as CollisionObject3D
		if object != null and not object is Area3D and object.collision_layer != 0:
			return true
	for child: Node in node.get_children():
		if _has_enabled_physics_collider(child):
			return true
	return false


func _count_named(node: Node, node_name: String) -> int:
	var count := 1 if node.name == node_name else 0
	for child: Node in node.get_children():
		count += _count_named(child, node_name)
	return count


func _control_has_texture(control_word: int, texture_id: int) -> bool:
	var base := (control_word >> 27) & 31
	var overlay := (control_word >> 22) & 31
	return base == texture_id or overlay == texture_id


func _world_scope_hashes() -> Dictionary:
	var result := {}
	var save_hub := root.get_node_or_null("SaveHub")
	if save_hub == null:
		return result
	for scope in save_hub.call("world_scopes"):
		var directory := ProjectSettings.globalize_path(str(scope.get("dir")))
		var scope_id := str(scope.get("world_id"))
		if scope_id.is_empty():
			scope_id = str(scope.get_instance_id())
		result[scope_id] = _tree_hashes(directory)
	return result


func _tree_hashes(path: String) -> Dictionary:
	var result := {}
	if not DirAccess.dir_exists_absolute(path):
		return result
	for file: String in DirAccess.get_files_at(path):
		result[file] = FileAccess.get_sha256(path.path_join(file))
	for child: String in DirAccess.get_directories_at(path):
		for file: Variant in _tree_hashes(path.path_join(child)):
			result[child.path_join(str(file))] = _tree_hashes(path.path_join(child))[file]
	return result


func _walk_capture_path() -> void:
	var path := OS.get_environment("CHIBI_FIRST_STEPS_PILOT_CAPTURE")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(path) == OK, "capture First Steps pilot at %dx%d" % [image.get_width(), image.get_height()])


func _save_capture() -> void:
	await _walk_capture_path()


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_ok = false
		printerr("FAIL: " + description)
	else:
		print("PASS: " + description)
	return condition


func _finish() -> void:
	print("First Steps pilot: %d checks, result=%s" % [_checks, "PASS" if _ok else "FAIL"])
	quit(0 if _ok else 1)
