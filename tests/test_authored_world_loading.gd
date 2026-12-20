extends "res://tests/sandboxed_test.gd"

const Format := preload("res://addons/sh_world_format/world_format.gd")
const Loader := preload("res://features/world_loading/authored_world_loader.gd")
const InteractiveMeadowScript := preload("res://features/vegetation/interactive_meadow/interactive_meadow.gd")
const SOURCE_FIXTURE := "res://tests/fixtures/authored_world"
const BUNDLED_FIXTURE := "res://authored_worlds/origin_fixture"
const LEVEL_ID := "9b92ecba-85bc-496e-b0cc-96dce0954e02"
const REVISION_ID := "98010111-8e8e-400c-9a9f-24b9bd35effa"
const MARKER_ID := "589d921e-5bc1-422c-8d69-000000000001"
const TITLE := "res://ui/menu/main_menu.tscn"
const FIXTURE_CELL_COUNT := 4

var _ok := true
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	print("Authored world test user data: %s" % OS.get_user_data_dir())
	var fixture := BUNDLED_FIXTURE if FileAccess.file_exists(BUNDLED_FIXTURE.path_join("world.json")) else SOURCE_FIXTURE
	var manifest_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(fixture.path_join("world.json")))
	if not _check(manifest_value is Dictionary, "load four-cell fixture manifest"):
		quit(1)
		return
	var manifest: Dictionary = manifest_value
	var fixture_hash := FileAccess.get_sha256(fixture.path_join("world.json"))
	var base := "user://authored_worlds/phase161_%d" % OS.get_process_id()
	var valid := base + "_valid"
	_copy_world(fixture, valid, manifest)
	var prepared := Loader.prepare_local(valid)
	if not _check(prepared.ok, "prepare copied local fixture: %s" % prepared.detail):
		quit(1)
		return
	_check(prepared.data.manifest.level_id == LEVEL_ID and prepared.data.manifest.revision_id == REVISION_ID,
		"local copy keeps the level and revision IDs")
	_check(prepared.data.chunks.size() == FIXTURE_CELL_COUNT,
		"local data opens all four signed cells")
	_round_trip(fixture, base + "_encoded", prepared.data)

	if OS.get_cmdline_user_args().has("--exercise-atlas"):
		if not await _launch_from_atlas():
			quit(1)
			return
		if not await _verify_world("curated"):
			quit(1)
			return
		await _save_capture()
		await _return_to_curated_postcard()

	var staged := await Loader.stage(prepared.data, self)
	if not _check(staged.ok, "stage local level and its spawn collision: %s" % staged.detail):
		quit(1)
		return
	if not _check(Loader.activate(staged.data, self) == OK, "activate fixture through the shared entry"):
		quit(1)
		return
	var deadline := Time.get_ticks_msec() + 10000
	while current_scene != staged.data.root and Time.get_ticks_msec() < deadline:
		await process_frame
	if not await _verify_world("local"):
		quit(1)
		return
	await _reject_bad_sources(fixture, fixture_hash, base, valid, manifest)
	print("Authored world loading: %d checks, result=%s" % [_checks, "PASS" if _ok else "FAIL"])
	quit(0 if _ok else 1)


func _launch_from_atlas() -> bool:
	var startup: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(startup) == OK, "configured startup opens"):
		return false
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == TITLE:
			break
	var title := current_scene
	if not _check(title != null and title.scene_file_path == TITLE, "startup reaches Title"):
		return false
	var play := title.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	play.pressed.emit()
	deadline = Time.get_ticks_msec() + 10000
	while bool(title.get("_transitioning")) and Time.get_ticks_msec() < deadline:
		await process_frame
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	if not _check(is_instance_valid(atlas) and atlas.is_visible_in_tree(), "Title Play opens Atlas"):
		return false
	atlas.call("_set_selected_destination", &"bad_origin_fixture")
	await process_frame
	var launch := atlas.get_node("DesignCanvas/Postcard/LaunchButton") as BaseButton
	if not _check(atlas.get("selected_destination_id") == &"bad_origin_fixture" and not launch.disabled,
		"the fixture overlay offers Play for the invalid curated pin"):
		return false
	launch.grab_focus()
	launch.pressed.emit()
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not is_instance_valid(atlas) or current_scene != title or not bool(title.get("_transitioning")):
			break
	await process_frame
	if not _check(is_instance_valid(atlas) and current_scene == title and atlas.visible and not bool(title.get("_transitioning"))
		and atlas.get("selected_destination_id") == &"bad_origin_fixture"
		and root.gui_get_focus_owner() == launch,
		"invalid curated pin keeps the Atlas, its selection, and Play focus"):
		return false
	atlas.call("_set_selected_destination", &"origin_fixture")
	await process_frame
	if not _check(atlas.get("selected_destination_id") == &"origin_fixture" and not launch.disabled,
		"the valid curated pin is selectable after a failed launch"):
		return false
	launch.pressed.emit()
	deadline = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene != title:
			break
	return _check(current_scene != null and current_scene != title, "a valid curated retry reaches the playable world")


