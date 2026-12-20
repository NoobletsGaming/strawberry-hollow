extends "res://tests/sandboxed_test.gd"
## Runs Designer Mode through the shipped HUD against the #161 origin fixture.
## The default path copies the checked-in fixture to an isolated local-world
## directory and opens it through AuthoredWorldLoader. Native export QA can
## pass --exercise-atlas to exercise the pinned Title -> Play -> Atlas route.

const Loader := preload("res://features/world_loading/authored_world_loader.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")
const WorldSaveServiceScript := preload("res://features/living_world/world_save_service.gd")
const SOURCE_FIXTURE := "res://tests/fixtures/authored_world"
const BUNDLED_FIXTURE := "res://authored_worlds/origin_fixture"
const TITLE_SCENE := "res://ui/menu/main_menu.tscn"
const LEVEL_ID := "9b92ecba-85bc-496e-b0cc-96dce0954e02"
const REVISION_ID := "98010111-8e8e-400c-9a9f-24b9bd35effa"
const MARKER_ID := "589d921e-5bc1-422c-8d69-000000000001"
const BEAM_ID := "589d921e-5bc1-422c-8d69-000000000005"
const AUTHORING_PLACEMENT_ASSET_ID := "nature.stone.creek_skimmer"
const AUTHORING_PLACEMENT_POSITION := Vector3(20.0, 0.5, 20.0)
const HAND_EDITED_PLACEMENT_POSITION := Vector3(18.0, 0.5, 18.0)
const BEAM_SOURCE_POSITION := Vector3(8.0, 0.5, 2.0)
const BEAM_SEAM_POSITION := Vector3(-1.0, 0.5, 2.0)
const RUNNER_CELL := Vector2i(0, 0)
const FAR_CELL := Vector2i(-1, -1)
const BEAM_OVERHANG_RUNNER_CELL := Vector2i(0, -1)
const BEAM_OWNER_CELL := Vector2i(0, 0)
const FIXTURE_CELLS := [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0)]
const CELL_SIZE_M := 64.0

var _failed := 0
var _checks := 0
var _mobile_menu := false
var _capture_dir := ""
var _local_fixture_root := ""
var _capture_prefix := "designer"
var _seed_creation_allowed := true
var _writable_level_id := ""


class FixtureMoveTool:
	extends ShWorldEditorTool

	const MoveScript := preload("res://features/world_authoring/edits/world_authoring_edits.gd")

	var move_intent: Variant
	var cancel_reasons: Array[StringName] = []
	var preview_requests := 0
	var apply_requests := 0


	func configure_move(placement_id: StringName, position: Vector3) -> void:
		move_intent = MoveScript.MovePlacement.new(placement_id, position)


	func request_move_preview() -> void:
		preview_requests += 1
		request_operation(ShWorldEditorOperation.preview(move_intent))


	func request_apply() -> void:
		apply_requests += 1
		request_operation(ShWorldEditorOperation.apply(null))


	func _on_cancel(reason: StringName) -> void:
		cancel_reasons.append(reason)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	_mobile_menu = args.has("--mobile-menu")
	_capture_dir = OS.get_environment("CHIBI_DESIGNER_CAPTURE_DIR").strip_edges()
	print("Designer fixture flow user data: %s" % OS.get_user_data_dir())
	print("Designer fixture flow mode: %s%s" % [
		"mobile-menu" if _mobile_menu else "desktop",
		", pinned Atlas" if args.has("--exercise-atlas") else ", copied local fixture",
	])

	if args.has("--exercise-atlas"):
		if not await _ensure_title(args.has("--native-qa")):
			_finish()
			return
		if not await _launch_origin_fixture_from_atlas():
			_finish()
			return
		if not await _verify_live_fixture("curated-denied", true):
			_finish()
			return
		if not await _return_to_atlas_and_enable_developer_mode():
			_finish()
			return
		if not await _launch_origin_fixture_from_atlas():
			_finish()
			return
		if not await _verify_live_fixture("curated-opted-in", false):
			_finish()
			return
	else:
		if not await _ensure_title(args.has("--native-qa")):
			_finish()
			return
		if not await _open_copied_local_fixture():
			_finish()
			return
		if not await _verify_live_fixture("local", true):
			_finish()
			return

	if not await _run_disposable_writable_copy():
		_finish()
		return

	_finish()


func _finish() -> void:
	print("=== DESIGNER FIXTURE FLOW: %d checks, %d failures ===" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _ensure_title(native_qa: bool) -> bool:
	if _is_title_scene(current_scene):
		return true
	if native_qa:
		var deadline := Time.get_ticks_msec() + 30_000
		while Time.get_ticks_msec() < deadline and not _is_title_scene(current_scene):
			await process_frame
		return _check(_is_title_scene(current_scene),
			"native QA waits for its already-running Title scene without scheduling another")
	var startup: String = ProjectSettings.get_setting("application/run/main_scene", TITLE_SCENE)
	if not _check(change_scene_to_file(startup) == OK, "configured startup opens for fixture entry"):
		return false
	var deadline := Time.get_ticks_msec() + 30_000
	while Time.get_ticks_msec() < deadline and not _is_title_scene(current_scene):
		await process_frame
	return _check(_is_title_scene(current_scene), "startup reaches Title")


func _is_title_scene(scene: Node) -> bool:
	return is_instance_valid(scene) and str(scene.get("scene_file_path")) == TITLE_SCENE


func _open_copied_local_fixture() -> bool:
	var fixture := BUNDLED_FIXTURE if FileAccess.file_exists(BUNDLED_FIXTURE.path_join("world.json")) else SOURCE_FIXTURE
	var manifest_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(fixture.path_join("world.json")))
	if not _check(manifest_value is Dictionary, "read the #161 origin fixture manifest"):
		return false
	var manifest: Dictionary = manifest_value
	var local_name := "phase163_designer_%d" % OS.get_process_id()
	var local_root := "user://authored_worlds/" + local_name
	_local_fixture_root = local_root
	if not _copy_world(fixture, local_root, manifest):
		return false
	var prepared := Loader.prepare_local(local_root)
	if not _check(prepared.ok, "loader validates an isolated copied local fixture: %s" % prepared.detail):
		return false
	_check(prepared.data.manifest.level_id == LEVEL_ID
		and prepared.data.manifest.revision_id == REVISION_ID
		and prepared.data.chunks.size() == FIXTURE_CELLS.size(),
		"copied local fixture keeps the #161 identity and four signed cells")
	var staged := await Loader.stage(prepared.data, self)
	if not _check(staged.ok, "shared loader stages the copied fixture and spawn collision: %s" % staged.detail):
		return false
	if not _check(Loader.activate(staged.data, self) == OK,
			"shared loader publishes the copied local fixture"):
		return false
	return await _wait_for_authored_world("copied local fixture")


