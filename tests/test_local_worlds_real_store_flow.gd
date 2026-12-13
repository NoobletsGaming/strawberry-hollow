extends SceneTree
## Exercises My Worlds against the real #162 revision store and #161 loader.
##
## Source checkout:
##   godot --headless --path . --script res://tests/test_local_worlds_real_store_flow.gd
##
## Two-process restart check (use one isolated user data directory for both):
##   game --script res://phase164_qa/test_local_worlds_real_store_flow.gd -- --phase create
##   game --script res://phase164_qa/test_local_worlds_real_store_flow.gd -- --phase reopen
## Add `--mobile-menu` to simulate landscape touch input in either invocation.

const Format := preload("res://addons/sh_world_format/world_format.gd")
const StoreScript := preload("res://features/world_authoring/revisions/world_revision_store.gd")
const Loader := preload("res://features/world_loading/authored_world_loader.gd")
const MainMenuScript := preload("res://ui/menu/scripts/main_menu.gd")
const AtlasPreviewScript := preload("res://ui/menu/atlas/atlas_preview.gd")
const MyWorldsViewScript := preload("res://ui/menu/atlas/my_worlds/my_worlds_view.gd")
const PauseJournalScript := preload("res://ui/menu/journal/pause_journal.gd")
const MenuTouchPointer := preload("res://ui/hud/menu_touch_pointer.gd")

const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const LOCAL_ROOT := "user://authored_worlds/local"
const RESTART_MARKER := "user://tests/local_worlds_restart.json"
const SMALL_SIZE_ID := 0
const STANDARD_SIZE_ID := 1
const SMALL_BOUNDS := {"min": [0, 0], "max": [0, 0]}
const STANDARD_BOUNDS := {"min": [-1, -1], "max": [0, 0]}
const STORE_WRITE_TIMEOUT_MSEC := 15000
const SCENE_LOAD_TIMEOUT_MSEC := 90000

var _touch_pointer := MenuTouchPointer.new()
var _menu: MainMenuScript
var _atlas: AtlasPreviewScript
var _view: MyWorldsViewScript
var _raw_touch_activation_count := 0
var _mobile := false
var _checks := 0
var _failures := 0
var _phase_completed := false
var _world_ids := {"standard": "", "small": ""}
var _expected_hashes := {}
var _seed_hashes := {}
var _renamed_revision_id := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_mobile = args.has("--mobile-menu")
	root.size = Vector2i(844, 390) if _mobile else Vector2i(1280, 720)
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	var phase := _argument_value(args, "--phase", "single")
	match phase:
		"create":
			await _run_create_phase()
		"reopen":
			await _run_reopen_phase()
		"single":
			await _run_single_process_phase()
		_:
			_check(false, "phase must be create, reopen, or single")
	if not _phase_completed and _failures == 0:
		_check(false, "the selected validation phase did not complete")
	_finish()


func _run_create_phase() -> void:
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(LOCAL_ROOT)):
		var local_directory := DirAccess.open(LOCAL_ROOT)
		if local_directory != null and not local_directory.get_directories().is_empty():
			_check(false, "phase=create requires a fresh isolated user data directory")
			return
	if not await _boot_and_open_library():
		return
	if not await _create_and_rename_worlds():
		return
	if not await _launch_and_return(_world_ids.standard, STANDARD_BOUNDS, 4):
		return
	if not await _launch_and_return(_world_ids.small, SMALL_BOUNDS, 1):
		return
	_write_restart_marker()
	_phase_completed = true


func _run_reopen_phase() -> void:
	if not await _boot_and_open_library():
		return
	if not _read_restart_marker():
		return
	if not _verify_persisted_worlds():
		return
	if not _create_bad_worlds():
		return
	if not await _close_and_reopen_library():
		return
	if not _verify_bad_rows():
		return
	if not await _launch_and_return(_world_ids.standard, STANDARD_BOUNDS, 4):
		return
	_phase_completed = true