func _verify_world(label: String) -> bool:
	var world := current_scene
	if not _check(is_instance_valid(world), "%s world is current" % label):
		return false
	var deadline := Time.get_ticks_msec() + 15000
	while not bool(world.call("is_publication_ready")) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(bool(world.call("is_publication_ready")), "%s publishes its live session" % label):
		return false
	var streamer := _find_first(world, &"streamer") as WorldChunkStreamer
	var runner := _find_first(world, &"runner") as Node3D
	if not _check(is_instance_valid(streamer) and is_instance_valid(runner), "%s uses shared streamer and Chibi" % label):
		return false
	var interactive_meadow := world.get_node_or_null("InteractiveMeadow") as Node3D
	_check(is_instance_valid(interactive_meadow)
		and interactive_meadow.get_script() == InteractiveMeadowScript
		and interactive_meadow.get("terrain") == world.get("terrain"),
		"%s mounts Interactive Meadow on the authored Terrain3D runtime" % label)
	var body: CharacterBody3D
	var camera: Camera3D
	var hud: TouchControlsHUD
	if runner is ChibiPlayer:
		body = (runner as ChibiPlayer).chibi
		camera = (runner as ChibiPlayer).camera
		hud = world.get_node_or_null("TouchControlsHUD") as TouchControlsHUD
	else:
		var legacy := runner as ParkourController
		body = legacy
		camera = legacy.camera_ctrl.active_camera
		hud = legacy.touch_hud
	_check(root.get_camera_3d() == camera and is_instance_valid(hud)
		and root.size_changed.is_connected(Callable(hud, "_layout")),
		"%s binds Chibi's camera and HUD to the live viewport" % label)
	for _frame in range(180):
		await physics_frame
		if streamer.get_loaded_cells().size() == FIXTURE_CELL_COUNT and body.is_on_floor():
			break
	_check(streamer.get_loaded_cells().size() == FIXTURE_CELL_COUNT and body.is_on_floor(),
		"%s starts grounded with all four nearby cells ready (runner %s, cells %s)"
		% [label, body.global_position, streamer.get_loaded_cells()])
	var marker := _find_placement(world, MARKER_ID)
	var marker_scene := "woodland_fungus_marker.tscn" \
		if OS.get_cmdline_user_args().has("--expect-renamed-asset") else "fungus_block.tscn"
	_check(marker != null and marker.get_meta("asset_id", "") == "scenery.fungus_block"
		and marker.scene_file_path.get_file() == marker_scene,
		"%s resolves %s through stable asset and placement IDs" % [label, marker_scene])
	var beam := _find_first(world, &"beam") as ParkourBalanceBeam
	if not _check(is_instance_valid(beam) and is_equal_approx(beam.beam_length, 6.0)
		and is_equal_approx(beam.global_position.z, 2.0) and _count_beams(world) == 1,
		"%s instantiates one tuned six-metre beam in its anchor cell" % label):
		return false
	if runner is ChibiPlayer:
		(runner as ChibiPlayer).orient_camera_to(Transform3D.IDENTITY)
	else:
		(runner as ParkourController).chibi_input.set_touch_mode(true)
		(runner as ParkourController).camera_ctrl.yaw = 0.0
	for route: Array in [
		[Vector3(4, 0, 8), Vector2i(-1, 0), &"move_left"],
		[Vector3(-4, 0, 8), Vector2i(0, 0), &"move_right"],
		[Vector3(-8, 0, 4), Vector2i(-1, -1), &"move_forward"],
		[Vector3(-8, 0, -4), Vector2i(-1, 0), &"move_back"],
		[Vector3(-4, 0, -8), Vector2i(0, -1), &"move_right"],
		[Vector3(4, 0, -8), Vector2i(-1, -1), &"move_left"],
		[Vector3(3, 0, 4), Vector2i(0, -1), &"move_forward"],
		[Vector3(3, 0, -4), Vector2i(0, 0), &"move_back"],
	]:
		var crossed := await _walk_seam(runner, body, streamer, route[0], route[1], route[2])
		_check(crossed, "%s walks from %s to %s with collision" % [label, Format.cell_for_position(route[0]), route[1]])
	_reset_actor(runner, Vector3(4, 1.5, 4))
	for _frame in range(8):
		await physics_frame
	var teleport := ChibiRunnerTeleportAdapter.new()
	teleport.bind(world, runner)
	var destination := teleport.find_safe_standing_destination(4.0, 4.0)
	_check(bool(destination.get("ok", false)), "%s finds a supported teleport destination" % label)
	if bool(destination.get("ok", false)):
		var position: Vector3 = destination.position
		_check(teleport.commit_destination(position) and body.global_position.is_equal_approx(position),
			"%s commits teleport to the live movement body" % label)
	if runner is ChibiPlayer:
		var player := runner as ChibiPlayer
		var station := player.get_node_or_null("StationInteractor") as ChibiStationInteractor
		var water := world.get_node_or_null("WaterAdapter") as ChibiWaterAdapter
		_check(station != null and station.character == player.chibi and station.get_pose_receiver() != null,
			"Adaptive authored station uses the live Chibi and pose receiver")
		_check(water != null and player.get_read_view().has_method("has_active_water"),
			"Adaptive authored world binds the shared water adapter")
		if station != null:
			var beam_cap := beam.get_node_or_null("StationCapability") as ParkourBalanceBeamCapability
			var mid := beam.to_global(Vector3(0, beam.beam_radius, -beam.beam_length * 0.5))
			player.travel_to(Transform3D(Basis.IDENTITY, mid))
			var contact := station.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
			var offer := beam_cap.make_landing_offer(contact) if beam_cap != null else null
			var entered := offer != null and station.request_station_entry(offer).accepted
			_check(entered and station.has_active_station(), "The authored beam accepts the Adaptive actor")
			hud.set_world_modal(true)
			_check(not station.has_active_station() and not station.enabled,
				"Designer modal releases station ownership")
			hud.set_world_modal(false)
			_check(station.enabled, "Designer close restores station input")
			player.travel_to(Transform3D(Basis.IDENTITY, Vector3(4, 1.5, 4)))
		var runtime := world.get("terrain_water_runtime") as AuthoredTerrainWaterRuntime
		if runtime != null and water != null:
			var body_water := runtime.body()
			var original := body_water.surface_map
			var samples := {}
			for z in range(10, 15):
				for x in range(10, 15):
					samples[z * 64 + x] = {
						"wet": true, "surface_height_m": 2.5, "depth_m": 2.5, "volume_m3": 2.5}
			body_water.set_surface_map({"cells": {Vector2i.ZERO: samples}, "sample_count": samples.size()})
			player.travel_to(Transform3D(Basis.IDENTITY, Vector3(12, 1.3, 12)))
			for _frame in range(8):
				await physics_frame
			_check(bool(water.get_water_state().get("swimming", false))
				and player.get_read_view().has_active_water(),
				"Adaptive actor swims in the authored terrain water volume")
			water.reset()
			body_water.set_surface_map(original)
			player.travel_to(Transform3D(Basis.IDENTITY, Vector3(4, 1.5, 4)))
		else:
			_check(false, "Authored water runtime is present")
	return true


