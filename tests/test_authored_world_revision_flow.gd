extends "res://tests/sandboxed_test.gd"
## Integrated regression for Title/Atlas loading, local revision editing,
## live placement handoff, SaveHub isolation, playtest reset, and process reopen.
##
## Source checkout:
##   godot --headless --path . --script res://tests/test_authored_world_revision_flow.gd
##
## Scratch export with `authored_worlds/origin_fixture` in its PCK:
##   run this main-loop script with `--exercise-atlas` to exercise the curated
##   pin. Then launch it again with `--reopen-check` and the same user profile.

const Loader := preload("res://features/world_loading/authored_world_loader.gd")
const EditScript := preload("res://features/world_authoring/edits/world_authoring_edits.gd")
const AtlasScene := preload("res://ui/menu/atlas/atlas_preview.tscn")

const SOURCE_FIXTURE := "res://tests/fixtures/authored_world"
const BUNDLED_FIXTURE := "res://authored_worlds/origin_fixture"
const TITLE := "res://ui/menu/main_menu.tscn"
const FIXTURE_LEVEL_ID := "9b92ecba-85bc-496e-b0cc-96dce0954e02"
const FIXTURE_REVISION_ID := "98010111-8e8e-400c-9a9f-24b9bd35effa"
const BEAM_PLACEMENT_ID := "589d921e-5bc1-422c-8d69-000000000005"
const FIXTURE_CELL_COUNT := 4
const PROFILE_MARKER := "user://tests/authored_world_revision_flow.json"

var _ok := true
var _checks := 0
var _local_level_id := ""
var _write_authorized := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	if args.has("--reopen-check"):
		await _run_reopen_check()
		_finish()
		return
	var exercise_atlas := args.has("--exercise-atlas")
	var fixture := _fixture_root()
	var source_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(fixture.path_join("world.json")))
	if not _check(source_manifest is Dictionary, "load the four-cell source fixture"):
		_finish()
		return
	var manifest: Dictionary = source_manifest
	_check(manifest.get("level_id") == FIXTURE_LEVEL_ID
		and manifest.get("revision_id") == FIXTURE_REVISION_ID,
		"fixture identity is stable for the export verification overlay")

	if not await _boot_title_and_atlas():
		_finish()
		return
	if exercise_atlas:
		if not FileAccess.file_exists(BUNDLED_FIXTURE.path_join("world.json")):
			_check(false, "--exercise-atlas requires the scratch export's bundled origin_fixture")
			_finish()
			return
		if not await _launch_pinned_fixture(manifest):
			_finish()
			return
	else:
		_check(true, "Title Play opens the production Atlas; bundled pin leg is export-only")

	var seed := await _prepare_local_seed(fixture)
	if seed.is_empty():
		_finish()
		return
	var local_root: Node = await _activate_local_working_world(seed)
	if local_root == null:
		_finish()
		return
	await _exercise_local_transactions(local_root, seed)
	if not _ok:
		_finish()
		return
	await _exercise_named_playtest(local_root, seed)
	if not _ok:
		_finish()
		return
	await _save_restart_marker(seed)
	await _save_capture()
	if exercise_atlas:
		await _exercise_pinned_playtest(manifest)
	_finish()


func _boot_title_and_atlas() -> bool:
	var startup := str(ProjectSettings.get_setting("application/run/main_scene", TITLE))
	if not _check(change_scene_to_file(startup) == OK, "configured startup scene opens"):
		return false
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == TITLE:
			break
	var title := current_scene
	if not _check(title != null and title.scene_file_path == TITLE, "normal startup reaches Title"):
		return false
	var developer_policy := root.get_node_or_null("DeveloperConsolePolicy")
	if not _check(developer_policy != null
		and not bool(developer_policy.call("is_developer_mode_enabled")),
		"a fresh QA process starts with developer authoring disabled"):
		return false
	var play := title.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	play.pressed.emit()
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var atlas := title.get_node_or_null("AtlasPreview") as Control
		if is_instance_valid(atlas) and atlas.is_visible_in_tree() and not bool(title.get("_transitioning")):
			return _check(true, "Title Play reaches the normal Atlas overlay")
	return _check(false, "Title Play reaches the normal Atlas overlay")


func _launch_pinned_fixture(manifest: Dictionary) -> bool:
	var title := current_scene
	var overlay_path := _write_verification_catalog(manifest)
	if not _check(not overlay_path.is_empty(), "write a temporary Atlas verification overlay"):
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
	if not _check(overlay.visible and overlay.get("selected_destination_id") == &"bad_origin_fixture",
		"Title's Atlas uses the temporary pinned-world verification overlay"):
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
		and overlay.get("selected_destination_id") == &"bad_origin_fixture"
		and root.gui_get_focus_owner() == launch,
		"wrong pinned manifest hash restores Atlas selection and Play focus"):
		return false
	overlay.call("_set_selected_destination", &"origin_fixture")
	await process_frame
	_check(overlay.get("selected_destination_id") == &"origin_fixture" and not launch.disabled,
		"valid bundled fixture can be selected after a failed pin")
	launch.pressed.emit()
	deadline = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene != title:
			break
	if not _check(current_scene != null and current_scene != title,
		"valid pinned retry enters the shared authored-world runtime"):
		return false
	var live_root := current_scene
	if not await _wait_for_publication(live_root):
		return false
	var context: Dictionary = live_root.call("authoring_context")
	_check(context.get("source_kind") == &"pinned" and context.get("authoring_service") == null
		and not bool(context.get("can_edit", true)),
		"curated pinned source has no persistent edit authority")
	_check(_verify_live_beam(live_root, BEAM_PLACEMENT_ID),
		"pinned fixture runs through shared streamer with the stable beam and collision")
	return true


func _write_verification_catalog(manifest: Dictionary) -> String:
	var path := "user://tests/authored_world_revision_atlas_%d.json" % OS.get_process_id()
	var tests_dir := ProjectSettings.globalize_path("user://tests")
	if not DirAccess.dir_exists_absolute(tests_dir) \
			and DirAccess.make_dir_recursive_absolute(tests_dir) != OK:
		return ""
	var pin := _fixture_pin(manifest)
	var bad_pin := pin.duplicate(true)
	bad_pin["manifest_sha256"] = "0".repeat(64)
	var destinations := [
		_atlas_world_record("bad_origin_fixture", "Bad Origin", bad_pin),
		_atlas_world_record("origin_fixture", "Origin Fixture", pin),
	]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify({"default_destination": "bad_origin_fixture", "destinations": destinations}, "\t"))
	file.flush()
	file.close()
	return path