func _run_single_process_phase() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(LOCAL_ROOT)):
		_check(true, "the isolated test profile starts without local worlds")
	else:
		var local_directory := DirAccess.open(LOCAL_ROOT)
		if local_directory != null and not local_directory.get_directories().is_empty():
			_check(false, "phase=single requires an isolated profile with no local worlds")
			return
	if not await _boot_and_open_library():
		return
	if not await _create_and_rename_worlds():
		return
	if not await _launch_and_return(_world_ids.standard, STANDARD_BOUNDS, 4):
		return
	if not await _launch_and_return(_world_ids.small, SMALL_BOUNDS, 1):
		return
	if not _create_bad_worlds():
		return
	if not await _close_and_reopen_library():
		return
	if not _verify_bad_rows():
		return
	if not await _launch_and_return(_world_ids.standard, STANDARD_BOUNDS, 4):
		return
	_phase_completed = true


func _boot_and_open_library() -> bool:
	var startup_scene := str(ProjectSettings.get_setting("application/run/main_scene"))
	if not _check(change_scene_to_file(startup_scene) == OK,
			"the configured Startup scene should open"):
		return false
	_menu = await _wait_for_title()
	if not _check(is_instance_valid(_menu), "normal Startup should reach Title"):
		return false
	var library: Object = _menu.get("_local_world_library")
	if not _check(is_instance_valid(library)
			and library.get("_store") is Object
			and library.get("_store").has_method("inspect_local"),
			"normal Title startup should bind the real revision store"):
		return false
	var play := _menu.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	await _activate_button(play)
	if not await _wait_for_atlas():
		return false
	var opener := _atlas.get_node_or_null("DesignCanvas/MyWorldsButton") as BaseButton
	if not _check(opener != null, "normal Title → Play should expose My Worlds in Atlas"):
		return false
	await _activate_button(opener)
	if not await _wait_for_library_ready():
		return false
	return _check(_view.library_state == MyWorldsViewScript.LibraryState.READY,
		"My Worlds should read the configured local revision library")