func _copy_world(fixture: String, local_root: String, manifest: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(local_root.path_join("chunks"))
	for chunk: Dictionary in manifest.chunks:
		var source := fixture.path_join(str(chunk.file))
		if not _check(FileAccess.file_exists(source), "fixture chunk exists: %s" % [chunk.cell]):
			return false
		var write_error := _write(local_root.path_join(str(chunk.file)), FileAccess.get_file_as_bytes(source))
		if write_error != OK:
			return _check(false, "copy fixture chunk %s (error %d)" % [chunk.cell, write_error])
	var manifest_error := _write(local_root.path_join("world.json"),
		FileAccess.get_file_as_bytes(fixture.path_join("world.json")))
	return _check(manifest_error == OK, "copy fixture manifest into its isolated local directory")


func _launch_origin_fixture_from_atlas() -> bool:
	var title := current_scene
	if not _check(_is_title_scene(title), "Atlas fixture launch starts from Title"):
		return false
	var play := title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _check(is_instance_valid(play), "Title exposes its normal Play control"):
		return false
	play.pressed.emit()
	var deadline := Time.get_ticks_msec() + 15_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(title) and not bool(title.get("_transitioning")):
			var atlas := title.get_node_or_null("AtlasPreview") as Control
			if is_instance_valid(atlas) and atlas.is_visible_in_tree():
				break
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	if not _check(is_instance_valid(atlas) and atlas.is_visible_in_tree(), "Title Play opens the Roaming Atlas"):
		return false
	atlas.call("_set_selected_destination", &"origin_fixture")
	await process_frame
	if not _check(atlas.get("selected_destination_id") == &"origin_fixture",
			"select the real #161 origin fixture pin"):
		return false
	var launch := atlas.get_node_or_null("DesignCanvas/Postcard/LaunchButton") as BaseButton
	if not _check(is_instance_valid(launch) and not launch.disabled,
			"the curated origin fixture offers its normal Play action"):
		return false
	launch.pressed.emit()
	return await _wait_for_authored_world("curated origin fixture")


func _wait_for_authored_world(label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 60_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) \
				and current_scene.has_method("is_publication_ready") \
				and bool(current_scene.call("is_publication_ready")):
			var runner := current_scene.get("runner") as Node
			var view: Object = runner.call("get_read_view") if is_instance_valid(runner) else null
			var settle_deadline := Time.get_ticks_msec() + 10_000
			while Time.get_ticks_msec() < settle_deadline and is_instance_valid(view) \
					and not bool(view.call("is_grounded")):
				await physics_frame
			return _check(is_instance_valid(view) and bool(view.call("is_grounded")),
				"%s publishes and lets Chibi settle onto fixture collision" % label)
	return _check(false, "%s publishes before the entry deadline" % label)


func _return_to_atlas_and_enable_developer_mode() -> bool:
	var world := current_scene
	if not _check(is_instance_valid(world) and world.has_method("return_to_atlas"),
			"the curated world exposes its shared Atlas return route"):
		return false
	world.call("return_to_atlas")
	var deadline := Time.get_ticks_msec() + 30_000
	var title: Node
	var atlas: Control
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if _is_title_scene(current_scene):
			title = current_scene
			atlas = title.get_node_or_null("AtlasPreview") as Control
			if is_instance_valid(atlas) and atlas.is_visible_in_tree() \
					and not bool(title.get("_transitioning")):
				break
	if not _check(is_instance_valid(atlas) and atlas.is_visible_in_tree(),
			"leaving the fixture restores the selected Atlas postcard"):
		return false
	_check(atlas.get("selected_destination_id") == &"origin_fixture",
		"Atlas return keeps the origin fixture selected")
	var back := atlas.get_node_or_null("DesignCanvas/BackButton") as BaseButton
	if not _check(is_instance_valid(back), "Atlas exposes its normal Back control"):
		return false
	back.pressed.emit()
	deadline = Time.get_ticks_msec() + 15_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not bool(title.get("_transitioning")) and title.get_node("ArtworkCanvas/TitleArt").is_visible_in_tree():
			break
	var berry := title.get_node_or_null("ArtworkCanvas/TitleArt/BerryButton") as BaseButton
	if not _check(is_instance_valid(berry) and berry.is_visible_in_tree(),
			"Atlas Back restores the visible Title strawberry"):
		return false
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	if not _check(is_instance_valid(policy) and not bool(policy.call("is_developer_mode_enabled")),
			"the first fixture entry did not enable developer access"):
		return false
	for _press in range(3):
		berry.pressed.emit()
		await process_frame
	return _check(bool(policy.call("is_developer_mode_enabled")),
		"three Title strawberry presses enable this app session before the pinned retry")


func _verify_live_fixture(label: String, submit_denial: bool) -> bool:
	var world := current_scene
	if not _check(is_instance_valid(world) and world.has_method("is_publication_ready")
			and bool(world.call("is_publication_ready")), "%s authored world is published" % label):
		return false
	var runner := world.get("runner") as Node3D
	var streamer := world.get("streamer") as Node
	var sky := world.get("world_sky") as Node
	var host := world.get_node_or_null("WorldDesignerHost")
	if not _check(is_instance_valid(runner) and is_instance_valid(streamer)
			and is_instance_valid(sky) and is_instance_valid(host),
			"%s composes Chibi, shared streamer, sky and Designer host" % label):
		return false
	var read_view: Object = runner.call("get_read_view")
	var runner_position: Vector3 = read_view.call("get_world_position")
	var gameplay_camera := (runner as ChibiPlayer).camera
	var hud := _hud_for_runner(runner)
	var console_session := hud.get_node_or_null("GameConsoleSession")
	var console_hud := hud.get_node_or_null("HUDRoot/GameConsoleHUD") as Control
	var registry: Object = console_session.get("registry") if is_instance_valid(console_session) else null
	if not _check(read_view.is_available() and read_view.call("is_grounded"), "%s starts with grounded Chibi" % label):
		return false
	_check(world.get_node_or_null("Terrain") != null,
		"%s uses the fixture terrain owned by the shared world entry" % label)
	_check(_has_placement(world, MARKER_ID, "scenery.fungus_block"),
		"%s streams the fixture's stable fungus placement ID" % label)
	for cell: Vector2i in FIXTURE_CELLS:
		_check(bool(world.call("is_streaming_cell_ready", cell)),
			"%s begins with fixture cell %s ready after collision" % [label, cell])
	_check(root.get_camera_3d() == gameplay_camera,
		"%s begins on Chibi's live gameplay camera" % label)
	if not is_instance_valid(registry) or not is_instance_valid(console_hud):
		return _check(false, "%s has the live game console and command registry" % label)

	var source_root := BUNDLED_FIXTURE if label.begins_with("curated") else _local_fixture_root
	var source_manifest_path := source_root.path_join("world.json") if source_root != "" else ""
	var source_hash_before := FileAccess.get_sha256(source_manifest_path) if FileAccess.file_exists(source_manifest_path) else ""
	var local_manifest_path := _local_fixture_root.path_join("world.json")
	var local_hash_before := FileAccess.get_sha256(local_manifest_path) \
		if _local_fixture_root != "" and FileAccess.file_exists(local_manifest_path) else ""
	var save_hashes_before := _save_scope_hashes(world)
	var old_load_distance := float(streamer.get("load_distance"))
	var old_unload_distance := float(streamer.get("unload_distance"))
	# Keep the published scene's production tuning intact after this temporary
	# test-only radius change. It proves that both live camera interest and the
	# runner support lease participate in the bounded working set.
	streamer.set("load_distance", 8.0)
	streamer.set("unload_distance", 16.0)
	if not await _wait_for_loaded_cells(streamer, [RUNNER_CELL], 10_000):
		streamer.set("load_distance", old_load_distance)
		streamer.set("unload_distance", old_unload_distance)
		return _check(false, "%s releases non-runner fixture cells under the small test radius" % label)
	_check(_loaded_cells(streamer) == [RUNNER_CELL],
		"%s starts with only Chibi's directly occupied cell after tightening test radii" % label)

	if submit_denial:
		var is_opted_in := bool(root.get_node("DeveloperConsolePolicy").call("is_developer_mode_enabled"))
		_check(not is_opted_in, "%s begins the denied command probe without developer opt-in" % label)
		var authoring_denial := await _submit_game_console_command(hud, console_hud,
			registry, "/author catalog", "%s submits /author before strawberry opt-in" % label)
		_check(not authoring_denial.succeeded
			and authoring_denial.message.contains("Enable developer mode"),
			"%s keeps authored-world queries behind developer opt-in" % label)
		await _submit_designer_by_keyboard(hud, console_hud, registry, host, false,
			"%s denies /designer before strawberry opt-in" % label)
		_check(not bool(host.call("is_open")) and root.get_camera_3d() == gameplay_camera,
			"%s denial leaves the gameplay camera and editor closed" % label)
		_check(read_view.call("is_grounded") and _runner_position(runner).is_equal_approx(runner_position),
			"%s denial leaves Chibi grounded at the same position" % label)

		if label == "local":
			_enable_developer_policy_for_local_fixture()
			await _verify_designer_session(label)
			await _verify_spanning_beam_support_lease(label, world, runner, read_view,
				host, hud, console_hud, registry, streamer)
	else:
		await _verify_designer_session(label)
		if label == "curated-opted-in":
			await _verify_spanning_beam_support_lease(label, world, runner, read_view,
				host, hud, console_hud, registry, streamer)
	_check(source_hash_before.is_empty() or FileAccess.get_sha256(source_manifest_path) == source_hash_before,
		"%s fixture source bytes remain unchanged" % label)
	_check(local_hash_before.is_empty() or FileAccess.get_sha256(local_manifest_path) == local_hash_before,
		"%s copied local fixture bytes remain unchanged" % label)
	_check(_save_scope_hashes(world) == save_hashes_before,
		"%s camera navigation and read-only inspection do not write world save records" % label)

	streamer.set("load_distance", old_load_distance)
	streamer.set("unload_distance", old_unload_distance)
	return _failed == 0


func _enable_developer_policy_for_local_fixture() -> void:
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	if policy == null:
		_check(false, "developer policy autoload exists for the local fixture")
		return
	for _press in range(3):
		policy.call("record_title_berry_press")
	_check(bool(policy.call("is_developer_mode_enabled")),
		"three app-session berry presses enable the local fixture entry probe")


func _verify_designer_session(label: String) -> void:
	_capture_prefix = label
	var world := current_scene
	var runner := world.get("runner") as Node3D
	var read_view: Object = runner.call("get_read_view")
	var runner_position: Vector3 = read_view.call("get_world_position")
	var gameplay_camera := (runner as ChibiPlayer).camera
	var hud := _hud_for_runner(runner)
	var console_hud := hud.get_node("HUDRoot/GameConsoleHUD") as Control
	var registry: Object = hud.get_node("GameConsoleSession").get("registry")
	var host := world.get_node("WorldDesignerHost")
	var prior_mouse_mode := Input.mouse_mode
	var terrain := world.get("terrain") as Object
	var prior_clipmap_target: Variant = terrain.get("clipmap_target") if is_instance_valid(terrain) else null
	if _mobile_menu:
		var console_button := hud.get_node("HUDRoot/TouchConsole") as Button
		_check(console_button.visible,
			"%s reveals the touch Console opener after opt-in on --mobile-menu" % label)
		await _submit_designer_by_touch(hud, console_hud, registry, host,
			"%s touch Console opener submits /designer" % label)
	else:
		await _submit_designer_by_keyboard(hud, console_hud, registry, host, true,
			"%s keyboard slash and Enter open Designer Mode" % label)

	if not _check(bool(host.call("is_open")), "%s holds an active Designer session" % label):
		return
	var editor := host.call("get_editor_session") as Node
	if not _check(is_instance_valid(editor) and editor.get("is_open"),
			"%s exposes the active portable camera and toolbar session" % label):
		return
	_check(bool(host.call("is_read_only")),
		"%s curated/local #161 fixture remains read-only until #162 authority exists" % label)
	var edit_results: Array[WorldDesignerEditResult] = []
	host.connect(&"edit_result", func(result: WorldDesignerEditResult) -> void: edit_results.append(result))
	host.call("submit_tool_operation", ShWorldEditorOperation.preview({"fixture": "read_only_probe"}))
	await process_frame
	_check(not edit_results.is_empty() and not edit_results.back().succeeded
		and edit_results.back().code == &"denied"
		and edit_results.back().message.contains("read-only"),
		"%s routes an edit request to the missing #162 authority and returns a read-only denial" % label)
	_check(root.get_camera_3d() == editor.get("camera"),
		"%s routes the viewport camera to Designer while leaving Chibi's camera intact" % label)
	if is_instance_valid(terrain):
		var designer_camera := editor.get("camera") as Camera3D
		var current_clipmap_target: Variant = terrain.get("clipmap_target")
		_check(_clipmap_target_is_camera(current_clipmap_target, terrain, designer_camera),
			"%s follows the Designer camera for terrain clipmap detail" % label)
	_check(hud.is_gameplay_input_suppressed() and bool(hud.get("_world_modal")),
		"%s claims the gameplay HUD modal while Designer is open" % label)
	_check(read_view.call("is_grounded") and _runner_position(runner).is_equal_approx(runner_position),
		"%s leaves grounded Chibi and its transform in the gameplay owner" % label)
	var editor_focus: Vector3 = editor.get_node("CameraRig").get("focus_point")
	_check(editor_focus.is_equal_approx(runner_position),
		"%s camera begins focused on Chibi" % label)
	await _save_capture("live")

	var streamer := world.get("streamer") as Node
	var rig := editor.get_node("CameraRig")
	var toolbar := editor.get("toolbar") as Node
	_check(is_instance_valid(toolbar), "%s has the default game toolbar" % label)
	if not is_instance_valid(toolbar):
		return
	await _exercise_lighting_preview(world, host, editor, toolbar, world.get("world_sky") as Node, label)
	await _navigate_to_far_cell(editor, rig, world, streamer, runner, read_view, runner_position, label)
	await _exercise_toolbar_camera_gestures(editor, toolbar, rig, label)

	var return_button := toolbar.get("return_button") as BaseButton
	if is_instance_valid(return_button):
		await _tap_control(return_button, 122)
	else:
		_check(false, "%s exposes Return to Chibi control" % label)
	await process_frame
	var returned_focus: Vector3 = rig.get("focus_point")
	var world_focus: Vector3 = world.call("get_streaming_focus")
	_check(returned_focus.is_equal_approx(runner_position)
		and world_focus.is_equal_approx(runner_position),
		"%s Return to Chibi restores camera and streaming focus without moving the actor" % label)
	await _wait_for_loaded_cells(streamer, [RUNNER_CELL], 10_000)
	_check(bool(world.call("is_streaming_cell_ready", RUNNER_CELL)),
		"%s runner support cell stays ready after camera return" % label)
	_check(not bool(world.call("is_streaming_cell_ready", FAR_CELL)),
		"%s camera return retires the far signed cell after interest moves home" % label)
	_check(read_view.call("is_grounded") and _runner_position(runner).is_equal_approx(runner_position),
		"%s keeps Chibi grounded and stationary through camera return" % label)
	rig.call("set_focus_point", Vector3(-32.0, runner_position.y, -32.0))
	if await _wait_for_loaded_cells(streamer, [FAR_CELL, RUNNER_CELL], 15_000):
		_check(bool(world.call("is_streaming_cell_ready", FAR_CELL)),
			"%s second far-cell visit reloads its chunk while Chibi support stays leased" % label)
	else:
		_check(false, "%s second far-cell visit reattaches both camera and support cells" % label)
	await _tap_control(return_button, 124)
	await _wait_for_loaded_cells(streamer, [RUNNER_CELL], 15_000)
	_check(not bool(world.call("is_streaming_cell_ready", FAR_CELL))
		and bool(world.call("is_streaming_cell_ready", RUNNER_CELL)),
		"%s second return retires the repeated far chunk and keeps Chibi support" % label)

	var exit_button := toolbar.get("exit_button") as BaseButton
	if is_instance_valid(exit_button):
		await _tap_control(exit_button, 123)
	else:
		_check(false, "%s exposes Exit Designer control" % label)
	await process_frame
	await process_frame
	_check(not bool(host.call("is_open")) and host.call("get_editor_session") == null,
		"%s exits and releases the scene-scoped Designer session" % label)
	_check(root.get_camera_3d() == gameplay_camera,
		"%s restores Chibi's previous gameplay camera" % label)
	_check(DisplayServer.get_name() == "headless" or Input.mouse_mode == prior_mouse_mode,
		"%s restores the gameplay mouse mode" % label)
	_check(not hud.is_gameplay_input_suppressed() and not bool(hud.get("_world_modal"))
		and bool((runner as ChibiPlayer)._controls_enabled),
		"%s restores touch HUD, modal state and runner input" % label)
	_check(read_view.call("is_grounded") and _runner_position(runner).is_equal_approx(runner_position),
		"%s exits with Chibi grounded at the original position" % label)
	var world_focus_after_exit: Vector3 = world.call("get_streaming_focus")
	_check(world_focus_after_exit.is_equal_approx(runner_position)
		and bool(world.call("is_streaming_cell_ready", RUNNER_CELL)),
		"%s restores live runner stream interest and retains nearby collision" % label)
	if is_instance_valid(terrain):
		_check(terrain.get("clipmap_target") == prior_clipmap_target,
			"%s restores the exact authored terrain clipmap target after close" % label)
	var clock := root.get_node_or_null("WorldClock")
	var sky := world.get("world_sky") as Node
	if is_instance_valid(clock) and is_instance_valid(sky):
		_check(_hour_distance(float(sky.call("displayed_hour")), float(clock.get("presentation_time_of_day"))) < 0.15,
			"%s reveals the current shared WorldClock presentation after exit" % label)
	await _save_capture("postexit")
	await _verify_runner_input_restored(runner, read_view, runner_position, label)

func _submit_designer_by_keyboard(hud: Node, console_hud: Control, registry: Object,
		host: Node, expected_success: bool, description: String) -> void:
	var log_before: Array = registry.call("get_log")
	_push_key(KEY_SLASH, "/".unicode_at(0), true)
	await process_frame
	_push_key(KEY_SLASH, 0, false)
	await process_frame
	var command_input := console_hud.find_child("CommandInput", true, false) as LineEdit
	if not _check(is_instance_valid(command_input) and bool(console_hud.call("is_editor_open")),
			"keyboard slash opens the real game console composer"):
		return
	for letter in "designer":
		var key := _letter_key(str(letter))
		_push_key(key, str(letter).unicode_at(0), true)
		await process_frame
		_push_key(key, 0, false)
		await process_frame
	_check(command_input.text == "/designer", "keyboard enters the zero-argument /designer command")
	_push_key(KEY_ENTER, 13, true)
	await process_frame
	_push_key(KEY_ENTER, 0, false)
	var entry_deadline := Time.get_ticks_msec() + 10_000
	while Time.get_ticks_msec() < entry_deadline:
		await process_frame
		var log_now: Array = registry.call("get_log")
		if log_now.size() > log_before.size() and (bool(host.call("is_open")) or not expected_success):
			break
	var log_after: Array = registry.call("get_log")
	if not _check(log_after.size() > log_before.size(), "%s" % description):
		return
	var result: Object = log_after.back()
	_check(bool(result.get("succeeded")) == expected_success,
		"command outcome matches expected %s" % ("entry" if expected_success else "denial"))
	if not expected_success:
		_check(str(result.get("message")).contains("Enable developer mode"),
			"denial explains the Title strawberry opt-in requirement")
	else:
		_check(bool(host.call("is_open")), "console dispatch enters the injected Designer host")


func _submit_designer_by_touch(hud: Node, console_hud: Control, registry: Object,
		host: Node, description: String) -> void:
	var log_before: Array = registry.call("get_log")
	var console_button := hud.get_node("HUDRoot/TouchConsole") as Button
	if not _check(console_button.visible, "the real touch Console opener is visible after opt-in"):
		return
	await _tap_control(console_button, 210)
	var command_input := console_hud.find_child("CommandInput", true, false) as LineEdit
	if not _check(bool(console_hud.call("is_editor_open")) and command_input.has_focus(),
			"raw touch on Console opens and focuses the existing composer"):
		return
	command_input.text = "/designer"
	command_input.text_changed.emit(command_input.text)
	var composer := console_hud.find_child("EditorComposer", true, false) as HBoxContainer
	var send := composer.get_node("SendCommand") as Button
	await _tap_control(send, 211)
	var deadline := Time.get_ticks_msec() + 10_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var log_now: Array = registry.call("get_log")
		if log_now.size() > log_before.size() and bool(host.call("is_open")):
			break
	var log_after: Array = registry.call("get_log")
	if not _check(log_after.size() > log_before.size(), "%s" % description):
		return
	var result: Object = log_after.back()
	_check(bool(result.get("succeeded")) and bool(host.call("is_open")),
		"touch Send dispatches /designer into the real world host")


func _submit_game_console_command(hud: Node, console_hud: Control, registry: Object,
		line: String, description: String) -> ShConsoleResult:
	var log_before: Array = registry.call("get_log")
	var console_button := hud.get_node("HUDRoot/TouchConsole") as Button
	var use_touch_console := _mobile_menu and console_button.visible
	if use_touch_console:
		await _tap_control(console_button, 212)
	else:
		_push_key(KEY_SLASH, "/".unicode_at(0), true)
		await process_frame
		_push_key(KEY_SLASH, 0, false)
		await process_frame
	var command_input := console_hud.find_child("CommandInput", true, false) as LineEdit
	if not _check(is_instance_valid(command_input) and bool(console_hud.call("is_editor_open")),
			"%s uses the visible gameplay command composer" % description):
		return ShConsoleResult.failure("The gameplay console composer is unavailable.")
	command_input.text = line
	command_input.text_changed.emit(line)
	if use_touch_console:
		var composer := console_hud.find_child("EditorComposer", true, false) as HBoxContainer
		var send := composer.get_node("SendCommand") as Button
		await _tap_control(send, 213)
	else:
		_push_key(KEY_ENTER, 13, true)
		await process_frame
		_push_key(KEY_ENTER, 0, false)
	var deadline := Time.get_ticks_msec() + 10_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var log_now: Array = registry.call("get_log")
		if log_now.size() > log_before.size():
			var latest: ShConsoleResult = log_now.back() as ShConsoleResult
			if latest.input_line == line:
				_check(true, description)
				return latest
	_check(false, "%s returns a result through the real game console" % description)
	return ShConsoleResult.failure("No console result was recorded.")


func _authoring_preview_token(message: String) -> int:
	var marker := message.find("token=")
	if marker < 0:
		return -1
	var token_text := message.substr(marker + 6).split(";")[0]
	return int(token_text) if token_text.is_valid_int() else -1


func _wait_for_placement(world: Node, placement_id: String,
		expected_position: Vector3) -> bool:
	var deadline := Time.get_ticks_msec() + 15_000
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		var placements := world.get_node_or_null("StreamedPlacementCells")
		var placement := _find_placement_node(placements, placement_id) as Node3D \
			if is_instance_valid(placements) else null
		if is_instance_valid(placement) \
				and placement.global_position.distance_to(expected_position) < 0.05:
			return true
	return false


func _exercise_toolbar_camera_gestures(editor: Node, toolbar: Node, rig: Node, label: String) -> void:
	var top_button := toolbar.get("top_view_button") as BaseButton
	var starting_elevation := float(rig.get("elevation_degrees"))
	if is_instance_valid(top_button):
		await _tap_control(top_button, 310)
		_check(bool(rig.call("is_top_view")) and is_equal_approx(
			float(rig.get("elevation_degrees")), 89.5),
			"%s touch toolbar toggles Top View" % label)
		await _tap_control(top_button, 311)
		_check(not bool(rig.call("is_top_view")) and is_equal_approx(
			float(rig.get("elevation_degrees")), starting_elevation),
			"%s Top View restores the preceding camera tilt" % label)
	else:
		_check(false, "%s toolbar exposes Top View" % label)

	var start_distance := float(rig.get("distance"))
	var start_yaw := float(rig.get("yaw_degrees"))
	var center := root.get_visible_rect().size * 0.5
	_touch(center - Vector2(70.0, 0.0), true, 320)
	_touch(center + Vector2(70.0, 0.0), true, 321)
	_drag(center - Vector2(90.0, 30.0), Vector2(-20.0, -30.0), 320)
	_drag(center + Vector2(180.0, 110.0), Vector2(110.0, 110.0), 321)
	_touch(center - Vector2(90.0, 30.0), false, 320)
	_touch(center + Vector2(180.0, 110.0), false, 321)
	await process_frame
	_check(not is_equal_approx(float(rig.get("distance")), start_distance)
		and not is_equal_approx(float(rig.get("yaw_degrees")), start_yaw),
		"%s raw two-finger touch pans, pinches and twists the editor camera" % label)
	_check(bool(editor.get("is_open")), "%s camera gestures keep Designer active" % label)


func _navigate_to_far_cell(editor: Node, rig: Node, world: Node, streamer: Node,
		runner: Node3D, read_view: Object, runner_position: Vector3, label: String) -> void:
	var center := root.get_visible_rect().size * 0.5
	var pan_steps := 0
	for step in range(6):
		if world.call("cell_for_world_position", rig.get("focus_point")) == FAR_CELL:
			break
		var delta := Vector2(430.0, 430.0)
		if _mobile_menu:
			_touch(center, true, 330 + step)
			_drag(center + delta, delta, 330 + step)
			_touch(center + delta, false, 330 + step)
		else:
			_mouse_drag(MOUSE_BUTTON_MIDDLE, center, center + delta)
		pan_steps += 1
		await process_frame
		await physics_frame
	var focus: Vector3 = world.call("get_streaming_focus")
	var focus_cell: Vector2i = world.call("cell_for_world_position", focus)
	_check(pan_steps > 0 and focus_cell == FAR_CELL,
		"%s viewport gestures pan into signed far cell (-1,-1), focus=%s after %d gestures" % [label, focus_cell, pan_steps])
	if not await _wait_for_loaded_cells(streamer, [FAR_CELL, RUNNER_CELL], 15_000):
		_check(false, "%s waits for the bounded far cell and Chibi support cell" % label)
		return
	_check(bool(world.call("is_streaming_cell_ready", FAR_CELL)),
		"%s camera interest loads far cell (-1,-1) through the shared streamer" % label)
	_check(bool(world.call("is_streaming_cell_ready", RUNNER_CELL)),
		"%s runner support lease keeps cell (0,0) collision ready while camera is away" % label)
	var loaded := _loaded_cells(streamer)
	_check(loaded.size() <= 2 and loaded.has(FAR_CELL) and loaded.has(RUNNER_CELL),
		"%s bounded working set contains only far camera interest plus runner support: %s" % [label, loaded])
	_check(read_view.call("is_grounded") and _runner_position(runner).is_equal_approx(runner_position),
		"%s distant camera interest never teleports or ungrounds Chibi" % label)
	var right_mouse := Vector2(center.x - 150.0, center.y)
	_mouse_drag(MOUSE_BUTTON_RIGHT, right_mouse, right_mouse + Vector2(100.0, -60.0))
	await process_frame
	_check(not bool(rig.call("is_top_view")) and bool(editor.get("is_open")),
		"%s orbit navigation remains available after the long pan" % label)


func _exercise_lighting_preview(world: Node, host: Node, editor: Node, toolbar: Node,
		sky: Node, label: String) -> void:
	# The sky is a local presentation preview. The clock remains the authority and
	# continues to advance while the editor holds a preview near midnight.
	if not is_instance_valid(sky):
		sky = world.get("world_sky") as Node
	var clock := root.get_node_or_null("WorldClock")
	var slider := toolbar.get("lighting_slider") as HSlider
	var playback := toolbar.get("lighting_play_button") as BaseButton
	if not _check(is_instance_valid(clock) and is_instance_valid(slider)
			and is_instance_valid(playback), "%s has live clock and lighting controls" % label):
		return
	var minutes_before := float(clock.get("world_minutes"))
	slider.value = 23.75
	await process_frame
	_check(_hour_distance(float(sky.call("displayed_hour")), 23.75) < 0.02,
		"%s slider previews 23:45 locally while the game clock is unchanged" % label)
	await _save_capture("dusk")
	_check(is_equal_approx(float(clock.get("world_minutes")), minutes_before)
		or float(clock.get("world_minutes")) > minutes_before,
		"%s lighting scrub does not rewind authoritative world minutes" % label)
	# Start just before midnight to exercise wrap without changing the live clock.
	slider.value = 23.995
	playback.set_pressed_no_signal(true)
	playback.toggled.emit(true)
	await create_timer(0.7).timeout
	var preview_hour := float(sky.call("displayed_hour"))
	_check(preview_hour < 1.0,
		"%s playing preview wraps across midnight without changing sky authority" % label)
	playback.set_pressed_no_signal(false)
	playback.toggled.emit(false)
	_check(float(clock.get("world_minutes")) >= minutes_before,
		"%s simulation clock remains monotonic through lighting playback" % label)
	_check(bool(host.call("is_open")) and bool(editor.get("is_open")),
		"%s isolated lighting preview leaves the authored-world session active" % label)


func _verify_runner_input_restored(runner: Node3D, read_view: Object,
		runner_position: Vector3, label: String) -> void:
	Input.action_press(&"move_forward")
	for _frame in range(24):
		await physics_frame
	Input.action_release(&"move_forward")
	_check(_runner_position(runner).distance_to(runner_position) > 0.08,
		"%s movement input works again after Exit Designer" % label)
	_travel_runner(runner, runner_position + Vector3.UP * 1.5)
	var grounded_frames := 0
	for _frame in range(120):
		await physics_frame
		grounded_frames = grounded_frames + 1 if read_view.call("is_grounded") else 0
		if grounded_frames >= 6:
			break
	_check(grounded_frames >= 6, "%s Chibi regains grounded gameplay after movement input" % label)


func _verify_spanning_beam_support_lease(label: String, world: Node, runner: Node3D,
		read_view: Object, host: Node, hud: Node, console_hud: Control,
		registry: Object, streamer: Node) -> void:
	if not _check(not bool(host.call("is_open")),
			"%s closes the first Designer session before the beam support probe" % label):
		return
	var old_load_distance := float(streamer.get("load_distance"))
	var old_unload_distance := float(streamer.get("unload_distance"))
	var temporary_leases: Array[Vector2i] = []
	streamer.set("load_distance", 0.1)
	streamer.set("unload_distance", 0.2)
	if not await _wait_for_loaded_cells(streamer, [RUNNER_CELL], 10_000):
		_check(false, "%s narrows fixture streaming before the spanning-beam probe" % label)
		streamer.set("load_distance", old_load_distance)
		streamer.set("unload_distance", old_unload_distance)
		return
	# Hold both destination chunks while Chibi settles onto the cross-cell beam;
	# the new Designer session must acquire its own lease before these are released.
	for cell: Vector2i in [BEAM_OWNER_CELL, BEAM_OVERHANG_RUNNER_CELL]:
		world.call("retain_streaming_cell", cell)
		temporary_leases.append(cell)
	_travel_runner(runner, Vector3(8.0, 4.0, -2.0))
	if not await _wait_for_runner_grounded(read_view, 120, 6):
		_check(false, "%s settles Chibi on the signed-cell-spanning beam" % label)
		_release_probe_leases(world, temporary_leases)
		streamer.set("load_distance", old_load_distance)
		streamer.set("unload_distance", old_unload_distance)
		return
	var overhang_position: Vector3 = read_view.call("get_world_position")
	_check(world.call("cell_for_world_position", overhang_position) == BEAM_OVERHANG_RUNNER_CELL,
		"%s places grounded Chibi in cell (0,-1) beyond the spanning beam owner" % label)
	_check(_streamed_floor_owner_cell(world, runner, read_view, streamer) == BEAM_OWNER_CELL,
		"%s confirms the actual supporting beam collider belongs to cell (0,0)" % label)
	if not _check(_loaded_cells(streamer) == [BEAM_OVERHANG_RUNNER_CELL, BEAM_OWNER_CELL],
			"%s has only runner and beam-owner chunks before camera navigation: %s" % [label, _loaded_cells(streamer)]):
		_release_probe_leases(world, temporary_leases)
		streamer.set("load_distance", old_load_distance)
		streamer.set("unload_distance", old_unload_distance)
		return
	if _mobile_menu:
		await _submit_designer_by_touch(hud, console_hud, registry, host,
			"%s touch Console opens Designer while Chibi stands on the beam overhang" % label)
	else:
		await _submit_designer_by_keyboard(hud, console_hud, registry, host, true,
			"%s keyboard Console opens Designer while Chibi stands on the beam overhang" % label)
	if not _check(bool(host.call("is_open")),
			"%s opens Designer on the cross-cell runner support" % label):
		_release_probe_leases(world, temporary_leases)
		streamer.set("load_distance", old_load_distance)
		streamer.set("unload_distance", old_unload_distance)
		return
	_release_probe_leases(world, temporary_leases)
	var editor := host.call("get_editor_session") as Node
	var rig := editor.get_node("CameraRig")
	rig.call("set_focus_point", Vector3(-32.0, overhang_position.y, -32.0))
	if await _wait_for_loaded_cells(streamer,
			[FAR_CELL, BEAM_OVERHANG_RUNNER_CELL, BEAM_OWNER_CELL], 15_000):
		_check(bool(world.call("is_streaming_cell_ready", BEAM_OWNER_CELL)),
			"%s Designer lease keeps cross-cell beam collision ready from far camera interest" % label)
		_check(_streamed_floor_owner_cell(world, runner, read_view, streamer) == BEAM_OWNER_CELL,
			"%s retains the same real beam collider while camera interest is far away" % label)
		_check(read_view.call("is_grounded")
			and read_view.call("get_world_position").is_equal_approx(overhang_position),
			"%s keeps grounded Chibi at the beam overhang without teleporting it" % label)
	else:
		_check(false, "%s camera interest and both distinct runner-support cells become ready" % label)
	var loaded := _loaded_cells(streamer)
	_check(loaded.size() == 3 and loaded.has(FAR_CELL)
		and loaded.has(BEAM_OVERHANG_RUNNER_CELL) and loaded.has(BEAM_OWNER_CELL),
		"%s bounds streaming to far camera, runner and distinct beam-owner cells: %s" % [label, loaded])
	var toolbar := editor.get("toolbar") as Node
	var exit_button := toolbar.get("exit_button") as BaseButton
	await _tap_control(exit_button, 411)
	await process_frame
	await process_frame
	_check(not bool(host.call("is_open")),
		"%s closes the beam-owner Designer support lease" % label)
	var runner_after_close: Vector3 = read_view.call("get_world_position")
	_check(world.call("get_streaming_focus").is_equal_approx(runner_after_close)
		and world.call("cell_for_world_position", runner_after_close) == BEAM_OVERHANG_RUNNER_CELL,
		"%s restores runner-centered stream interest in the beam overhang cell" % label)
	if await _wait_for_loaded_cells(streamer, [BEAM_OVERHANG_RUNNER_CELL], 15_000):
		_check(not bool(world.call("is_streaming_cell_ready", BEAM_OWNER_CELL)),
			"%s retires the distinct beam-owner chunk after Designer closes" % label)
	else:
		_check(false, "%s releases camera and beam-owner cells on close" % label)
	_release_probe_leases(world, temporary_leases)
	streamer.set("load_distance", old_load_distance)
	streamer.set("unload_distance", old_unload_distance)
	await _wait_for_runner_grounded(read_view, 120, 6)


func _run_disposable_writable_copy() -> bool:
	var fixture := BUNDLED_FIXTURE if FileAccess.file_exists(BUNDLED_FIXTURE.path_join("world.json")) else SOURCE_FIXTURE
	var source_hashes_before := _fixture_hashes(fixture)
	if not _check(not source_hashes_before.is_empty(),
			"capture the curated/source fixture manifest and chunk bytes before authoring"):
		return false
	var parsed_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(fixture.path_join("world.json")))
	if not _check(parsed_manifest is Dictionary, "read the source fixture for a disposable writable copy"):
		return false
	var manifest: Dictionary = parsed_manifest
	var temp_root := "user://authored_worlds/phase163_writable_input_%d" % OS.get_process_id()
	if not _copy_world(fixture, temp_root, manifest):
		_check(false, "copy the fixture into an isolated input before creating its writable revision")
		return false
	var input_hashes_before := _fixture_hashes(temp_root)
	var source_result := Loader.prepare_local(temp_root)
	if not _check(source_result.ok,
			"the shared loader validates the disposable seed input: %s" % source_result.detail):
		return false
	var seed_manifest: Dictionary = source_result.data.manifest.duplicate(true)
	for reserved: String in ["level_id", "revision_id", "parent_revision_id", "chunks"]:
		seed_manifest.erase(reserved)
	_seed_creation_allowed = true
	var seed_store = Loader.local_revision_store(Callable(self, "_authorize_disposable_seed"))
	var created = seed_store.create_local(seed_manifest, source_result.data.chunks)
	_seed_creation_allowed = false
	if not _check(created.ok, "the #162 store creates a disposable UUID seed: %s" % created.detail):
		return false
	_writable_level_id = str(created.head.level_id)
	_check(created.head.kind == &"seed" and created.head.generation == 0
		and _writable_level_id != LEVEL_ID
		and created.details.data.chunks.size() == FIXTURE_CELLS.size(),
		"the writable copy has its own seed identity and all four signed fixture cells")
	var opened := Loader.prepare_local_revision(_writable_level_id, created.head)
	if not _check(opened.ok and opened.data.revision_source_kind == &"working",
			"the shared loader reopens the created working head: %s" % opened.detail):
		return false
	var staged := await Loader.stage(opened.data, self)
	if not _check(staged.ok, "the shared loader stages the writable revision: %s" % staged.detail):
		return false
	if not _check(Loader.activate(staged.data, self) == OK,
			"the shared entry activates the disposable writable copy"):
		return false
	if not await _wait_for_authored_world("disposable writable revision"):
		return false
	_check(_fixture_hashes(fixture) == source_hashes_before,
		"creating and opening the writable copy leaves curated/source bytes unchanged")
	_check(_fixture_hashes(temp_root) == input_hashes_before,
		"the raw disposable input remains unchanged beside its revision-store copy")
	return await _exercise_writable_editor_session(source_hashes_before, fixture,
		temp_root, input_hashes_before, created.head)