func _fixture_pin(manifest: Dictionary) -> Dictionary:
	return {
		"source_key": "origin_fixture",
		"level_id": str(manifest.level_id),
		"revision_id": str(manifest.revision_id),
		"manifest_sha256": FileAccess.get_sha256(BUNDLED_FIXTURE.path_join("world.json")),
	}


func _fixture_resource_hashes(manifest: Dictionary) -> Dictionary:
	var hashes := {"world.json": FileAccess.get_sha256(BUNDLED_FIXTURE.path_join("world.json"))}
	for chunk_ref: Dictionary in manifest.get("chunks", []):
		var relative_path := str(chunk_ref.get("file", ""))
		hashes[relative_path] = FileAccess.get_sha256(BUNDLED_FIXTURE.path_join(relative_path))
	return hashes


func _atlas_world_record(id: String, title: String, pin: Dictionary) -> Dictionary:
	return {
		"id": id,
		"position": [470.0 if id == "origin_fixture" else 360.0, 320.0],
		"pin": {"image": "res://ui/menu/art/atlas/pins/intro.png", "scale": 0.75},
		"sticker": "res://ui/menu/art/atlas/postcards/lake.png",
		"title": title,
		"tagline": "A temporary four-cell verification world.",
		"description": "Test-only Atlas source for the authored-world export regression.",
		"enabled": true,
		"solo": true,
		"scene": "",
		"world": pin,
	}


func _prepare_local_seed(fixture: String) -> Dictionary:
	var source_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(fixture.path_join("world.json")))
	if not _check(source_manifest is Dictionary, "read fixture metadata for the local seed"):
		return {}
	var temp_name := "phase162_fixture_%d" % OS.get_process_id()
	var temp_root := "user://authored_worlds/" + temp_name
	if not _copy_fixture(fixture, temp_root, source_manifest):
		_check(false, "copy a disposable source fixture under the loader's approved local root")
		return {}
	var local_source := Loader.prepare_local(temp_root)
	if not _check(local_source.ok, "shared loader validates the editable local fixture: %s" % local_source.detail):
		return {}
	var seed_manifest: Dictionary = local_source.data.manifest.duplicate(true)
	for reserved: String in ["level_id", "revision_id", "parent_revision_id", "chunks"]:
		seed_manifest.erase(reserved)
	var store = Loader.local_revision_store(Callable(self, "_authorize_local_write"))
	var created = store.create_local(seed_manifest, local_source.data.chunks)
	if not _check(created.ok, "revision store creates a local seed through the game's codec: %s" % created.detail):
		return {}
	_local_level_id = str(created.head.level_id)
	_check(created.head.generation == 0 and created.head.kind == &"seed"
		and created.details.data.chunks.size() == FIXTURE_CELL_COUNT,
		"local seed uses a generated level UUID and retains all four signed cells")
	_check(_tree_hashes(ProjectSettings.globalize_path(temp_root)).is_empty() == false,
		"loader fixture copy remains a separate disposable source")
	return {
		"store": store,
		"seed_head": created.head.copy(),
		"seed_data": created.details.data,
		"source_manifest_sha256": FileAccess.get_sha256(fixture.path_join("world.json")),
		"temp_root": temp_root,
	}


func _activate_local_working_world(seed: Dictionary):
	var opened := Loader.prepare_local_revision(_local_level_id, seed.seed_head)
	if not _check(opened.ok and opened.data.revision_source_kind == &"working"
		and opened.data.manifest.level_id == _local_level_id,
		"revision adapter reopens the local working head through the shared loader: %s" % opened.detail):
		return null
	var staged := await Loader.stage(opened.data, self)
	if not _check(staged.ok, "shared world entry stages the local revision: %s" % staged.detail):
		return null
	if not _check(Loader.activate(staged.data, self) == OK,
		"shared world entry activates the local revision"):
		return null
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.get("world_session") != null \
				and bool(current_scene.call("is_publication_ready")):
			break
	var local_root := current_scene
	if not _check(local_root != null and bool(local_root.call("is_publication_ready")),
		"local revision publishes the normal playable world session"):
		return null
	var context: Dictionary = local_root.call("authoring_context")
	var edits = context.get("edits")
	var authority := context.get("authority") as RefCounted
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	_check(context.get("source_kind") == &"working" and not bool(context.get("can_edit", true))
		and context.get("authoring_service") != null and edits != null
		and policy != null and not bool(policy.call("is_developer_mode_enabled")),
		"local working data has a persistent service but stays locked before developer opt-in")
	if edits != null and authority != null:
		var snapshot_before_opt_in: Dictionary = edits.snapshot()
		var denied = edits.preview(EditScript.MovePlacement.new(
			StringName(BEAM_PLACEMENT_ID), Vector3(-1.0, 0.5, 2.0)),
			edits.workspace_stamp(), authority)
		_check(not denied.succeeded and denied.code == EditScript.Code.NOT_AUTHORIZED
			and edits.snapshot() == snapshot_before_opt_in,
			"pre-opt-in move is denied without changing the local snapshot")
	if policy != null:
		var press_count_before := int(policy.get("title_berry_press_count"))
		for _press in range(3):
			policy.call("record_title_berry_press")
		context = local_root.call("authoring_context")
		_check(int(policy.get("title_berry_press_count")) == press_count_before + 3
			and bool(policy.call("is_developer_mode_enabled"))
			and bool(context.get("can_edit", false)),
			"three deliberate BerryButton confirmations enable host editing")
	var hub := root.get_node_or_null("SaveHub")
	if hub != null:
		hub.set("interval_sec", 0.0)
	return local_root