func _create_and_rename_worlds() -> bool:
	if not _check(_view._entry_summaries.is_empty(),
			"the isolated local library should initially be empty"):
		return false
	_world_ids.standard = await _create_world_through_ui("Willow Ridge", STANDARD_SIZE_ID)
	if not _check(Format.is_canonical_uuid(_world_ids.standard),
			"Create should return the first world's stable UUID"):
		return false
	_world_ids.small = await _create_world_through_ui("Mossy Path", SMALL_SIZE_ID)
	if not _check(Format.is_canonical_uuid(_world_ids.small)
			and _world_ids.small != _world_ids.standard,
			"a second creation should receive an independent UUID"):
		return false
	if not _check(_summary(_world_ids.standard).bounds_text == "128 × 128 m"
			and _summary(_world_ids.small).bounds_text == "64 × 64 m",
			"the two local worlds should retain the different chosen bounds"):
		return false
	if not _check(DirAccess.dir_exists_absolute(_world_path(_world_ids.standard))
			and DirAccess.dir_exists_absolute(_world_path(_world_ids.small))
			and _world_path(_world_ids.standard) != _world_path(_world_ids.small),
			"each local world should have its own UUID directory"):
		return false

	var read_store := Loader.local_revision_store()
	var standard_seed := read_store.inspect_local(_world_ids.standard) as StoreScript.Result
	var small_seed := read_store.inspect_local(_world_ids.small) as StoreScript.Result
	if not _check(standard_seed.ok and small_seed.ok,
			"the real store should inspect both committed seed revisions"):
		return false
	var standard_manifest: Dictionary = standard_seed.details.data.manifest
	var small_manifest: Dictionary = small_seed.details.data.manifest
	if not _check(standard_manifest.bounds_cells == STANDARD_BOUNDS
			and small_manifest.bounds_cells == SMALL_BOUNDS
			and standard_manifest.chunks.size() == 4 and small_manifest.chunks.size() == 1,
			"the real store should index four signed cells and one cell for the selected sizes"):
		return false
	var standard_seed_hashes := _chunk_hashes(standard_manifest)
	var small_seed_hashes := _chunk_hashes(small_manifest)
	_seed_hashes.standard = standard_seed_hashes.duplicate(true)
	_seed_hashes.small = small_seed_hashes.duplicate(true)
	if not _check(standard_seed_hashes.size() == 4 and small_seed_hashes.size() == 1,
			"the initial content-addressed chunk hashes should be recorded"):
		return false

	# Use the exact store bound to the live My Worlds library. This is an authored
	# heightfield transaction through #162, not a test-side format writer.
	var live_library: Object = _menu.get("_local_world_library")
	var live_store: Object = live_library.get("_store")
	var edit_before := live_store.inspect_local(_world_ids.standard) as StoreScript.Result
	if not _check(edit_before.ok, "inspect the selected working head before terrain edit"):
		return false
	var edit_snapshot := _copy_snapshot(edit_before.details.data)
	var changed_cell := Vector2i(-1, -1)
	var changed_chunk: Dictionary = edit_snapshot.chunks[changed_cell]
	var samples: Array = changed_chunk.height_samples_m
	if not _check(samples.size() == 4096, "the terrain transaction should receive a full 64 m heightfield"):
		return false
	samples[0] = float(samples[0]) + 0.75
	changed_chunk.height_samples_m = samples
	edit_snapshot.chunks[changed_cell] = changed_chunk
	var dirty_cells: Array[Vector2i] = [changed_cell]
	var denied_edit := live_store.save_local(_world_ids.standard, edit_before.head,
		edit_snapshot, dirty_cells, StoreScript.SaveKind.AUTOSAVE) as StoreScript.Result
	if not _check(not denied_edit.ok and denied_edit.code == &"unauthorized",
			"Title's live library authority should limit writes to creation and rename"):
		return false
	# The authoring probe uses the same loader-composed #162 store and root, with
	# a scratch-only callback that permits a save to this one test world.
	var transaction_store := Loader.local_revision_store(
		Callable(self, "_authorize_terrain_fixture_transaction"))
	var edited := transaction_store.save_local(_world_ids.standard, edit_before.head,
		edit_snapshot, dirty_cells, StoreScript.SaveKind.AUTOSAVE) as StoreScript.Result
	if not _check(edited.ok and edited.head.parent_revision_id == edit_before.head.revision_id,
			"the #162 typed transaction should publish one terrain edit: %s" % edited.detail):
		return false
	var edited_readback := transaction_store.inspect_local(_world_ids.standard) as StoreScript.Result
	var unchanged_small := read_store.inspect_local(_world_ids.small) as StoreScript.Result
	if not _check(edited_readback.ok and unchanged_small.ok,
			"both world snapshots should remain readable after the transaction"):
		return false
	_expected_hashes.standard = _chunk_hashes(edited_readback.details.data.manifest)
	_expected_hashes.small = _chunk_hashes(unchanged_small.details.data.manifest)
	var edited_chunks: Dictionary = edited_readback.details.data.chunks
	var edited_samples: Array = edited_chunks[changed_cell].height_samples_m
	if not _check(_expected_hashes.standard["-1,-1"] != standard_seed_hashes["-1,-1"]
			and edited_samples[0] == samples[0]
			and _expected_hashes.small == small_seed_hashes,
			"only the edited world's selected terrain cell should receive a new hash"):
		return false
	for cell_key: String in standard_seed_hashes:
		if cell_key != "-1,-1" and not _check(
				_expected_hashes.standard[cell_key] == standard_seed_hashes[cell_key],
				"unmodified cell %s should retain its original hash" % cell_key):
			return false
	var prepared_edit := Loader.prepare_local_revision(_world_ids.standard,
		edited_readback.head) as Format.Result
	var prepared_small := Loader.prepare_local_revision(_world_ids.small,
		unchanged_small.head) as Format.Result
	if not _check(prepared_edit.ok and prepared_small.ok,
			"the shared loader should prepare both independent local heads"):
		return false
	var prepared_heights: Array = prepared_edit.data.chunks[changed_cell].height_samples_m
	if not _check(prepared_heights[0] == samples[0]
			and prepared_edit.data.manifest.level_id == _world_ids.standard
			and prepared_small.data.manifest.level_id == _world_ids.small,
			"the shared loader should return each UUID's own edited terrain data"):
		return false
	if not await _close_and_reopen_library():
		return false

	var pre_rename := live_store.inspect_local(_world_ids.standard) as StoreScript.Result
	if not _check(pre_rename.ok, "inspect the edited head before metadata rename"):
		return false
	var old_revision_id := pre_rename.head.revision_id
	var old_generation := pre_rename.head.generation
	var hashes_before_rename := _chunk_hashes(pre_rename.details.data.manifest)
	_view.select_world(_world_ids.standard)
	var controls := _row_controls_for(_world_ids.standard)
	var rename_button := controls.get("rename") as BaseButton
	if not _check(rename_button != null and not rename_button.disabled,
			"the compatible standard world should expose Rename"):
		return false
	await _activate_button(rename_button)
	var dialog := _view.find_child("NameDialog", true, false) as Control
	var name_input := dialog.find_child("WorldNameInput", true, false) as LineEdit
	var submit := dialog.find_child("SubmitButton", true, false) as BaseButton
	if not _check(dialog.visible and name_input != null and submit != null,
			"Rename should open the library's shared name form"):
		return false
	name_input.text = "Willow Reach"
	await _activate_button(submit)
	if not await _wait_for_summary_name(_world_ids.standard, "Willow Reach"):
		return false
	var renamed := live_store.inspect_local(_world_ids.standard) as StoreScript.Result
	var renamed_hashes := _chunk_hashes(renamed.details.data.manifest) if renamed.ok else {}
	if not _check(renamed.ok and renamed.head.level_id == _world_ids.standard
			and renamed.head.revision_id != old_revision_id
			and renamed.head.generation == old_generation + 1
			and renamed.head.parent_revision_id == old_revision_id
			and renamed.head.display_name == "Willow Reach"
			and renamed_hashes == hashes_before_rename
			and DirAccess.dir_exists_absolute(_world_path(_world_ids.standard)),
			"rename should preserve UUID, directory and all chunk hashes while adding one revision"):
		return false
	_renamed_revision_id = renamed.head.revision_id
	_expected_hashes.standard = renamed_hashes
	return true