func _return_to_curated_postcard() -> void:
	current_scene.call("return_to_atlas")
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene == null or current_scene.scene_file_path != TITLE:
			continue
		var atlas := current_scene.get_node_or_null("AtlasPreview") as Control
		if atlas != null and atlas.visible:
			_check(atlas.get("selected_destination_id") == &"origin_fixture",
				"leaving the world restores its curated Atlas postcard")
			return
	_check(false, "leaving the world returns to the Atlas")


func _reset_actor(runner: Node3D, position: Vector3) -> void:
	if runner is ChibiPlayer:
		(runner as ChibiPlayer).travel_to(Transform3D(Basis.IDENTITY, position))
	else:
		(runner as ParkourController).reset_for_respawn(position)


func _walk_seam(runner: Node3D, body: CharacterBody3D, streamer: WorldChunkStreamer, start: Vector3,
		destination: Vector2i, action: StringName) -> bool:
	_reset_actor(runner, start + Vector3.UP * 1.5)
	for _frame in range(120):
		await physics_frame
		if body.is_on_floor():
			break
	if not body.is_on_floor() or not streamer.is_chunk_ready(destination):
		return false
	Input.action_press(action)
	var airborne := 0
	var crossed := false
	for _frame in range(180):
		await physics_frame
		airborne = 0 if body.is_on_floor() else airborne + 1
		if airborne > 2:
			break
		if Format.cell_for_position(body.global_position) == destination:
			crossed = true
			break
	Input.action_release(action)
	return crossed and streamer.is_chunk_ready(destination)