func _exercise_local_transactions(local_root: Node, seed: Dictionary) -> void:
	var context: Dictionary = local_root.call("authoring_context")
	var edits = context.get("edits")
	var authority := context.get("authority") as RefCounted
	var service = context.get("authoring_service")
	var session: WorldSession = context.get("world_session") as WorldSession
	var streamer := context.get("streamer") as WorldChunkStreamer
	if not _check(edits != null and authority != null and service != null
		and session != null and streamer != null and bool(context.get("can_edit", false)),
		"host/local workspace, session and active streamer are available"):
		return
	if not _check(_verify_live_beam(local_root, BEAM_PLACEMENT_ID),
		"local shared entry starts with the same stable beam and active collision"):
		return
	if not await _exercise_neighbor_lease(local_root, edits, authority, streamer):
		return

	var hub := root.get_node_or_null("SaveHub")
	var app_scope = hub.get("app") if hub != null else null
	var player_scope: SaveScope = hub.call("open_player", StringName("phase162_%d" % OS.get_process_id())) if hub != null else null
	var pinned_world_path := "user://worlds/" + FIXTURE_LEVEL_ID
	var app_before := _tree_hashes(ProjectSettings.globalize_path(str(app_scope.dir))) if app_scope != null else {}
	var player_before := _tree_hashes(ProjectSettings.globalize_path(str(player_scope.dir))) if player_scope != null else {}
	var baseline_world_before := _tree_hashes(ProjectSettings.globalize_path(pinned_world_path))
	var local_scope_service := WorldSaveService.of(session)
	_check(local_scope_service != null and local_scope_service.scope != null
		and str(local_scope_service.scope.dir).ends_with(_local_level_id),
		"SaveHub opens a distinct world scope keyed by the generated local level ID")
	_check(hub == null or hub.call("world_scopes").size() == 1,
		"switching from the pinned baseline leaves only the local world's scope open")
	var local_revision_path := ProjectSettings.globalize_path("user://authored_worlds/local".path_join(_local_level_id))
	var baseline_seed_digests := _chunk_digest_map(seed.seed_data.manifest)
	var stale_stamp = edits.workspace_stamp()
	var first_move := await _move_to(edits, authority, BEAM_PLACEMENT_ID,
		Vector3(-1.0, 0.5, 2.0), "move beam west across the origin")
	if first_move.is_empty():
		return
	var after_first_move: Dictionary = edits.snapshot()
	_check(first_move.receipt.source_cell == Vector2i(0, 0)
		and first_move.receipt.destination_cell == Vector2i(-1, 0)
		and first_move.receipt.placement_id == StringName(BEAM_PLACEMENT_ID),
		"westward owner transfer keeps one placement UUID")
	_check(_count_placement(edits.snapshot().chunks, BEAM_PLACEMENT_ID) == 1,
		"the moved beam UUID appears in exactly one owner cell")
	_check(_verify_live_beam(local_root, BEAM_PLACEMENT_ID),
		"scene handoff moves the live beam and keeps its collision active")
	_check(await _wait_for_live_beam(local_root, Vector3(-1.0, 0.5, 2.0)),
		"first transfer's physics space contains the moved beam collider")

	var stale_intent = EditScript.MovePlacement.new(StringName(BEAM_PLACEMENT_ID), Vector3(2.0, 0.5, 2.0))
	var stale = edits.preview(stale_intent, stale_stamp, authority)
	_check(not stale.succeeded and stale.code == EditScript.Code.STALE
		and edits.snapshot() == after_first_move,
		"a stale edit stamp is rejected without changing the committed cross-origin move")
	var after_stale: Dictionary = edits.snapshot()
	_check(_count_placement(after_stale.chunks, BEAM_PLACEMENT_ID) == 1
		and _placement_cell(after_stale.chunks, BEAM_PLACEMENT_ID) == Vector2i(-1, 0),
		"stale rejection preserves the single committed owner and scene")

	var save_outcomes: Array = []
	var save_callback := func(outcome: Variant) -> void: save_outcomes.append(outcome)
	service.save_finished.connect(save_callback)
	var session_saved := session.save(&"interval")
	service.save_finished.disconnect(save_callback)
	_check(session_saved and not save_outcomes.is_empty(),
		"WorldSession interval moment reaches the revision autosave service")
	var autosaved_head = service.current_head()
	var after_autosave = seed.store.inspect_local(_local_level_id)
	if not _check(after_autosave.ok and autosaved_head.generation == seed.seed_head.generation + 1,
		"first origin crossing autosaves one child generation"):
		return
	var autosaved_digests := _chunk_digest_map(after_autosave.details.data.manifest)
	var autosave_outcome: Variant = save_outcomes.back()
	var autosave_store_result: Variant = autosave_outcome.store_result if autosave_outcome != null else null
	var autosave_details: Dictionary = autosave_store_result.details if autosave_store_result != null else {}
	_check(autosave_details.get("written_cells", []).size() == 2
		and autosave_details.get("written_payloads", []).size() == 2,
		"cross-origin autosave publishes only the two changed owner payloads")
	_check(autosaved_digests[Vector2i(-1, -1)] == baseline_seed_digests[Vector2i(-1, -1)]
		and autosaved_digests[Vector2i(0, -1)] == baseline_seed_digests[Vector2i(0, -1)],
		"unaffected fixture chunk digests remain byte-for-byte reusable")
	_check(FileAccess.get_sha256(seed.temp_root.path_join("world.json")) == seed.source_manifest_sha256,
		"saving local revisions never edits the source fixture bytes")

	var directions := [
		{"name": "east", "position": Vector3(1.0, 0.5, 2.0), "cell": Vector2i(0, 0)},
		{"name": "south", "position": Vector3(1.0, 0.5, -1.0), "cell": Vector2i(0, -1)},
		{"name": "north", "position": Vector3(1.0, 0.5, 1.0), "cell": Vector2i(0, 0)},
	]
	var first_receipt = first_move.receipt
	var latest_receipt = first_receipt
	for direction: Dictionary in directions:
		var move := await _move_to(edits, authority, BEAM_PLACEMENT_ID,
			direction.position, "move beam %s across the origin" % direction.name)
		if move.is_empty():
			return
		latest_receipt = move.receipt
		_check(latest_receipt.destination_cell == direction.cell
			and _count_placement(edits.snapshot().chunks, BEAM_PLACEMENT_ID) == 1,
			"%s transfer retains one UUID in its signed owner cell" % direction.name)
		_check(await _wait_for_live_beam(local_root, direction.position),
			"%s handoff refreshes the active beam collider" % direction.name)
	var guarded_inverse = await edits.apply_inverse(first_receipt.id, edits.workspace_stamp(), authority)
	_check(not guarded_inverse.succeeded and guarded_inverse.code == EditScript.Code.INVERSE_CONFLICT,
		"conservative inverse rejects a receipt after its touched cells changed")

	var before_cancel: Dictionary = edits.snapshot()
	var cancel_intent = EditScript.MovePlacement.new(StringName(BEAM_PLACEMENT_ID), Vector3(10.0, 0.5, 2.0))
	var cancellation = edits.preview(cancel_intent, edits.workspace_stamp(), authority)
	if not _check(cancellation.succeeded and cancellation.preview != null,
		"cancel test creates a disposable move preview"):
		return
	edits.cancel_preview(cancellation.preview.token, authority)
	_check(edits.snapshot() == before_cancel,
		"cancelled preview changes neither the immutable record snapshot nor its owner")
	var invalid_scale_intent = EditScript.MovePlacement.new(
		StringName(BEAM_PLACEMENT_ID), Vector3(1.0, 0.5, 2.0), null, 3.0)
	var invalid_scale = edits.preview(invalid_scale_intent, edits.workspace_stamp(), authority)
	_check(not invalid_scale.succeeded and invalid_scale.code == EditScript.Code.INVALID_MOVE
		and invalid_scale.detail == &"scale_out_of_range"
		and edits.snapshot() == before_cancel,
		"catalog rejects beam scale 3 without changing the working snapshot")
	var outside_intent = EditScript.MovePlacement.new(StringName(BEAM_PLACEMENT_ID), Vector3(80.0, 0.5, 2.0))
	var outside = edits.preview(outside_intent, edits.workspace_stamp(), authority)
	_check(not outside.succeeded and outside.code == EditScript.Code.OUT_OF_SCOPE
		and edits.snapshot() == before_cancel,
		"out-of-bounds preview fails without replacing any active payload")

	var undo = await edits.apply_inverse(latest_receipt.id, edits.workspace_stamp(), authority)
	if not _check(undo.succeeded and undo.receipt != null,
		"one inverse receipt undoes the latest boundary move"):
		return
	_check(await _wait_for_live_beam(local_root, Vector3(1.0, 0.5, -1.0)),
		"undo restores the prior live beam position and collider")
	var redo = await edits.apply_inverse(undo.receipt.id, edits.workspace_stamp(), authority)
	if not _check(redo.succeeded and redo.receipt != null,
		"inverse of the undo receipt redoes the boundary move"):
		return
	_check(await _wait_for_live_beam(local_root, Vector3(1.0, 0.5, 1.0)),
		"redo restores the committed live beam position and collider")
	if not await _exercise_exact_seam_preview(edits, authority):
		return
	if not await _exercise_beam_stream_round_trip(local_root, streamer, edits):
		return

	var app_after := _tree_hashes(ProjectSettings.globalize_path(str(app_scope.dir))) if app_scope != null else {}
	var player_after := _tree_hashes(ProjectSettings.globalize_path(str(player_scope.dir))) if player_scope != null else {}
	var baseline_world_after := _tree_hashes(ProjectSettings.globalize_path(pinned_world_path))
	_check(app_after == app_before and player_after == player_before
		and baseline_world_after == baseline_world_before,
		"revision autosave leaves app, player and pinned baseline SaveHub scopes unchanged")
	_check(_tree_hashes(local_revision_path).size() > 0
		and (hub == null or hub.call("world_scopes").size() == 1),
		"revision files stay in their local-authoring root and SaveHub keeps its separate world scope")
	seed["player_scope"] = player_scope