func _create_world_through_ui(world_name: String, size_id: int) -> String:
	var create_button := _view.find_child("CreateWorldButton", true, false) as BaseButton
	if create_button != null and not create_button.is_visible_in_tree():
		create_button = _view.find_child("EmptyCreateButton", true, false) as BaseButton
	if create_button == null or create_button.disabled:
		_check(false, "the ready library should expose Create")
		return ""
	await _activate_button(create_button)
	var dialog := _view.find_child("NameDialog", true, false) as Control
	var name_input := dialog.find_child("WorldNameInput", true, false) as LineEdit
	var submit := dialog.find_child("SubmitButton", true, false) as BaseButton
	if not _check(dialog.visible and name_input != null and submit != null,
			"Create should open the local world name and size form"):
		return ""
	if size_id != STANDARD_SIZE_ID:
		var size_button := dialog.find_child("TemplateSize_%d" % size_id, true, false) as BaseButton
		if not _check(size_button != null and not size_button.disabled,
				"the approved Small option should be selectable"):
			return ""
		await _activate_button(size_button)
	name_input.text = world_name
	await _activate_button(submit)
	var deadline := Time.get_ticks_msec() + STORE_WRITE_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		if not dialog.visible and _view.selected_world_id != "":
			var summary := _summary(_view.selected_world_id)
			if summary != null and summary.display_name == world_name:
				return _view.selected_world_id
		await process_frame
	_check(false, "Create should finish, read back, and select %s" % world_name)
	return ""


func _create_bad_worlds() -> bool:
	var library: Object = _menu.get("_local_world_library")
	for record: Dictionary in [
		{"key": "invalid", "name": "Invalid World"},
		{"key": "missing", "name": "Missing Revision"},
		{"key": "incompatible", "name": "Future Schema"},
	]:
		var result := library.create(str(record.name), SMALL_SIZE_ID) as Format.Result
		if not _check(result.ok, "create a typed %s test world through the live library" % record.key):
			return false
		var world_id := str(result.data.world_id)
		_world_ids[record.key] = world_id
		if record.key == "invalid" and not _write_bytes(_world_path(world_id).path_join("world.json"), "{".to_utf8_buffer()):
			return _check(false, "make one committed seed manifest unreadable")
		if record.key == "missing":
			_clear_directory(_world_path(world_id))
		if record.key == "incompatible" and not _write_future_schema(world_id):
			return _check(false, "make one seed use an unsupported schema version")
	return true