func _round_trip(fixture: String, target: String, world_data: Dictionary) -> void:
	var encoded_manifest: Dictionary = world_data.manifest.duplicate(true)
	var chunks: Dictionary = world_data.chunks
	DirAccess.make_dir_recursive_absolute(target.path_join("chunks"))
	for record: Dictionary in encoded_manifest.chunks:
		var cell := Vector2i(int(record.cell[0]), int(record.cell[1]))
		var bytes: PackedByteArray = Format.encode_chunk(chunks[cell])
		var digest := Format.sha256_hex(bytes)
		record.file = "chunks/%s.json" % digest
		record.sha256 = digest
		_write(target.path_join(record.file), bytes)
	_write(target.path_join("world.json"), Format.encode_manifest(encoded_manifest))
	var reopened := Loader.prepare_local(target)
	_check(reopened.ok and reopened.data.manifest.level_id == LEVEL_ID
		and reopened.data.manifest.revision_id == REVISION_ID
		and reopened.data.chunks == chunks,
		"encode and reopen %s with identical placement IDs, assets, transforms and overrides" % fixture)


func _reject_bad_sources(fixture: String, fixture_hash: String, base: String, valid: String, manifest: Dictionary) -> void:
	var world := current_scene
	var session := world.get("world_session") as WorldSession
	var service := WorldSaveService.of(session)
	if not _check(is_instance_valid(session) and service != null and service.scope != null, "capture the active world session and save scope"):
		return
	var scope := service.scope
	var save_hashes := _save_scope_hashes(scope.dir)
	var expected_codes := {
		"version": &"unsupported_version",
		"missing_asset": &"missing_asset",
		"escaping_path": &"invalid_chunk_path",
		"mismatched_digest": &"chunk_hash_mismatch",
	}
	for case_name: String in expected_codes:
		var damaged := manifest.duplicate(true)
		var target := "%s_%s" % [base, case_name]
		_copy_world(fixture, target, manifest)
		var cell: Dictionary = damaged.chunks[0]
		match case_name:
			"version":
				damaged.schema_version = 99
			"missing_asset":
				var chunk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture.path_join(cell.file)))
				chunk.placements[0].asset_id = "scenery.missing_fixture"
				var bytes := Format.encode_chunk(chunk)
				cell.sha256 = Format.sha256_hex(bytes)
				cell.file = "chunks/%s.json" % cell.sha256
				_write(target.path_join(cell.file), bytes)
			"escaping_path":
				cell.file = "../" + str(cell.file)
			"mismatched_digest":
				_write(target.path_join(cell.file), "{}".to_utf8_buffer())
		_write(target.path_join("world.json"), JSON.stringify(damaged).to_utf8_buffer())
		var before := FileAccess.get_sha256(target.path_join("world.json"))
		var refused := Loader.prepare_local(target)
		_check(not refused.ok and refused.code == expected_codes[case_name],
			"%s rejected with code %s" % [case_name, refused.code])
		_check(current_scene == world and world.get("world_session") == session and service.scope == scope
			and FileAccess.get_sha256(target.path_join("world.json")) == before
			and FileAccess.get_sha256(valid.path_join("world.json")) == fixture_hash
			and FileAccess.get_sha256(fixture.path_join("world.json")) == fixture_hash
			and _save_scope_hashes(scope.dir) == save_hashes,
			"%s preserves the active root, session, save files and authored bytes" % case_name)
	var high_spawn := base + "_unsupported_spawn"
	_copy_world(fixture, high_spawn, manifest)
	var raised_spawn := manifest.duplicate(true)
	raised_spawn.spawn.position_m[1] = 50.0
	_write(high_spawn.path_join("world.json"), JSON.stringify(raised_spawn).to_utf8_buffer())
	var candidate := Loader.prepare_local(high_spawn)
	if _check(candidate.ok, "unsupported physical spawn passes format validation"):
		var mouse_mode := Input.mouse_mode
		var refused := await Loader.stage(candidate.data, self)
		_check(not refused.ok and refused.code == &"spawn_unavailable",
			"staging rejects a spawn with no reachable ground (%s)" % refused.code)
		_check(current_scene == world and service.scope == scope and Input.mouse_mode == mouse_mode
			and _save_scope_hashes(scope.dir) == save_hashes,
			"staging failure preserves the active scene, save and input state")
	if OS.get_name() in ["macOS", "Linux"]:
		var linked := base + "_linked"
		DirAccess.make_dir_recursive_absolute(linked)
		_write(linked.path_join("world.json"), FileAccess.get_file_as_bytes(fixture.path_join("world.json")))
		var local := DirAccess.open(linked)
		var link_error := local.create_link(ProjectSettings.globalize_path(valid.path_join("chunks")), "chunks")
		if _check(link_error == OK, "create a local link into another world for the containment probe"):
			var refused := Loader.prepare_local(linked)
			_check(not refused.ok and current_scene == world and service.scope == scope,
				"linked chunk directory is rejected while the active world stays mounted (%s)" % refused.code)