func _exercise_exact_seam_preview(edits, authority: RefCounted) -> bool:
	var before: Dictionary = edits.snapshot()
	var dirty_before: Array[Vector2i] = edits.dirty_cells()
	var intent := EditScript.MovePlacement.new(StringName(BEAM_PLACEMENT_ID),
		Vector3(0.0, 0.5, 1.0), Quaternion(Vector3.UP, PI / 2.0))
	var preview = edits.preview(intent, edits.workspace_stamp(), authority)
	if not _check(preview.succeeded and preview.preview != null,
		"exact-seam preview validates an in-range quarter-turn at world X=0 (%s)" % preview.detail):
		return false
	var item = preview.preview
	var changed_cells: Array[Vector2i] = item.changed_cells
	var touched_cells: Array[Vector2i] = item.touched_cells
	var footprint_only_neighbor := touched_cells.has(Vector2i(-1, 0)) \
		and not changed_cells.has(Vector2i(-1, 0))
	_check(item.source_cell == Vector2i.ZERO and item.destination_cell == Vector2i.ZERO
		and changed_cells == [Vector2i.ZERO]
		and footprint_only_neighbor
		and absf(item.after_bounds.position.x + 6.0) < 0.01
		and absf(item.after_bounds.end.x) < 0.01,
		"exact X=0 footprint reserves the west indexed cell without changing its owner payload")
	var prepared = await edits.prepare_preview(item.token, authority)
	if not _check(prepared.succeeded and item.prepared
		and touched_cells.has(Vector2i(-1, 0)),
		"seam preview prepares its footprint-only neighbor before cancellation"):
		edits.cancel_preview(item.token, authority)
		return false
	edits.cancel_preview(item.token, authority)
	return _check(edits.snapshot() == before and edits.dirty_cells() == dirty_before,
		"prepared seam cancellation preserves committed payloads and the saved dirty-cell set")