func _verify_bad_rows() -> bool:
	if not _check(_view.library_state == MyWorldsViewScript.LibraryState.READY
			and _view._entry_summaries.size() == 5,
			"My Worlds should keep two valid worlds beside three damaged entries"):
		return false
	for key: String in ["invalid", "missing", "incompatible"]:
		var summary := _summary(str(_world_ids[key]))
		var controls := _row_controls_for(str(_world_ids[key]))
		var play := controls.get("play") as BaseButton
		if not _check(summary != null and not summary.can_open and not summary.can_rename
				and not summary.status_text.strip_edges().is_empty()
				and play != null and play.disabled,
				"%s data should remain visible with a diagnostic and disabled actions" % key):
			return false
	if not _check(_summary(_world_ids.standard).can_open
			and _summary(_world_ids.small).can_open,
			"valid entries should remain launchable beside bad local data"):
		return false
	return true


func _verify_persisted_worlds() -> bool:
	var standard := _summary(_world_ids.standard)
	var small := _summary(_world_ids.small)
	if not _check(_view.library_state == MyWorldsViewScript.LibraryState.READY
			and _view._entry_summaries.size() == 2
			and standard != null and small != null,
			"a new process should rediscover both saved worlds while offline"):
		return false
	if not _check(standard.display_name == "Willow Reach"
			and standard.bounds_text == "128 × 128 m"
			and small.display_name == "Mossy Path"
			and small.bounds_text == "64 × 64 m",
			"restart should retain the renamed identity and both template sizes"):
		return false
	var store := Loader.local_revision_store()
	var standard_read := store.inspect_local(_world_ids.standard) as StoreScript.Result
	var small_read := store.inspect_local(_world_ids.small) as StoreScript.Result
	if not _check(standard_read.ok and small_read.ok,
			"the canonical store should read both worlds after process restart"):
		return false
	var standard_hashes := _chunk_hashes(standard_read.details.data.manifest)
	var small_hashes := _chunk_hashes(small_read.details.data.manifest)
	if not _check(standard_read.head.revision_id == _renamed_revision_id
			and standard_hashes == _expected_hashes.standard
			and small_hashes == _expected_hashes.small
			and small_read.head.generation == 0,
			"restart should retain the stable UUID, rename revision, independent edit and untouched peer"):
		return false
	var seed_hashes: Dictionary = _seed_hashes.standard
	return _check(standard_hashes["-1,-1"] != seed_hashes.get("-1,-1", "")
			and small_hashes == _seed_hashes.small
			and FileAccess.file_exists(_world_path(_world_ids.standard).path_join("world.json"))
			and FileAccess.file_exists(_world_path(_world_ids.small).path_join("world.json")),
			"each world should persist within its own UUID directory")


func _launch_and_return(world_id: String, expected_bounds: Dictionary, expected_cells: int) -> bool:
	if not await _wait_for_library_ready():
		return false
	if not _view.select_world(world_id):
		return _check(false, "select local UUID %s before Play" % world_id)
	var controls := _row_controls_for(world_id)
	var play := controls.get("play") as BaseButton
	if not _check(play != null and not play.disabled,
			"a compatible local world should expose Play"):
		return false
	await _activate_button(play)
	var world := await _wait_for_authored_world(_menu)
	if not _check(world != null and bool(world.call("is_publication_ready")),
			"My Worlds Play should publish the real authored world through #161"):
		return false
	var world_data: Dictionary = world.get("_world_data")
	var manifest: Dictionary = world_data.get("manifest", {})
	var chunks: Dictionary = world_data.get("chunks", {})
	if not _check(manifest.get("level_id") == world_id
			and manifest.get("bounds_cells") == expected_bounds
			and chunks.size() == expected_cells,
			"the loaded world should retain its UUID, signed bounds, and cell count"):
		return false
	var terrain := world.get("terrain") as Node3D
	var terrain_data: Object = terrain.get("data") if is_instance_valid(terrain) else null
	var regions: Array = terrain_data.call("get_regions_active") if terrain_data != null else []
	if not _check(terrain_data != null and regions.size() == expected_cells,
			"Terrain3D should activate the expected number of real regions"):
		return false
	var collision: Object = terrain.get("collision") if is_instance_valid(terrain) else null
	var runner: Node = world.get("runner")
	if not _check(collision != null and collision.has_method("build")
			and runner != null and runner.has_method("is_on_floor"),
			"the loaded terrain should own collision and the playable runner"):
		return false
	var grounded := false
	var ground_deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < ground_deadline:
		await physics_frame
		if bool(runner.call("is_on_floor")):
			grounded = true
			break
	if not _check(grounded, "Chibi should stand on the authored ground collision"):
		return false
	if world_id == _world_ids.standard:
		var loaded_cell: Dictionary = chunks[Vector2i(-1, -1)]
		var loaded_samples: Array = loaded_cell.get("height_samples_m", [])
		if not _check(_expected_hashes.standard.has("-1,-1")
				and loaded_samples.size() == 4096
				and loaded_samples[0] > 2.35,
				"the standard runtime should load only its saved heightfield edit"):
			return false
	else:
		var loaded_cell: Dictionary = chunks[Vector2i.ZERO]
		var loaded_samples: Array = loaded_cell.get("height_samples_m", [])
		if not _check(loaded_samples.size() == 4096 and is_equal_approx(loaded_samples[0], 2.35),
				"the independent small world should retain its unchanged starter terrain"):
			return false
	return await _return_to_atlas(world_id)