func _exercise_writable_editor_session(source_hashes_before: Dictionary,
		fixture: String, temp_root: String, input_hashes_before: Dictionary,
		seed_head: RefCounted) -> bool:
	var world := current_scene
	var runner := world.get("runner") as Node3D
	var streamer := world.get("streamer") as Node
	var host := world.get_node_or_null("WorldDesignerHost")
	var hud := _hud_for_runner(runner) if is_instance_valid(runner) else null
	var console_hud := hud.get_node_or_null("HUDRoot/GameConsoleHUD") as Control if is_instance_valid(hud) else null
	var console_session := hud.get_node_or_null("GameConsoleSession") if is_instance_valid(hud) else null
	var registry: Object = console_session.get("registry") if is_instance_valid(console_session) else null
	if not _check(is_instance_valid(runner) and is_instance_valid(streamer)
			and is_instance_valid(host) and is_instance_valid(hud)
			and is_instance_valid(console_hud) and is_instance_valid(registry),
			"the writable revision composes the real runner, streamer, HUD and Designer host"):
		return false
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	if not _check(is_instance_valid(policy) and bool(policy.call("is_developer_mode_enabled")),
			"developer opt-in from the first fixture flow authorizes this disposable working copy"):
		return false
	var initial_context: Dictionary = world.call("authoring_context")
	var edits: Object = initial_context.get("edits") as Object
	var service: Object = initial_context.get("authoring_service") as Object
	if not _check(initial_context.get("source_kind") == &"working"
			and bool(initial_context.get("can_edit", false))
			and is_instance_valid(edits) and is_instance_valid(service),
			"the active local working head has #162 authority and a persistent save service"):
		return false
	var authoring_before: Dictionary = edits.call("snapshot")
	if _capture_dir != "" and DisplayServer.get_name() != "headless":
		var designer_before := await _submit_game_console_command(hud, console_hud, registry,
			"/designer", "the gameplay UI opens Designer for before views")
		if _check(designer_before.succeeded and bool(host.call("is_open")),
				"the authoring baseline opens in the regular Designer shell"):
			var before_editor := host.call("get_editor_session") as Node
			await _capture_authoring_review_views(before_editor, "authoring_before")
			await _tap_control(before_editor.get("toolbar").get("exit_button") as BaseButton, 601)
		_check(edits.call("snapshot") == authoring_before,
			"capturing authoring before views leaves the workspace unchanged")
	var old_load_distance := float(streamer.get("load_distance"))
	var old_unload_distance := float(streamer.get("unload_distance"))
	streamer.set("load_distance", 8.0)
	streamer.set("unload_distance", 16.0)
	if not await _wait_for_loaded_cells(streamer, [RUNNER_CELL], 10_000):
		_check(false, "writable fixture starts from only Chibi's cell for the pending preview probe")
		return false
	var edit_results: Array[WorldDesignerEditResult] = []
	var edit_result_callback := func(result: WorldDesignerEditResult) -> void:
		edit_results.append(result)
	host.connect("edit_result", edit_result_callback)
	var catalog_result := await _submit_game_console_command(hud, console_hud, registry,
		"/author catalog creek", "the gameplay UI submits a bounded trusted catalog query")
	_check(catalog_result.succeeded
		and catalog_result.message.contains(AUTHORING_PLACEMENT_ASSET_ID),
		"the catalog query returns the trusted creek skimmer asset ID")
	var position_result := await _submit_game_console_command(hud, console_hud, registry,
		"/author position -1 2", "the gameplay UI resolves signed world coordinates")
	_check(position_result.succeeded and position_result.message.contains("cell (-1, 0)"),
		"the coordinate query maps negative X to signed cell (-1,0)")
	var cell_result := await _submit_game_console_command(hud, console_hud, registry,
		"/author cell -1 0", "the gameplay UI inspects a signed authored cell")
	_check(cell_result.succeeded and cell_result.message.contains("589d921e-5bc1-422c-8d69-000000000002"),
		"the bounded cell query returns the existing placement ID")
	var placement_dry_run := await _submit_game_console_command(hud, console_hud, registry,
		"/author dry-run place %s 20 0.5 20" % AUTHORING_PLACEMENT_ASSET_ID,
		"the gameplay UI prepares a typed placement dry run")
	var placement_token := _authoring_preview_token(placement_dry_run.message)
	_check(placement_dry_run.succeeded and placement_token >= 0
		and placement_dry_run.message.contains("footprint=")
		and placement_dry_run.message.contains("bounds_xz=(19.")
		and placement_dry_run.message.contains(", 19.")
		and placement_dry_run.message.contains(", 20.")
		and placement_dry_run.message.contains("writes cells")
		and edits.call("snapshot") == authoring_before,
		"placement dry run reports its footprint without changing authored data")
	var designer_while_pending := await _submit_game_console_command(hud, console_hud, registry,
		"/designer", "the gameplay UI checks Designer entry while an AI preview is pending")
	_check(not designer_while_pending.succeeded and not bool(host.call("is_open"))
		and designer_while_pending.message.contains("pending /author preview"),
		"Designer waits for explicit Apply or Cancel before opening")
	var wrong_token_result := await _submit_game_console_command(hud, console_hud, registry,
		"/author apply %d" % (placement_token + 1),
		"the gameplay UI submits a mismatched authoring token")
	_check(not wrong_token_result.succeeded
		and (wrong_token_result.message.contains("stale")
			or wrong_token_result.message.contains("active"))
		and edits.call("snapshot") == authoring_before,
		"a stale or mismatched token cannot alter the current workspace")
	var placement_apply := await _submit_game_console_command(hud, console_hud, registry,
		"/author apply %d" % placement_token,
		"the gameplay UI explicitly applies the prepared placement")
	var authored_placement_id := ""
	var placement_marker := placement_apply.message.find("Placement ID ")
	if placement_marker >= 0:
		authored_placement_id = placement_apply.message.substr(placement_marker + 13).split(" ")[0].trim_suffix(".")
	var placed_snapshot: Dictionary = edits.call("snapshot")
	_check(placement_apply.succeeded and Format.is_canonical_uuid(authored_placement_id)
		and _count_placement(placed_snapshot.chunks, authored_placement_id) == 1
		and _placement_cell(placed_snapshot.chunks, authored_placement_id) == RUNNER_CELL,
		"typed Apply creates exactly one stable placement ID in cell (0,0)")
	_check(await _wait_for_placement(world, authored_placement_id, AUTHORING_PLACEMENT_POSITION),
		"the placement adapter publishes the AI-created asset at its requested position")
	var reused_token_result := await _submit_game_console_command(hud, console_hud, registry,
		"/author apply %d" % placement_token,
		"the gameplay UI rejects reuse of a completed authoring token")
	_check(not reused_token_result.succeeded
		and (reused_token_result.message.contains("stale")
			or reused_token_result.message.contains("active"))
		and edits.call("snapshot") == placed_snapshot,
		"a completed preview token cannot be reused")
	var eligibility_dry_run := await _submit_game_console_command(hud, console_hud, registry,
		"/author dry-run terrain raise 24 24 2 0.5",
		"the gameplay UI prepares a preview for the eligibility-loss check")
	var eligibility_token := _authoring_preview_token(eligibility_dry_run.message)
	var pending_port := host.call("get_edit_port") as WorldDesignerEditPort
	var previews_while_pending: Dictionary = edits.get("_previews")
	_check(eligibility_dry_run.succeeded and eligibility_token >= 0
		and previews_while_pending.has(eligibility_token)
		and host.get("_console_preview_token") == eligibility_token,
		"the prepared token owns one staged typed preview before permission changes")
	policy.set("developer_mode_enabled_state", false)
	var permission_loss_deadline := Time.get_ticks_msec() + 5_000
	while Time.get_ticks_msec() < permission_loss_deadline \
			and int(host.get("_console_preview_token")) >= 0:
		await process_frame
	var remaining_preview_authorities: Dictionary = pending_port.get("_preview_authorities")
	var remaining_workspace_previews: Dictionary = edits.get("_previews")
	_check(int(host.get("_console_preview_token")) < 0
		and remaining_preview_authorities.is_empty()
		and remaining_workspace_previews.is_empty()
		and edits.call("snapshot") == placed_snapshot,
		"losing developer eligibility cancels the staged token and releases preview resources")
	policy.set("developer_mode_enabled_state", true)
	var revoked_token_result := await _submit_game_console_command(hud, console_hud, registry,
		"/author apply %d" % eligibility_token,
		"the gameplay UI checks the token after developer eligibility returns")
	_check(not revoked_token_result.succeeded
		and (revoked_token_result.message.contains("stale")
			or revoked_token_result.message.contains("active"))
		and edits.call("snapshot") == placed_snapshot,
		"the revoked preview stays stale and does not alter authored data")
	var recovered_designer := await _submit_game_console_command(hud, console_hud, registry,
		"/designer", "the gameplay UI retries Designer after eligibility returns")
	_check(recovered_designer.succeeded and bool(host.call("is_open")),
		"Designer access resumes once developer eligibility returns and the token is cleared")
	var recovered_editor := host.call("get_editor_session") as Node
	await _tap_control(recovered_editor.get("toolbar").get("exit_button") as BaseButton, 519)
	if _mobile_menu:
		await _submit_designer_by_touch(hud, console_hud, registry, host,
			"writable fixture touch Console enters through the live HUD")
	else:
		await _submit_designer_by_keyboard(hud, console_hud, registry, host, true,
			"writable fixture keyboard Console enters through the live HUD")
	if not _check(bool(host.call("is_open")) and not bool(host.call("is_read_only")),
			"the real Designer host exposes a writable working revision"):
		streamer.set("load_distance", old_load_distance)
		streamer.set("unload_distance", old_unload_distance)
		return false
	var editor := host.call("get_editor_session") as Node
	var port := host.call("get_edit_port") as WorldDesignerEditPort
	var authority := host.call("get_authority_context") as RefCounted
	var toolbar := editor.get("toolbar") as Node
	if not _check(is_instance_valid(editor) and is_instance_valid(port)
			and is_instance_valid(authority) and is_instance_valid(toolbar),
			"the game adapter supplies its live edit port, opaque authority and shell toolbar"):
		return false
	var hand_edit_tool := FixtureMoveTool.new()
	hand_edit_tool.configure_move(StringName(authored_placement_id), HAND_EDITED_PLACEMENT_POSITION)
	if not _check(editor.call("set_active_tool", hand_edit_tool),
			"Designer accepts a hand edit of the AI-created stable placement"):
		return false
	hand_edit_tool.request_move_preview()
	if not await _wait_for_toolbar_status(toolbar, "Preview ready.", 15_000):
		_check(false, "the manual placement move prepares through the Designer port")
		return false
	_check(edits.call("snapshot") == placed_snapshot,
		"the hand-edit preview stays transient until the Designer requests Apply")
	var hand_edit_result_start := edit_results.size()
	hand_edit_tool.request_apply()
	if not await _wait_for_edit_result_count(edit_results, hand_edit_result_start + 1, 15_000):
		_check(false, "the real host returns the Designer hand-edit receipt")
		return false
	var hand_edit_result: WorldDesignerEditResult = edit_results.back()
	var hand_edited_snapshot: Dictionary = edits.call("snapshot")
	_check(hand_edit_result.succeeded and hand_edit_result.receipt_id >= 0
		and _count_placement(hand_edited_snapshot.chunks, authored_placement_id) == 1
		and hand_edited_snapshot != placed_snapshot,
		"Designer commits a typed hand edit without replacing the AI placement ID")
	_check(await _wait_for_placement(world, authored_placement_id, HAND_EDITED_PLACEMENT_POSITION),
		"the streamed AI-created placement follows its hand-edited position")
	var seed_snapshot: Dictionary = edits.call("snapshot")
	var seed_stamp: Variant = port.workspace_stamp()
	var seed_current_head: RefCounted = service.call("current_head")
	var seed_dirty_cells: Array = edits.call("dirty_cells")
	_check(seed_current_head.get("revision_id") == seed_head.get("revision_id")
		and seed_snapshot.manifest.get("revision_id") == seed_head.get("revision_id"),
		"the hand edit remains on the exact #162 working revision and workspace stamp")

	var cancelled_tool := FixtureMoveTool.new()
	cancelled_tool.configure_move(StringName(BEAM_ID), BEAM_SEAM_POSITION)
	if not _check(editor.call("set_active_tool", cancelled_tool),
			"the writable editor accepts an injected test-only seam-move tool"):
		return false
	_check(not bool(world.call("is_streaming_cell_ready", Vector2i(-1, 0))),
		"small test radii leave the seam destination pending before its preview")
	cancelled_tool.request_move_preview()
	var preview_pending := cancelled_tool.has_preview()
	var dest_not_ready := not bool(world.call("is_streaming_cell_ready", Vector2i(-1, 0)))
	_check(preview_pending and dest_not_ready,
		"typed seam move enters async preparation while the signed destination chunk is pending")
	var gesture_center := root.get_visible_rect().size * 0.5
	_touch(gesture_center, true, 510)
	_touch(gesture_center + Vector2(96.0, 0.0), true, 511)
	_check(cancelled_tool.cancel_reasons.has(&"multitouch") and not cancelled_tool.has_preview(),
		"a true second screen contact cancels the pending tool preview before any Apply")
	_touch(gesture_center, false, 510)
	_touch(gesture_center + Vector2(96.0, 0.0), false, 511)
	_check(cancelled_tool.apply_requests == 0,
		"multitouch cancellation sends no Apply operation")
	var seam_destination := Vector2i(-1, 0)
	if not await _wait_for_streaming_cell_ready(world, seam_destination, 15_000):
		_check(false, "cancelled preparation reaches its held signed destination so cleanup can finish")
		return false
	if await _wait_for_loaded_cells(streamer, [RUNNER_CELL], 15_000):
		_check(edits.call("snapshot") == seed_snapshot
			and service.call("current_head").same_stamp(seed_current_head)
			and edits.call("dirty_cells") == seed_dirty_cells,
			"cancelled pending preview releases its held cell without adding dirty cells or changing the revision head")
	else:
		_check(false, "cancelled preview releases its destination readiness lease after prepare unwinds")
	if not _check(_workspace_stamps_equal(port.workspace_stamp(), seed_stamp),
			"multitouch cancellation preserves the exact workspace stamp"):
		return false

	var permission_tool := FixtureMoveTool.new()
	permission_tool.configure_move(StringName(BEAM_ID), BEAM_SEAM_POSITION)
	_check(editor.call("set_active_tool", permission_tool),
		"the test tool can be rearmed after its cancelled gesture")
	permission_tool.request_move_preview()
	if not await _wait_for_toolbar_status(toolbar, "Preview ready.", 15_000):
		var toolbar_status := "<missing>"
		var status_value: Variant = toolbar.get("status_label")
		if status_value is Label:
			toolbar_status = (status_value as Label).text
		var latest_result := "none"
		if not edit_results.is_empty():
			var last_result: WorldDesignerEditResult = edit_results.back()
			latest_result = "%s: %s" % [last_result.code, last_result.message]
		_check(false, "the second seam preview becomes ready before its permission recheck (toolbar='%s', latest edit='%s')" % [toolbar_status, latest_result])
		return false
	var permission_result_start := edit_results.size()
	policy.set("developer_mode_enabled_state", false)
	permission_tool.request_apply()
	if not await _wait_for_edit_result_count(edit_results, permission_result_start + 1, 5_000):
		_check(false, "Apply rechecks the revoked developer permission through the real host")
		return false
	var permission_result: WorldDesignerEditResult = edit_results.back()
	_check(not permission_result.succeeded and permission_result.code == &"denied"
		and edits.call("snapshot") == seed_snapshot
		and service.call("current_head").same_stamp(seed_current_head),
		"live permission recheck denies Apply without a commit, dirty cell or new head")
	for _frame in range(12):
		if not bool(host.call("is_open")):
			break
		await process_frame
	_check(not bool(host.call("is_open")),
		"revoked developer access closes the active Designer shell")
	policy.set("developer_mode_enabled_state", true)
	if not _check(bool(policy.call("is_developer_mode_enabled")),
			"the test restores the deliberate app-session developer opt-in"):
		return false
	if _mobile_menu:
		await _submit_designer_by_touch(hud, console_hud, registry, host,
			"touch Console reopens Designer after the permission recheck")
	else:
		await _submit_designer_by_keyboard(hud, console_hud, registry, host, true,
			"keyboard Console reopens Designer after the permission recheck")
	if not _check(bool(host.call("is_open")) and not bool(host.call("is_read_only")),
			"the same local working revision regains write access after policy restoration"):
		return false
	editor = host.call("get_editor_session") as Node
	port = host.call("get_edit_port") as WorldDesignerEditPort
	authority = host.call("get_authority_context") as RefCounted
	toolbar = editor.get("toolbar") as Node
	var camera_rig := editor.get_node("CameraRig")
	camera_rig.call("set_focus_point", Vector3(-32.0, _runner_position(runner).y, 32.0))
	if not await _wait_for_loaded_cells(streamer, [Vector2i(-1, 0), RUNNER_CELL], 15_000):
		_check(false, "the editor camera streams the signed destination beside Chibi's support cell")
		return false
	var move_tool := FixtureMoveTool.new()
	move_tool.configure_move(StringName(BEAM_ID), BEAM_SEAM_POSITION)
	if not _check(editor.call("set_active_tool", move_tool),
			"the writable host installs its test-only signed seam move tool"):
		return false
	move_tool.request_move_preview()
	if not await _wait_for_toolbar_status(toolbar, "Preview ready.", 15_000):
		_check(false, "the signed seam move preview is ready before Apply")
		return false
	_check(edits.call("snapshot") == seed_snapshot,
		"a ready preview remains transient until the injected tool requests Apply")
	var commit_result_start := edit_results.size()
	move_tool.request_apply()
	if not await _wait_for_edit_result_count(edit_results, commit_result_start + 1, 15_000):
		_check(false, "the host returns a commit receipt for the signed seam move")
		return false
	var commit_result: WorldDesignerEditResult = edit_results.back()
	var committed_snapshot: Dictionary = edits.call("snapshot")
	if not _check(commit_result.succeeded and commit_result.receipt_id >= 0
			and committed_snapshot != seed_snapshot
			and not edits.call("dirty_cells").is_empty(),
			"the host commits the signed seam transaction and records its undo receipt"):
		return false
	_check(_placement_cell(committed_snapshot.chunks, BEAM_ID) == Vector2i(-1, 0)
		and _count_placement(committed_snapshot.chunks, BEAM_ID) == 1,
		"signed seam commit transfers the stable beam UUID into exactly cell (-1,0)")
	_check(await _wait_for_fixture_beam(world, BEAM_SEAM_POSITION),
		"the production adapter publishes the moved beam and active collision")
	var undo_button := toolbar.get("undo_button") as BaseButton
	if not _check(is_instance_valid(undo_button) and not undo_button.disabled,
			"the committed receipt enables the shell's Undo command"):
		return false
	var undo_result_start := edit_results.size()
	await _tap_control(undo_button, 512)
	if not await _wait_for_edit_result_count(edit_results, undo_result_start + 1, 15_000):
		_check(false, "Undo returns an inverse receipt")
		return false
	var undo_result: WorldDesignerEditResult = edit_results.back()
	_check(undo_result.succeeded and undo_result.receipt_id >= 0
		and undo_result.receipt_id != commit_result.receipt_id
		and edits.call("snapshot") == seed_snapshot,
		"Undo applies a distinct inverse receipt and restores the seed payload")
	_check(await _wait_for_fixture_beam(world, BEAM_SOURCE_POSITION),
		"Undo restores the source beam transform and collision")
	var redo_button := toolbar.get("redo_button") as BaseButton
	if not _check(is_instance_valid(redo_button) and not redo_button.disabled,
			"the inverse receipt enables the shell's Redo command"):
		return false
	var redo_result_start := edit_results.size()
	await _tap_control(redo_button, 513)
	if not await _wait_for_edit_result_count(edit_results, redo_result_start + 1, 15_000):
		_check(false, "Redo returns an inverse-of-inverse receipt")
		return false
	var redo_result: WorldDesignerEditResult = edit_results.back()
	_check(redo_result.succeeded and redo_result.receipt_id >= 0
		and redo_result.receipt_id != undo_result.receipt_id
		and edits.call("snapshot") == committed_snapshot,
		"Redo applies a distinct inverse receipt and restores the committed seam payload")
	_check(await _wait_for_fixture_beam(world, BEAM_SEAM_POSITION),
		"Redo restores the destination transform and collision")
	await _tap_control(toolbar.get("exit_button") as BaseButton, 516)
	_check(not bool(host.call("is_open")),
		"closing Designer restores the gameplay console for the next AI patch")
	var terrain_before: Dictionary = edits.call("snapshot")
	var terrain_dry_run := await _submit_game_console_command(hud, console_hud, registry,
		"/author dry-run terrain raise 40 40 3 0.75",
		"the gameplay UI prepares a bounded typed terrain stroke")
	var terrain_token := _authoring_preview_token(terrain_dry_run.message)
	_check(terrain_dry_run.succeeded and terrain_token >= 0
		and terrain_dry_run.message.contains("candidate cells=")
		and terrain_dry_run.message.contains("writes cells")
		and edits.call("snapshot") == terrain_before,
		"terrain dry run reports brush and write cells without changing terrain")
	var terrain_apply := await _submit_game_console_command(hud, console_hud, registry,
		"/author apply %d" % terrain_token,
		"the gameplay UI explicitly applies the terrain patch")
	var terrain_after: Dictionary = edits.call("snapshot")
	_check(terrain_apply.succeeded and terrain_after != terrain_before
		and _height_samples_changed(terrain_before, terrain_after, RUNNER_CELL),
		"typed terrain Apply changes only the current local workspace payload")
	_check(_count_placement(terrain_after.chunks, authored_placement_id) == 1
		and await _wait_for_placement(world, authored_placement_id, HAND_EDITED_PLACEMENT_POSITION),
		"the later AI terrain patch preserves the hand-edited placement ID and position")
	var terrain_history_open := await _submit_game_console_command(hud, console_hud, registry,
		"/designer", "the gameplay UI reopens Designer to verify terrain history")
	_check(terrain_history_open.succeeded and bool(host.call("is_open")),
		"Designer reopens with the terrain command receipt in shared history")
	editor = host.call("get_editor_session") as Node
	toolbar = editor.get("toolbar") as Node
	undo_button = toolbar.get("undo_button") as BaseButton
	_check(is_instance_valid(undo_button) and not undo_button.disabled,
		"the explicit terrain command receipt enables Designer Undo")
	var terrain_undo_start := edit_results.size()
	await _tap_control(undo_button, 517)
	if not await _wait_for_edit_result_count(edit_results, terrain_undo_start + 1, 15_000):
		_check(false, "Designer Undo handles the terrain command receipt")
		return false
	var terrain_undo_result: WorldDesignerEditResult = edit_results.back()
	_check(terrain_undo_result.succeeded and edits.call("snapshot") == terrain_before,
		"Designer Undo rolls back the typed terrain patch while retaining prior hand edits")
	var terrain_redo_button := toolbar.get("redo_button") as BaseButton
	_check(is_instance_valid(terrain_redo_button) and not terrain_redo_button.disabled,
		"the terrain inverse receipt enables Designer Redo")
	var terrain_redo_start := edit_results.size()
	await _tap_control(terrain_redo_button, 518)
	if not await _wait_for_edit_result_count(edit_results, terrain_redo_start + 1, 15_000):
		_check(false, "Designer Redo restores the AI terrain patch")
		return false
	var terrain_redo_result: WorldDesignerEditResult = edit_results.back()
	_check(terrain_redo_result.succeeded and edits.call("snapshot") == terrain_after,
		"Designer Redo restores the terrain patch through the shared history service")
	_check(await _wait_for_placement(world, authored_placement_id, HAND_EDITED_PLACEMENT_POSITION),
		"terrain undo and redo preserve the hand-edited placement transform")

	var pre_save_head: RefCounted = service.call("current_head")
	var named_outcome = service.call("save_named", "Designer Fixture Seam")
	var named_head: RefCounted = named_outcome.get("head") as RefCounted
	if not _check(bool(named_outcome.get("ok")) and is_instance_valid(named_head)
			and named_head.get("kind") == &"named"
			and int(named_head.get("generation")) > int(pre_save_head.get("generation")),
			"the real authoring service publishes a named revision after Redo"):
		return false
	var named_store_result: Object = named_outcome.get("store_result") as Object
	var named_store_details: Dictionary = named_store_result.get("details") if is_instance_valid(named_store_result) else {}
	var written_cells: Array = named_store_details.get("written_cells", [])
	_check(written_cells.has(Vector2i(-1, 0)) and written_cells.has(Vector2i(0, 0)),
		"the named generation writes both changed signed seam owner payloads")
	var inspect_store = Loader.local_revision_store()
	var inspected = inspect_store.inspect_local(_writable_level_id)
	_check(inspected.ok and inspected.head.same_stamp(named_head),
		"the shared store reads back the named working head and receipt chain")
	var reopened := Loader.prepare_local_revision(_writable_level_id, named_head, named_head.get("revision_id"))
	if not _check(reopened.ok and reopened.data.revision_source_kind == &"named"
			and reopened.data.manifest.revision_id == named_head.get("revision_id"),
			"the shared loader resolves the exact named revision ID: %s" % reopened.detail):
		return false
	var reopened_terrain_chunk: Dictionary = reopened.data.chunks.get(RUNNER_CELL, {})
	var saved_terrain_chunk: Dictionary = terrain_after.chunks.get(RUNNER_CELL, {})
	_check(reopened.ok and reopened_terrain_chunk.get("height_samples_m", [])
		== saved_terrain_chunk.get("height_samples_m", []),
		"the exact named revision retains the AI-authored terrain samples")
	if host.is_connected("edit_result", edit_result_callback):
		host.disconnect("edit_result", edit_result_callback)
	var exit_button := toolbar.get("exit_button") as BaseButton
	await _tap_control(exit_button, 514)
	await process_frame
	var reopened_stage := await Loader.stage(reopened.data, self)
	if not _check(reopened_stage.ok, "the shared loader stages the saved named revision: %s" % reopened_stage.detail):
		return false
	if not _check(Loader.activate(reopened_stage.data, self) == OK,
			"the shared entry reopens the saved named revision"):
		return false
	if not await _wait_for_authored_world("reopened named writable copy"):
		return false
	var reopened_world := current_scene
	var reopened_context: Dictionary = reopened_world.call("authoring_context")
	var reopened_head = reopened_context.get("revision_head")
	_check(reopened_context.get("source_kind") == &"named"
		and reopened_context.get("authoring_service") == null
		and not bool(reopened_context.get("can_edit", true))
		and reopened_head != null and reopened_head.revision_id == named_head.get("revision_id"),
		"loader reopens the exact saved revision as a read-only named source")
	_check(await _wait_for_fixture_beam(reopened_world, BEAM_SEAM_POSITION),
		"reopened revision restores the committed beam transform and collision")
	_check(await _wait_for_placement(reopened_world, authored_placement_id,
		HAND_EDITED_PLACEMENT_POSITION),
		"reopened named revision retains the stable hand-edited placement ID and position")
	var reopened_host := reopened_world.get_node_or_null("WorldDesignerHost")
	var reopened_runner := reopened_world.get("runner") as Node3D
	var reopened_hud := _hud_for_runner(reopened_runner)
	var reopened_console := reopened_hud.get_node("HUDRoot/GameConsoleHUD") as Control
	var reopened_console_session := reopened_hud.get_node("GameConsoleSession")
	var reopened_registry: Object = reopened_console_session.get("registry")
	if _mobile_menu:
		await _submit_designer_by_touch(reopened_hud, reopened_console, reopened_registry,
			reopened_host, "touch Console opens the saved named source for read-only verification")
	else:
		await _submit_designer_by_keyboard(reopened_hud, reopened_console, reopened_registry,
			reopened_host, true, "keyboard Console opens the saved named source for read-only verification")
	_check(bool(reopened_host.call("is_open")) and bool(reopened_host.call("is_read_only")),
		"the exact named revision reopens in a read-only Designer session")
	if bool(reopened_host.call("is_open")):
		var reopened_editor := reopened_host.call("get_editor_session") as Node
		if _capture_dir != "" and DisplayServer.get_name() != "headless":
			await _capture_authoring_review_views(reopened_editor, "authoring_after_reopen")
		await _tap_control(reopened_editor.get("toolbar").get("exit_button") as BaseButton, 515)
	var read_only_edits: Object = reopened_context.get("edits") as Object
	var read_only_snapshot: Dictionary = read_only_edits.call("snapshot") if is_instance_valid(read_only_edits) else {}
	var read_only_cell := await _submit_game_console_command(reopened_hud,
		reopened_console, reopened_registry, "/author cell 0 0",
		"the gameplay UI reads coordinates from the reopened named source")
	_check(read_only_cell.succeeded
		and read_only_cell.message.contains(authored_placement_id),
		"read-only named sources keep bounded placement queries available (%s)" % read_only_cell.message)
	var read_only_denial := await _submit_game_console_command(reopened_hud, reopened_console,
		reopened_registry, "/author dry-run place %s 28 0.5 28" % AUTHORING_PLACEMENT_ASSET_ID,
		"the gameplay UI attempts a write in the reopened named source")
	_check(not read_only_denial.succeeded
		and read_only_denial.message.contains("local working revision")
		and (not is_instance_valid(read_only_edits)
			or read_only_edits.call("snapshot") == read_only_snapshot),
		"named source permissions reject AI writes without changing saved content")
	var source_hashes_after := _fixture_hashes(fixture)
	var input_hashes_after := _fixture_hashes(temp_root)
	_check(source_hashes_after == source_hashes_before,
		"signed edits and named save leave curated/source manifest and chunks byte-identical")
	_check(input_hashes_after == input_hashes_before,
		"signed edits and named save never mutate the disposable raw input copy")
	return _failed == 0