func _exercise_beam_stream_round_trip(local_root: Node, streamer: WorldChunkStreamer,
		edits) -> bool:
	var expected_position := Vector3(1.0, 0.5, 1.0)
	var expected_snapshot: Dictionary = edits.snapshot()
	var expected_dirty: Array[Vector2i] = edits.dirty_cells()
	if not _check(_count_placement(expected_snapshot.chunks, BEAM_PLACEMENT_ID) == 1
		and _count_live_placements(local_root, BEAM_PLACEMENT_ID) == 1
		and _verify_restored_live_beam(local_root, expected_position),
		"redone fixture beam has one stable UUID, its transform, six-metre tuning and collision"):
		return false
	if not _check(bool(local_root.call("set_streaming_focus", Vector3(1024.0, 0.0, 1024.0))),
		"move streaming interest beyond the indexed fixture cells"):
		return false
	streamer.update_interest(Vector3(1024.0, 0.0, 1024.0))
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline \
			and (not streamer.get_loaded_cells().is_empty()
			or _find_placement(local_root, BEAM_PLACEMENT_ID) != null):
		await process_frame
	var streamed_out := streamer.get_loaded_cells().is_empty() \
		and _find_placement(local_root, BEAM_PLACEMENT_ID) == null
	if not _check(streamed_out, "fixture beam streams out when its indexed cells leave interest"):
		local_root.call("restore_runner_streaming_focus")
		return false
	if not _check(bool(local_root.call("restore_runner_streaming_focus")),
		"return stream interest to Chibi's current focus"):
		return false
	var runner := _movement_body(local_root)
	if runner == null:
		return _check(false, "fixture beam stream reload retains the live runner")
	streamer.update_interest(runner.global_position)
	deadline = Time.get_ticks_msec() + 20000
	var streamed_back := false
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if streamer.get_loaded_cells().size() == FIXTURE_CELL_COUNT \
				and _count_live_placements(local_root, BEAM_PLACEMENT_ID) == 1 \
				and _verify_restored_live_beam(local_root, expected_position):
			streamed_back = true
			break
	if not _check(streamed_back,
		"fixture beam streams back as one stable UUID with its committed transform, tuning and collision"):
		return false
	return _check(edits.snapshot() == expected_snapshot and edits.dirty_cells() == expected_dirty,
		"stream unload and reload do not alter the committed revision snapshot")


func _exercise_named_playtest(local_root: Node, seed: Dictionary) -> void:
	var context: Dictionary = local_root.call("authoring_context")
	var edits = context.get("edits")
	var service = context.get("authoring_service")
	var authority := context.get("authority") as RefCounted
	var session: WorldSession = context.get("world_session") as WorldSession
	var named_outcome = service.save_named("Boundary checkpoint")
	if not _check(named_outcome.ok and named_outcome.head.kind == &"named",
		"named save publishes an explicit selectable revision: %s" % named_outcome.detail):
		return
	var head = service.current_head()
	var resolved := Loader.prepare_local_revision(_local_level_id, head, head.revision_id)
	if not _check(resolved.ok and resolved.data.revision_source_kind == &"named"
		and resolved.data.revision_head.revision_id == head.revision_id,
		"shared source adapter resolves the exact named checkpoint for playtest"):
		return
	var frozen := _snapshot_world_data({"manifest": resolved.data.manifest, "chunks": resolved.data.chunks})
	var revision_files_before := _tree_hashes(ProjectSettings.globalize_path(
		"user://authored_worlds/local".path_join(_local_level_id)))
	var head_before = service.current_head()
	var world_scopes_before = root.get_node("SaveHub").call("world_scopes").size()
	var player_scope: SaveScope = seed.get("player_scope") as SaveScope
	var player_before := _tree_hashes(ProjectSettings.globalize_path(str(player_scope.dir))) if player_scope != null else {}
	if not _check(bool(local_root.call("begin_playtest", resolved.data)),
		"local working world starts a disposable overlay from the named revision"):
		return
	context = local_root.call("authoring_context")
	var playtest: RefCounted = context.get("playtest") as RefCounted
	if not _check(playtest != null and playtest.get("workspace") != edits
		and not playtest.has_method("save_named"),
		"playtest workspace is separate and exposes no persistent save API"):
		return
	var playtest_workspace = playtest.get("workspace")
	var preview_move := await _move_to(playtest_workspace, authority, BEAM_PLACEMENT_ID,
		Vector3(-1.0, 0.5, 2.0), "move beam inside named playtest")
	if preview_move.is_empty():
		return
	_check(not playtest_workspace.dirty_cells().is_empty()
		and service.current_head().same_stamp(head_before),
		"playtest edits remain dirty only in memory and do not advance the revision head")
	if not _check(bool(local_root.call("reset_playtest")), "named playtest reset succeeds"):
		return
	context = local_root.call("authoring_context")
	playtest = context.get("playtest") as RefCounted
	playtest_workspace = playtest.get("workspace") if playtest != null else null
	_check(playtest_workspace != null and playtest_workspace.snapshot().manifest.revision_id == head.revision_id
		and playtest_workspace.snapshot().chunks == frozen.chunks
		and playtest_workspace.dirty_cells().is_empty(),
		"reset restores the exact named manifest and chunk payloads")
	_check(_verify_live_beam(local_root, BEAM_PLACEMENT_ID),
		"reset refreshes the live placement collider from the named source")
	var world_save_service := WorldSaveService.of(session)
	var app_scope = root.get_node("SaveHub").get("app")
	var app_before := _tree_hashes(ProjectSettings.globalize_path(str(app_scope.dir)))
	var world_before := _tree_hashes(ProjectSettings.globalize_path(str(world_save_service.scope.dir)))
	var baseline_world_before := _tree_hashes(ProjectSettings.globalize_path("user://worlds/" + FIXTURE_LEVEL_ID))
	if not _check(bool(local_root.call("end_playtest")), "named playtest closes without publishing"):
		return
	var revision_files_after := _tree_hashes(ProjectSettings.globalize_path(
		"user://authored_worlds/local".path_join(_local_level_id)))
	_check(revision_files_after == revision_files_before
		and service.current_head().same_stamp(head_before)
		and edits.snapshot().manifest.revision_id == head.revision_id,
		"closing playtest leaves every local generation and working edit unchanged")
	_check(_tree_hashes(ProjectSettings.globalize_path(str(app_scope.dir))) == app_before
		and _tree_hashes(ProjectSettings.globalize_path(str(world_save_service.scope.dir))) == world_before
		and _tree_hashes(ProjectSettings.globalize_path("user://worlds/" + FIXTURE_LEVEL_ID)) == baseline_world_before
		and (player_scope == null or _tree_hashes(ProjectSettings.globalize_path(str(player_scope.dir))) == player_before)
		and root.get_node("SaveHub").call("world_scopes").size() == world_scopes_before,
		"playtest reset and close have no app, world, baseline or player save effects")
	_check(_verify_live_beam(local_root, BEAM_PLACEMENT_ID),
		"ending playtest restores the persistent local working view")
	if player_scope != null:
		root.get_node("SaveHub").call("close_player", player_scope)