func _return_to_atlas(world_id: String) -> bool:
	var world := current_scene
	var runner: Object = world.get("runner") if is_instance_valid(world) else null
	var hud: CanvasLayer = runner.get("touch_hud") as CanvasLayer if runner != null else null
	if not _check(is_instance_valid(hud), "the local runner should expose its shared pause journal"):
		return false
	hud.call("set_menu_open", true)
	await process_frame
	var journal := hud.find_child("Journal", true, false) as Control
	if not _check(journal != null, "Pause should open the shared Journal"):
		return false
	journal.call("select_page", PauseJournalScript.Page.OPTIONS)
	await process_frame
	var return_button := journal.find_child("ReturnToAtlasButton", true, false) as BaseButton
	if not _check(return_button != null and return_button.text == "Return to Atlas",
			"local Pause Options should expose Return to Atlas"):
		return false
	await _activate_button(return_button)
	_menu = await _wait_for_title()
	if not _check(is_instance_valid(_menu), "Pause → Return to Atlas should return to Title"):
		return false
	if not await _wait_for_menu_idle(_menu) or not await _wait_for_atlas():
		return false
	_atlas = _menu.get_atlas_preview() as AtlasPreviewScript
	_view = _atlas.get_my_worlds_view() as MyWorldsViewScript
	if not await _wait_for_library_ready():
		return false
	return _check(_atlas.is_my_worlds_open()
			and _view.selected_world_id == world_id
			and _view.get_stable_focus_key() == "entry:%s:play" % world_id,
			"return should reopen My Worlds and restore the same UUID Play focus")


func _close_and_reopen_library() -> bool:
	if not await _wait_for_library_ready():
		return false
	var back := _view.find_child("BackButton", true, false) as BaseButton
	if back == null:
		return _check(false, "My Worlds should expose Back before a refresh")
	await _activate_button(back)
	if not await _wait_for_atlas():
		return false
	var opener := _atlas.get_node_or_null("DesignCanvas/MyWorldsButton") as BaseButton
	if opener == null:
		return _check(false, "Atlas should retain its My Worlds opener")
	await _activate_button(opener)
	return await _wait_for_library_ready()


func _wait_for_title() -> MainMenuScript:
	var deadline := Time.get_ticks_msec() + SCENE_LOAD_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == TITLE_SCENE_PATH:
			return current_scene as MainMenuScript
	return null


func _wait_for_menu_idle(menu: MainMenuScript) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		if not is_instance_valid(menu) or not bool(menu.get("_transitioning")):
			return is_instance_valid(menu)
		await process_frame
	return false


func _wait_for_atlas() -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(_menu):
			_atlas = _menu.get_atlas_preview() as AtlasPreviewScript
			if (is_instance_valid(_atlas) and _atlas.is_visible_in_tree()
					and not bool(_menu.get("_transitioning"))):
				return true
	return _check(false, "the normal Atlas transition should finish")


func _wait_for_library_ready() -> bool:
	var deadline := Time.get_ticks_msec() + STORE_WRITE_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(_atlas) and _atlas.is_my_worlds_open():
			_view = _atlas.get_my_worlds_view() as MyWorldsViewScript
			if (is_instance_valid(_view)
					and _view.library_state != MyWorldsViewScript.LibraryState.DISCOVERING):
				return _view.library_state == MyWorldsViewScript.LibraryState.READY
		await process_frame
	return _check(false, "My Worlds should finish its local discovery")