func _copy_world(fixture: String, target: String, manifest: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(target.path_join("chunks"))
	for chunk: Dictionary in manifest.chunks:
		var file: String = chunk.file
		_write(target.path_join(file), FileAccess.get_file_as_bytes(fixture.path_join(file)))
	_write(target.path_join("world.json"), FileAccess.get_file_as_bytes(fixture.path_join("world.json")))


func _save_scope_hashes(path: String) -> Dictionary:
	var hashes: Dictionary = {}
	if not DirAccess.dir_exists_absolute(path):
		return hashes
	for file: String in DirAccess.get_files_at(path):
		hashes[file] = FileAccess.get_sha256(path.path_join(file))
	return hashes


func _find_first(node: Node, type: StringName) -> Node:
	match type:
		&"runner":
			if node is ParkourController or node is ChibiPlayer:
				return node
		&"streamer":
			if node is WorldChunkStreamer:
				return node
		&"beam":
			if node is ParkourBalanceBeam:
				return node
	for child: Node in node.get_children():
		var found := _find_first(child, type)
		if found != null:
			return found
	return null


func _find_placement(node: Node, placement_id: String) -> Node:
	if node.get_meta("placement_id", "") == placement_id:
		return node
	for child: Node in node.get_children():
		var found := _find_placement(child, placement_id)
		if found != null:
			return found
	return null


func _count_beams(node: Node) -> int:
	var count := 1 if node is ParkourBalanceBeam else 0
	for child: Node in node.get_children():
		count += _count_beams(child)
	return count


func _save_capture() -> void:
	var path := OS.get_environment("CHIBI_WORLD_FIXTURE_CAPTURE")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(path) == OK, "capture the curated fixture at %dx%d" % [image.get_width(), image.get_height()])


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "write scratch world fixture")
	else:
		file.store_buffer(bytes)


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	_ok = _ok and condition
	print("%s %s" % ["PASS" if condition else "FAIL", description])
	return condition