func _exercise_pinned_playtest(manifest: Dictionary) -> void:
	var pin := _fixture_pin(manifest)
	var repository_before := _fixture_resource_hashes(manifest)
	var repository_hashes_valid: bool = repository_before.size() == manifest.chunks.size() + 1
	for digest: Variant in repository_before.values():
		repository_hashes_valid = repository_hashes_valid and not str(digest).is_empty()
	if not _check(repository_hashes_valid, "hash the pinned manifest and every indexed chunk before playtest"):
		return
	var prepared := Loader.prepare_pinned(pin)
	if not _check(prepared.ok, "shared loader prepares the same curated pinned source: %s" % prepared.detail):
		return
	var staged := await Loader.stage(prepared.data, self)
	if not _check(staged.ok, "shared world entry stages the pinned playtest source: %s" % staged.detail):
		return
	var pinned_root: Node = staged.data.get("root") as Node
	var activation_error: Error = Loader.activate(staged.data, self)
	if not _check(activation_error == OK,
		"shared world entry activates the pinned playtest source (%s)" % error_string(activation_error)):
		return
	if not await _wait_for_publication(pinned_root):
		return
	if not _check(current_scene == pinned_root,
		"pinned source becomes current only after its publication is ready"):
		return
	var context: Dictionary = pinned_root.call("authoring_context")
	var session: WorldSession = context.get("world_session") as WorldSession
	var save_service := WorldSaveService.of(session)
	var save_hub := root.get_node_or_null("SaveHub")
	var app_scope = save_hub.get("app") if save_hub != null else null
	var app_before := _tree_hashes(ProjectSettings.globalize_path(str(app_scope.dir))) if app_scope != null else {}
	var world_before := _tree_hashes(ProjectSettings.globalize_path(str(save_service.scope.dir))) \
		if save_service != null else {}
	var scopes_before: int = save_hub.call("world_scopes").size() if save_hub != null else 0
	var local_revision_path := ProjectSettings.globalize_path(
		"user://authored_worlds/local".path_join(_local_level_id))
	var local_revisions_before := _tree_hashes(local_revision_path)
	var expected_snapshot := _snapshot_world_data(prepared.data)
	_check(context.get("source_kind") == &"pinned"
		and context.get("authoring_service") == null
		and WorldAuthoringService.of(session) == null
		and not bool(context.get("can_edit", true)),
		"pinned source starts read-only without a persistent revision writer")
	if not _check(bool(pinned_root.call("begin_playtest", prepared.data)),
		"pinned source opens a disposable playtest from the loader-validated snapshot"):
		return
	context = pinned_root.call("authoring_context")
	var playtest: RefCounted = context.get("playtest") as RefCounted
	var edits = context.get("edits")
	var authority := context.get("authority") as RefCounted
	if not _check(playtest != null and edits != null and authority != null
		and context.get("source_kind") == &"playtest"
		and context.get("playtest_source_kind") == &"pinned"
		and context.get("authoring_service") == null,
		"pinned playtest exposes only an isolated transaction workspace"):
		return
	var move := await _move_to(edits, authority, BEAM_PLACEMENT_ID,
		Vector3(-1.0, 0.5, 2.0), "move beam across a chunk inside pinned playtest")
	if move.is_empty():
		return
	_check(await _wait_for_live_beam(pinned_root, Vector3(-1.0, 0.5, 2.0)),
		"pinned playtest move updates the live beam and active collision")
	var playtest_workspace = playtest.get("workspace")
	_check(not playtest_workspace.dirty_cells().is_empty(),
		"pinned playtest records its move only in the disposable workspace")
	if not _check(bool(pinned_root.call("reset_playtest")), "pinned playtest reset succeeds"):
		return
	_check(await _wait_for_live_beam(pinned_root, Vector3(8.0, 0.5, 2.0)),
		"pinned reset restores the exact fixture beam position and collision")
	context = pinned_root.call("authoring_context")
	playtest = context.get("playtest") as RefCounted
	playtest_workspace = playtest.get("workspace") if playtest != null else null
	_check(playtest_workspace != null
		and playtest_workspace.snapshot().chunks == expected_snapshot.chunks
		and playtest_workspace.snapshot().manifest.revision_id == FIXTURE_REVISION_ID
		and playtest_workspace.dirty_cells().is_empty(),
		"pinned reset restores the exact fixture payload and clean revision")
	if not _check(bool(pinned_root.call("end_playtest")), "pinned playtest exits without publishing"):
		return
	context = pinned_root.call("authoring_context")
	var repository_after := _fixture_resource_hashes(manifest)
	var local_revisions_after := _tree_hashes(local_revision_path)
	var app_after := _tree_hashes(ProjectSettings.globalize_path(str(app_scope.dir))) if app_scope != null else {}
	var world_after := _tree_hashes(ProjectSettings.globalize_path(str(save_service.scope.dir))) \
		if save_service != null else {}
	var scopes_after: int = save_hub.call("world_scopes").size() if save_hub != null else 0
	_check(context.get("source_kind") == &"pinned"
		and context.get("authoring_service") == null
		and context.get("edits") == null
		and not bool(context.get("can_edit", true)),
		"exiting playtest returns to the original pinned read-only source")
	_check(await _wait_for_live_beam(pinned_root, Vector3(8.0, 0.5, 2.0)),
		"exiting pinned playtest leaves the source fixture beam live")
	_check(repository_after == repository_before
		and local_revisions_after == local_revisions_before,
		"pinned playtest leaves bundled manifest, chunks and local revisions unchanged")
	_check(app_after == app_before and world_after == world_before
		and scopes_after == scopes_before,
		"pinned playtest has no app, world-scope, or extra SaveHub effects")