func _wait_for_summary_name(world_id: String, expected_name: String) -> bool:
	var deadline := Time.get_ticks_msec() + STORE_WRITE_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		var entry := _summary(world_id)
		if not _view.find_child("NameDialog", true, false).visible \
				and entry != null and entry.display_name == expected_name:
			return true
		await process_frame
	return _check(false, "the renamed entry should refresh as %s" % expected_name)


func _wait_for_authored_world(menu: MainMenuScript) -> Node:
	var deadline := Time.get_ticks_msec() + SCENE_LOAD_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene != menu \
				and current_scene.has_method("is_publication_ready"):
			while not bool(current_scene.call("is_publication_ready")) \
					and Time.get_ticks_msec() < deadline:
				await process_frame
			return current_scene if bool(current_scene.call("is_publication_ready")) else null
	return null


func _read_restart_marker() -> bool:
	var marker: Variant = _read_json(RESTART_MARKER)
	if not _check(marker is Dictionary and int(marker.get("version", -1)) == 1,
			"phase=reopen requires the marker written by phase=create"):
		return false
	_world_ids.standard = str(marker.get("standard_world_id", ""))
	_world_ids.small = str(marker.get("small_world_id", ""))
	_expected_hashes.standard = marker.get("standard_hashes", {})
	_expected_hashes.small = marker.get("small_hashes", {})
	_seed_hashes.standard = marker.get("standard_seed_hashes", {})
	_seed_hashes.small = marker.get("small_seed_hashes", {})
	_renamed_revision_id = str(marker.get("renamed_revision_id", ""))
	return _check(Format.is_canonical_uuid(_world_ids.standard)
			and Format.is_canonical_uuid(_world_ids.small)
			and not _renamed_revision_id.is_empty(),
			"the restart marker should contain canonical world and revision identities")


func _write_restart_marker() -> void:
	var standard := Loader.local_revision_store().inspect_local(_world_ids.standard) as StoreScript.Result
	var small := Loader.local_revision_store().inspect_local(_world_ids.small) as StoreScript.Result
	if not _check(standard.ok and small.ok,
			"read both finished worlds before writing the restart marker"):
		return
	_expected_hashes.standard = _chunk_hashes(standard.details.data.manifest)
	_expected_hashes.small = _chunk_hashes(small.details.data.manifest)
	var marker := {
		"version": 1,
		"standard_world_id": _world_ids.standard,
		"small_world_id": _world_ids.small,
		"renamed_revision_id": standard.head.revision_id,
		"standard_hashes": _expected_hashes.standard,
		"small_hashes": _expected_hashes.small,
		"standard_seed_hashes": _seed_hashes.standard,
		"small_seed_hashes": _seed_hashes.small,
	}
	var marker_dir := ProjectSettings.globalize_path("user://tests")
	if not DirAccess.dir_exists_absolute(marker_dir):
		DirAccess.make_dir_recursive_absolute(marker_dir)
	_write_bytes(RESTART_MARKER, JSON.stringify(marker).to_utf8_buffer())
	_renamed_revision_id = standard.head.revision_id
	_check(FileAccess.file_exists(RESTART_MARKER), "write exact UUID and chunk identities for offline reopen")


func _write_future_schema(world_id: String) -> bool:
	var manifest_path := _world_path(world_id).path_join("world.json")
	var manifest: Variant = _read_json(manifest_path)
	if not manifest is Dictionary:
		return false
	manifest["schema_version"] = 2
	return _write_bytes(manifest_path, JSON.stringify(manifest, "\t").to_utf8_buffer())


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var absolute_path := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute_path.get_base_dir()) \
			and DirAccess.make_dir_recursive_absolute(absolute_path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	file.close()
	return FileAccess.get_file_as_bytes(path) == bytes


func _authorize_terrain_fixture_transaction(operation: StringName, world_id: String) -> bool:
	return operation == &"save" and world_id == _world_ids.standard


func _clear_directory(path: String) -> void:
	var absolute_path := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute_path):
		return
	for file_name: String in DirAccess.get_files_at(absolute_path):
		DirAccess.remove_absolute(absolute_path.path_join(file_name))
	for directory_name: String in DirAccess.get_directories_at(absolute_path):
		_clear_directory(path.path_join(directory_name))
		DirAccess.remove_absolute(absolute_path.path_join(directory_name))


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _chunk_hashes(manifest: Dictionary) -> Dictionary:
	var result := {}
	for chunk_ref: Dictionary in manifest.get("chunks", []):
		var cell: Array = chunk_ref.get("cell", [])
		if cell.size() == 2:
			result["%d,%d" % [int(cell[0]), int(cell[1])]] = str(chunk_ref.get("sha256", ""))
	return result