func _wait_for_runner_grounded(read_view: Object, max_frames: int, stable_frames_required: int) -> bool:
	var grounded_frames := 0
	for _frame in range(max_frames):
		await physics_frame
		grounded_frames = grounded_frames + 1 if read_view.call("is_grounded") else 0
		if grounded_frames >= stable_frames_required:
			return true
	return false


func _wait_for_toolbar_status(toolbar: Node, expected: String, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		var status := toolbar.get("status_label") as Label
		if is_instance_valid(status) and status.text == expected:
			return true
		await process_frame
	return false


func _wait_for_edit_result_count(results: Array[WorldDesignerEditResult],
		expected_count: int, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if results.size() >= expected_count:
			return true
		await process_frame
	return results.size() >= expected_count


func _wait_for_fixture_beam(world: Node, expected_position: Vector3) -> bool:
	var deadline := Time.get_ticks_msec() + 15_000
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		var placements := world.get_node_or_null("StreamedPlacementCells")
		var beam := _find_placement_node(placements, BEAM_ID) as Node3D if is_instance_valid(placements) else null
		if is_instance_valid(beam) and beam.global_position.distance_to(expected_position) < 0.05 \
				and _has_enabled_collision(beam):
			return true
	return false


func _find_placement_node(node: Node, placement_id: String) -> Node:
	if not is_instance_valid(node):
		return null
	if str(node.get_meta("placement_id", "")) == placement_id:
		return node
	for child: Node in node.get_children():
		var found := _find_placement_node(child, placement_id)
		if found != null:
			return found
	return null


func _has_enabled_collision(node: Node) -> bool:
	if node is CollisionShape3D and (node as CollisionShape3D).shape != null \
			and not (node as CollisionShape3D).disabled:
		return true
	for child: Node in node.get_children():
		if _has_enabled_collision(child):
			return true
	return false


func _fixture_hashes(fixture_root: String) -> Dictionary:
	var hashes: Dictionary = {}
	var manifest_path := fixture_root.path_join("world.json")
	if not FileAccess.file_exists(manifest_path):
		return hashes
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not parsed is Dictionary:
		return hashes
	hashes["world.json"] = FileAccess.get_sha256(manifest_path)
	for chunk_ref: Dictionary in parsed.get("chunks", []):
		var relative := str(chunk_ref.get("file", ""))
		var path := fixture_root.path_join(relative)
		if relative.is_empty() or not FileAccess.file_exists(path):
			return {}
		hashes[relative] = FileAccess.get_sha256(path)
	return hashes


func _authorize_disposable_seed(operation: StringName, _level_id: String) -> bool:
	return _seed_creation_allowed and operation == &"create"


func _workspace_stamps_equal(left_value: Variant, right_value: Variant) -> bool:
	if not left_value is Object or not right_value is Object:
		return false
	var left := left_value as Object
	var right := right_value as Object
	for property_name: StringName in [&"world_id", &"workspace_epoch", &"base_revision_id", &"sequence"]:
		if left.get(property_name) != right.get(property_name):
			return false
	return true


func _count_placement(chunks: Dictionary, placement_id: String) -> int:
	var count := 0
	for chunk_value: Variant in chunks.values():
		if not chunk_value is Dictionary:
			continue
		for placement: Dictionary in chunk_value.get("placements", []):
			if str(placement.get("placement_id", "")) == placement_id:
				count += 1
	return count


func _placement_cell(chunks: Dictionary, placement_id: String) -> Vector2i:
	for cell_value: Variant in chunks.keys():
		if not cell_value is Vector2i:
			continue
		var chunk: Dictionary = chunks[cell_value]
		for placement: Dictionary in chunk.get("placements", []):
			if str(placement.get("placement_id", "")) == placement_id:
				return cell_value
	return Vector2i(2147483647, 2147483647)


func _height_samples_changed(before: Dictionary, after: Dictionary, cell: Vector2i) -> bool:
	var before_chunks: Variant = before.get("chunks", {})
	var after_chunks: Variant = after.get("chunks", {})
	if not before_chunks is Dictionary or not after_chunks is Dictionary:
		return false
	var before_chunk: Variant = before_chunks.get(cell)
	var after_chunk: Variant = after_chunks.get(cell)
	if not before_chunk is Dictionary or not after_chunk is Dictionary:
		return false
	var before_heights: Variant = before_chunk.get("height_samples_m", [])
	var after_heights: Variant = after_chunk.get("height_samples_m", [])
	return before_heights is Array and after_heights is Array \
		and before_heights.size() == after_heights.size() \
		and before_heights != after_heights


func _capture_authoring_review_views(editor: Node, prefix: String) -> void:
	if not is_instance_valid(editor):
		_check(false, "%s has a live Designer camera for review captures" % prefix)
		return
	var camera_rig := editor.get_node_or_null("CameraRig")
	if not _check(is_instance_valid(camera_rig), "%s exposes its Designer camera rig" % prefix):
		return
	_capture_prefix = prefix
	camera_rig.call("set_focus_point", HAND_EDITED_PLACEMENT_POSITION)
	camera_rig.call("zoom_by_factor", 0.125)
	for _frame in range(6):
		await process_frame
	await _save_capture("placement")
	camera_rig.call("set_top_view", true)
	camera_rig.call("set_focus_point", Vector3(40.0, 0.5, 40.0))
	for _frame in range(6):
		await process_frame
	await _save_capture("terrain")
	camera_rig.call("set_top_view", false)


func _release_probe_leases(world: Node, leases: Array[Vector2i]) -> void:
	for cell: Vector2i in leases:
		world.call("release_streaming_cell", cell)
	leases.clear()


func _streamed_floor_owner_cell(world: Node, runner: Node3D,
		read_view: Object, streamer: Node) -> Variant:
	var world_3d: World3D = (world as Node3D).get_world_3d()
	if world_3d == null:
		return null
	var runner_position: Vector3 = read_view.call("get_world_position")
	var capsule_center: Vector3 = read_view.call("get_capsule_center_world")
	var query := PhysicsRayQueryParameters3D.create(
		capsule_center + Vector3.UP * 0.08, runner_position - Vector3.UP * 0.2, 1
	)
	query.exclude = [(runner as ChibiPlayer).chibi.get_rid()]
	var hit: Dictionary = world_3d.direct_space_state.intersect_ray(query)
	var collider_value: Variant = hit.get("collider") if not hit.is_empty() else null
	if not collider_value is Node:
		return null
	var collider := collider_value as Node
	for cell: Vector2i in streamer.call("get_loaded_cells"):
		var chunk := streamer.call("get_chunk", cell) as Node
		if is_instance_valid(chunk) and (chunk == collider or chunk.is_ancestor_of(collider)):
			return cell
	return null


func _wait_for_loaded_cells(streamer: Node, expected_cells: Array, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if _loaded_cells(streamer) == expected_cells:
			return true
		await process_frame
	return _loaded_cells(streamer) == expected_cells


func _wait_for_streaming_cell_ready(world: Node, cell: Vector2i, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if bool(world.call("is_streaming_cell_ready", cell)):
			return true
		await process_frame
	return bool(world.call("is_streaming_cell_ready", cell))


func _loaded_cells(streamer: Node) -> Array:
	return streamer.call("get_loaded_cells")


func _clipmap_target_is_camera(target: Variant, terrain: Object, camera: Camera3D) -> bool:
	return _resolve_clipmap_target(target, terrain) == camera


func _resolve_clipmap_target(target: Variant, terrain: Object) -> Variant:
	if target is Node:
		return target
	if target is NodePath and terrain is Node:
		return (terrain as Node).get_node_or_null(target)
	return target


func _has_placement(world: Node, placement_id: String, asset_id: String) -> bool:
	var root_node := world.get_node_or_null("StreamedPlacementCells")
	return is_instance_valid(root_node) and _find_placement(root_node, placement_id, asset_id)


func _find_placement(node: Node, placement_id: String, asset_id: String) -> bool:
	if str(node.get_meta("placement_id", "")) == placement_id:
		return str(node.get_meta("asset_id", "")) == asset_id
	for child: Node in node.get_children():
		if _find_placement(child, placement_id, asset_id):
			return true
	return false


func _save_scope_hashes(world: Node) -> Dictionary:
	var hashes: Dictionary = {}
	var session := world.get("world_session") as WorldSession
	var service := WorldSaveServiceScript.of(session)
	if service == null or service.scope == null or not DirAccess.dir_exists_absolute(service.scope.dir):
		return hashes
	for file: String in DirAccess.get_files_at(service.scope.dir):
		hashes[file] = FileAccess.get_sha256(service.scope.dir.path_join(file))
	return hashes


func _tap_control(control: Control, pointer_id: int) -> void:
	var point := control.get_global_rect().get_center()
	if _mobile_menu:
		_touch(point, true, pointer_id)
		_touch(point, false, pointer_id)
	else:
		_mouse_click(point)
	await process_frame
	await process_frame


func _mouse_click(point: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.position = point
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	root.push_input(down, true)
	var up := InputEventMouseButton.new()
	up.position = point
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	root.push_input(up, true)


func _mouse_drag(button: MouseButton, start: Vector2, finish: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.position = start
	down.button_index = button
	down.pressed = true
	root.push_input(down, true)
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.relative = finish - start
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE if button == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	var up := InputEventMouseButton.new()
	up.position = finish
	up.button_index = button
	up.pressed = false
	root.push_input(up, true)


func _touch(point: Vector2, pressed: bool, pointer_id: int) -> void:
	var event := InputEventScreenTouch.new()
	event.index = pointer_id
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _drag(point: Vector2, relative: Vector2, pointer_id: int) -> void:
	var event := InputEventScreenDrag.new()
	event.index = pointer_id
	event.position = point
	event.relative = relative
	root.push_input(event, true)


func _push_key(key: Key, unicode_value: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.unicode = unicode_value
	event.pressed = pressed
	root.push_input(event, true)


func _letter_key(letter: String) -> Key:
	match letter.to_lower():
		"d": return KEY_D
		"e": return KEY_E
		"s": return KEY_S
		"i": return KEY_I
		"g": return KEY_G
		"n": return KEY_N
		"r": return KEY_R
		_: return KEY_NONE


func _hour_distance(left: float, right: float) -> float:
	var delta := fposmod(left - right + 12.0, 24.0) - 12.0
	return absf(delta)


func _save_capture(name: String) -> void:
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := _capture_dir.path_join("designer_%s_%s.png" % [_capture_prefix, name])
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	var image := root.get_texture().get_image()
	_check(image.save_png(path) == OK,
		"save matched %s capture at %dx%d" % [name, image.get_width(), image.get_height()])


func _write(path: String, bytes: PackedByteArray) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	return file.get_error()


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: " + description)
	else:
		_failed += 1
		printerr("FAIL: " + description)
	return condition


func _hud_for_runner(runner: Node3D) -> TouchControlsHUD:
	if not is_instance_valid(runner) or not is_instance_valid(runner.get_parent()):
		return null
	return runner.get_parent().get_node_or_null("TouchControlsHUD") as TouchControlsHUD


func _runner_position(runner: Node3D) -> Vector3:
	return (runner as ChibiPlayer).chibi.global_position


func _travel_runner(runner: Node3D, position: Vector3) -> void:
	var player := runner as ChibiPlayer
	var pose := Transform3D(Basis(Vector3.UP, player.chibi.global_rotation.y), position)
	player.travel_to(pose)