func _move_to(workspace, authority: RefCounted, placement_id: String,
		world_position: Vector3, label: String) -> Dictionary:
	var stamp = workspace.workspace_stamp()
	var intent = EditScript.MovePlacement.new(StringName(placement_id), world_position)
	var preview = workspace.preview(intent, stamp, authority)
	if not _check(preview.succeeded and preview.preview != null,
		"%s validates one typed move preview (%s)" % [label, preview.detail]):
		return {}
	var item = preview.preview
	var prepared = await workspace.prepare_preview(item.token, authority)
	if not _check(prepared.succeeded, "%s readies touched cells and stages the scene handoff (%s)" % [label, prepared.detail]):
		workspace.cancel_preview(item.token, authority)
		return {}
	var applied = await workspace.apply(item.token, stamp, authority)
	if not _check(applied.succeeded and applied.receipt != null,
		"%s atomically publishes one owner transfer (%s)" % [label, applied.detail]):
		return {}
	await process_frame
	await physics_frame
	return {"receipt": applied.receipt, "stamp": stamp, "preview": item}


func _wait_for_live_beam(world: Node, expected: Vector3) -> bool:
	for _frame in range(8):
		await physics_frame
		var beam := _find_placement(world, BEAM_PLACEMENT_ID) as Node3D
		if beam != null and beam.global_position.distance_to(expected) < 0.05:
			return _ray_hits_beam(beam)
	return _check(false, "live beam reaches %s with active collision" % expected)


func _verify_live_beam(world: Node, placement_id: String) -> bool:
	var beam := _find_placement(world, placement_id) as Node3D
	return beam != null and _verify_beam_collision(beam)


func _verify_restored_live_beam(world: Node, expected_position: Vector3) -> bool:
	var beam := _find_placement(world, BEAM_PLACEMENT_ID) as ParkourBalanceBeam
	return beam != null and beam.global_position.distance_to(expected_position) < 0.05 \
		and is_equal_approx(beam.beam_length, 6.0) \
		and beam.scale.is_equal_approx(Vector3.ONE) \
		and _ray_hits_beam(beam)


func _verify_beam_collision(beam: Node3D) -> bool:
	return _find_enabled_collision_shape(beam) != null


func _find_enabled_collision_shape(node: Node) -> CollisionShape3D:
	if node is CollisionShape3D and node.shape != null and not node.disabled:
		return node as CollisionShape3D
	for child: Node in node.get_children():
		var found := _find_enabled_collision_shape(child)
		if found != null:
			return found
	return null


func _ray_hits_beam(beam: Node3D) -> bool:
	if not _verify_beam_collision(beam) or beam.get_world_3d() == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(
		beam.to_global(Vector3(0.0, 1.0, -3.0)),
		beam.to_global(Vector3(0.0, -1.0, -3.0)),
		1
	)
	var runner := _movement_body(current_scene)
	if runner != null:
		query.exclude = [runner.get_rid()]
	var hit := beam.get_world_3d().direct_space_state.intersect_ray(query)
	var collider := hit.get("collider") as Node
	return collider != null and beam.is_ancestor_of(collider)


func _exercise_neighbor_lease(world: Node, edits, authority: RefCounted,
		streamer: WorldChunkStreamer) -> bool:
	var runner := _movement_body(world)
	if not _check(runner != null, "lease probe has the live runner position"):
		return false
	var prior_load_distance := streamer.load_distance
	var prior_unload_distance := streamer.unload_distance
	streamer.load_distance = 8.0
	streamer.unload_distance = 16.0
	world.call("set_streaming_focus", Vector3(32.0, 0.0, 32.0))
	streamer.update_interest(Vector3(32.0, 0.0, 32.0))
	var neighbor := Vector2i(-1, 0)
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline and streamer.is_chunk_ready(neighbor):
		await process_frame
	if not _check(not streamer.is_chunk_ready(neighbor),
		"lease probe unloads the nonresident west neighbor before preview"):
		streamer.load_distance = prior_load_distance
		streamer.unload_distance = prior_unload_distance
		world.call("restore_runner_streaming_focus")
		return false
	var preview = edits.preview(EditScript.MovePlacement.new(
		StringName(BEAM_PLACEMENT_ID), Vector3(-1.0, 0.5, 2.0)), edits.workspace_stamp(), authority)
	if not _check(preview.succeeded and preview.preview != null,
		"lease probe creates a preview spanning the nonresident neighbor"):
		streamer.load_distance = prior_load_distance
		streamer.unload_distance = prior_unload_distance
		world.call("restore_runner_streaming_focus")
		return false
	var prepared = await edits.prepare_preview(preview.preview.token, authority)
	var prepared_neighbor: bool = prepared.succeeded and streamer.is_chunk_ready(neighbor)
	_check(prepared_neighbor,
		"preview lease makes the touched west neighbor physics ready before handoff")
	edits.cancel_preview(preview.preview.token, authority)
	deadline = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline and streamer.is_chunk_ready(neighbor):
		await process_frame
	var released := not streamer.is_chunk_ready(neighbor)
	streamer.load_distance = prior_load_distance
	streamer.unload_distance = prior_unload_distance
	world.call("restore_runner_streaming_focus")
	streamer.update_interest(runner.global_position)
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and streamer.get_loaded_cells().size() != FIXTURE_CELL_COUNT:
		await process_frame
	return _check(prepared_neighbor and released
		and streamer.get_loaded_cells().size() == FIXTURE_CELL_COUNT,
		"cancel releases the neighbor lease and restores the runner working set")


func _copy_fixture(fixture: String, target: String, manifest: Dictionary) -> bool:
	var absolute_target := ProjectSettings.globalize_path(target)
	if DirAccess.make_dir_recursive_absolute(absolute_target.path_join("chunks")) != OK:
		return false
	for chunk_ref: Dictionary in manifest.get("chunks", []):
		var relative: String = str(chunk_ref.get("file", ""))
		var source := FileAccess.get_file_as_bytes(fixture.path_join(relative))
		if source.is_empty() or not _write_bytes(absolute_target.path_join(relative), source):
			return false
	return _write_bytes(absolute_target.path_join("world.json"),
		FileAccess.get_file_as_bytes(fixture.path_join("world.json")))


func _fixture_root() -> String:
	return BUNDLED_FIXTURE if FileAccess.file_exists(BUNDLED_FIXTURE.path_join("world.json")) else SOURCE_FIXTURE


func _authorize_local_write(_operation: StringName, level_id: String) -> bool:
	return _write_authorized and (level_id.is_empty() or _local_level_id.is_empty() or level_id == _local_level_id)