func _copy_snapshot(data: Dictionary) -> Dictionary:
	var chunks: Dictionary = {}
	for cell: Variant in data.get("chunks", {}).keys():
		chunks[cell] = data.chunks[cell].duplicate(true)
	return {"manifest": data.manifest.duplicate(true), "chunks": chunks}


func _summary(world_id: String) -> MyWorldsViewScript.EntrySummary:
	if not is_instance_valid(_view):
		return null
	for summary: MyWorldsViewScript.EntrySummary in _view._entry_summaries:
		if summary.world_id == world_id:
			return summary
	return null


func _row_controls_for(world_id: String) -> Dictionary:
	if not is_instance_valid(_view):
		return {}
	var value: Variant = _view.get("_row_controls").get(world_id, {})
	return value if value is Dictionary else {}


func _world_path(world_id: String) -> String:
	return ProjectSettings.globalize_path(LOCAL_ROOT.path_join(world_id))


func _activate_button(button: BaseButton) -> void:
	if button == null or button.disabled:
		_check(false, "cannot activate a missing or disabled button")
		return
	if _mobile:
		var button_name := button.name
		var activations_before := _raw_touch_activation_count
		var callback := Callable(self, "_record_raw_touch_activation")
		button.pressed.connect(callback)
		await _tap_with_raw_touch(button)
		if is_instance_valid(button) and button.pressed.is_connected(callback):
			button.pressed.disconnect(callback)
		_check(_raw_touch_activation_count == activations_before + 1,
			"landscape raw touch should activate %s" % button_name)
	else:
		button.pressed.emit()
		await process_frame


func _tap_with_raw_touch(control: Control) -> void:
	control.grab_focus()
	if not await _wait_for_touch_layout(control):
		return
	# InputEventScreenTouch.position is in viewport coordinates. The global rect
	# omits canvas-layer and viewport transforms, which can diverge on native
	# high-DPI landscape exports. Use the transformed center of the control.
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = position
	press.pressed = true
	_touch_pointer.forward(root, press)
	await process_frame
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = position
	release.pressed = false
	_touch_pointer.forward(root, release)
	await process_frame


func _wait_for_touch_layout(control: Control) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return false
	var previous_transform := control.get_global_transform_with_canvas()
	var previous_size := control.size
	var stable_frames := 0
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline and stable_frames < 2:
		await process_frame
		if not is_instance_valid(control) or not control.is_visible_in_tree():
			return false
		var current_transform := control.get_global_transform_with_canvas()
		var current_size := control.size
		if _transforms_equal_approximately(current_transform, previous_transform) \
				and current_size.is_equal_approx(previous_size):
			stable_frames += 1
		else:
			stable_frames = 0
		previous_transform = current_transform
		previous_size = current_size
	return stable_frames >= 2


func _transforms_equal_approximately(left: Transform2D, right: Transform2D) -> bool:
	return left.x.is_equal_approx(right.x) \
		and left.y.is_equal_approx(right.y) \
		and left.origin.is_equal_approx(right.origin)


func _record_raw_touch_activation() -> void:
	_raw_touch_activation_count += 1


func _argument_value(args: PackedStringArray, key: String, fallback: String) -> String:
	var index := args.find(key)
	return str(args[index + 1]) if index >= 0 and index + 1 < args.size() else fallback


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
		return true
	_failures += 1
	push_error("FAIL: %s" % message)
	return false


func _finish() -> void:
	print("My Worlds real store: %d checks, mode=%s, result=%s" % [
		_checks, "landscape touch simulation" if _mobile else "desktop UI",
		"PASS" if _failures == 0 else "FAIL",
	])
	quit(1 if _failures > 0 else 0)