func _wait_for_publication(world: Node) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(world) and world.has_method("is_publication_ready") \
				and bool(world.call("is_publication_ready")):
			return true
	return _check(false, "authored world publishes its WorldSession")


func _run_reopen_check() -> void:
	if not await _boot_title_and_atlas():
		return
	var marker: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_MARKER))
	if not _check(marker is Dictionary and marker.get("level_id", "") != ""
		and marker.get("revision_id", "") != "",
		"read the previous process's local checkpoint marker"):
		return
	var level_id := str(marker.level_id)
	var revision_id := str(marker.revision_id)
	var store = Loader.local_revision_store()
	var inspected = store.inspect_local(level_id)
	if not _check(inspected.ok and inspected.head.revision_id == revision_id
		and inspected.head.generation == int(marker.generation),
		"new process discovers the same persisted local named head"):
		return
	var prepared := Loader.prepare_local_revision(level_id, inspected.head, revision_id)
	if not _check(prepared.ok and prepared.data.manifest.revision_id == revision_id
		and prepared.data.revision_source_kind == &"named",
		"new process resolves the exact named revision ID: %s" % prepared.detail):
		return
	var staged := await Loader.stage(prepared.data, self)
	if not _check(staged.ok, "new process stages the exact saved revision: %s" % staged.detail):
		return
	var activation_error: Error = Loader.activate(staged.data, self)
	if not _check(activation_error == OK,
		"new process activates the exact local named source through the shared entry (%s)" % error_string(activation_error)):
		return
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and bool(current_scene.call("is_publication_ready")):
			break
	if not _check(current_scene != null and bool(current_scene.call("is_publication_ready")),
		"new process publishes the reopened named revision"):
		return
	var context: Dictionary = current_scene.call("authoring_context")
	_check(context.get("source_kind") == &"named"
		and context.get("authoring_service") == null
		and not bool(context.get("can_edit", true)),
		"reopened named source is playable, exact and read-only")
	_check(await _wait_for_live_beam(current_scene, Vector3(1.0, 0.5, 1.0)),
		"reopened named revision restores the exact beam position and active collision")
	marker["process_restart_verified"] = true
	_check(_write_bytes(ProjectSettings.globalize_path(PROFILE_MARKER),
		JSON.stringify(marker, "\t").to_utf8_buffer()),
		"second process records successful same-profile recovery")


func _save_restart_marker(seed: Dictionary) -> void:
	var local_root := current_scene
	var context: Dictionary = local_root.call("authoring_context")
	var service = context.get("authoring_service")
	var head = service.current_head()
	var data := {
		"level_id": _local_level_id,
		"revision_id": head.revision_id,
		"generation": head.generation,
		"kind": String(head.kind),
		"source_manifest_sha256": seed.source_manifest_sha256,
		"process_restart_verified": false,
	}
	_check(head.kind == &"named" and _write_bytes(ProjectSettings.globalize_path(PROFILE_MARKER),
		JSON.stringify(data, "\t").to_utf8_buffer()),
		"save local level and named revision IDs for the second-process reopen check")


func _chunk_digest_map(manifest: Dictionary) -> Dictionary:
	var digests := {}
	for record: Dictionary in manifest.get("chunks", []):
		var cell_pair: Array = record.get("cell", [])
		if cell_pair.size() == 2:
			digests[Vector2i(int(cell_pair[0]), int(cell_pair[1]))] = str(record.get("sha256", ""))
	return digests


func _count_placement(chunks: Dictionary, placement_id: String) -> int:
	var count := 0
	for chunk: Dictionary in chunks.values():
		for placement: Dictionary in chunk.get("placements", []):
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


func _find_placement(node: Node, placement_id: String) -> Node:
	if node.get_meta("placement_id", "") == placement_id:
		return node
	for child: Node in node.get_children():
		var found := _find_placement(child, placement_id)
		if found != null:
			return found
	return null


func _count_live_placements(node: Node, placement_id: String) -> int:
	var count := 1 if str(node.get_meta("placement_id", "")) == placement_id else 0
	for child: Node in node.get_children():
		count += _count_live_placements(child, placement_id)
	return count


func _snapshot_world_data(data: Dictionary) -> Dictionary:
	return {
		"manifest": data.get("manifest", {}).duplicate(true),
		"chunks": data.get("chunks", {}).duplicate(true),
	}


func _tree_hashes(path: String) -> Dictionary:
	var hashes := {}
	if DirAccess.dir_exists_absolute(path):
		_tree_hashes_into(path, "", hashes)
	return hashes


func _tree_hashes_into(root_path: String, relative: String, hashes: Dictionary) -> void:
	var path := root_path.path_join(relative) if not relative.is_empty() else root_path
	for file: String in DirAccess.get_files_at(path):
		var key := relative.path_join(file) if not relative.is_empty() else file
		hashes[key] = FileAccess.get_sha256(path.path_join(file))
	for directory: String in DirAccess.get_directories_at(path):
		var child := relative.path_join(directory) if not relative.is_empty() else directory
		_tree_hashes_into(root_path, child, hashes)


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	if bytes.is_empty():
		return false
	var parent := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent) \
			and DirAccess.make_dir_recursive_absolute(parent) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	file.close()
	return FileAccess.get_file_as_bytes(path) == bytes


func _save_capture() -> void:
	var path := OS.get_environment("CHIBI_WORLD_FIXTURE_CAPTURE")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	var runner := _movement_body(current_scene)
	_check(runner != null and runner.is_on_floor(), "capture starts with grounded Chibi")
	_check(await _wait_for_live_beam(current_scene, Vector3(1.0, 0.5, 1.0)),
		"capture includes the moved boundary beam with active collision")
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(path) == OK,
		"capture the moved beam and grounded Chibi at %dx%d" % [image.get_width(), image.get_height()])


func _movement_body(world: Node) -> CharacterBody3D:
	if not is_instance_valid(world):
		return null
	var actor: Variant = world.get("runner")
	if actor is ChibiPlayer:
		return (actor as ChibiPlayer).chibi
	return actor as ParkourController


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_ok = false
		printerr("FAIL: " + description)
	else:
		print("PASS: " + description)
	return condition


func _finish() -> void:
	print("Authored world revision flow: %d checks, result=%s" % [_checks, "PASS" if _ok else "FAIL"])
	quit(0 if _ok else 1)
