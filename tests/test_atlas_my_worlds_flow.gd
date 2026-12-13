extends "res://tests/sandboxed_test.gd"

const Format := preload("res://addons/sh_world_format/world_format.gd")
const MainMenuScript := preload("res://ui/menu/scripts/main_menu.gd")
const AtlasPreviewScript := preload("res://ui/menu/atlas/atlas_preview.gd")
const LocalWorldLibraryScript := preload("res://features/world_library/local_world_library.gd")
const MyWorldsViewScript := preload("res://ui/menu/atlas/my_worlds/my_worlds_view.gd")
const PauseJournalScript := preload("res://ui/menu/journal/pause_journal.gd")
const WoodlandTemplate := preload("res://features/world_library/woodland_world_template.gd")
const Loader := preload("res://features/world_loading/authored_world_loader.gd")
const MenuTouchPointer := preload("res://ui/hud/menu_touch_pointer.gd")
const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const FIXTURE_ROOT := "res://tests/fixtures/authored_world"
const LOCAL_WORLD_ID := "9b92ecba-85bc-496e-b0cc-96dce0954e02"
const SECOND_WORLD_ID := "94a38c56-c848-4f4b-b1a4-9ed74a47a6ed"
const CREATED_WORLD_ID := "25cf3996-49d4-48e0-9b4d-81b3f99477e8"
const WORLD_LOAD_TIMEOUT_MSEC := 45000


class FakeLocalWorldLibrary extends "res://features/world_library/local_world_library.gd":
	const Format := preload("res://addons/sh_world_format/world_format.gd")
	const LibraryBase := preload("res://features/world_library/local_world_library.gd")

	var records: Array[Dictionary] = []
	var prepared_result: Format.Result
	var refresh_count := 0
	var create_count := 0
	var rename_count := 0
	var prepare_count := 0
	var last_prepared_world_id := ""
	var created_world_id := "25cf3996-49d4-48e0-9b4d-81b3f99477e8"

	func template_options() -> Array[Dictionary]:
		return WoodlandTemplate.size_options()

	func refresh() -> Format.Result:
		refresh_count += 1
		var entries: Array[LibraryBase.Entry] = []
		for record: Dictionary in records:
			var entry := LibraryBase.Entry.new()
			entry.world_id = str(record.get("world_id", ""))
			entry.display_name = str(record.get("display_name", ""))
			entry.bounds_text = str(record.get("bounds_text", "64 × 64 m"))
			entry.environment_text = str(record.get("environment_text", "Woodland"))
			entry.status_text = str(record.get("status_text", ""))
			entry.can_open = bool(record.get("can_open", true))
			entry.can_rename = bool(record.get("can_rename", true))
			entries.append(entry)
		return Format.Result.success({"entries": entries})

	func create(world_name: String, size_id: int) -> Format.Result:
		create_count += 1
		if size_id < 0 or size_id >= WoodlandTemplate.size_options().size():
			return Format.Result.failure(&"invalid_template_size", "Invalid template size.")
		records.append({
			"world_id": created_world_id,
			"display_name": world_name,
			"bounds_text": "64 × 64 m" if size_id == 0 else "128 × 128 m",
			"environment_text": "Woodland",
			"can_open": true,
			"can_rename": true,
		})
		return Format.Result.success({"world_id": created_world_id})

	func rename(world_id: String, new_name: String) -> Format.Result:
		rename_count += 1
		for record: Dictionary in records:
			if str(record.get("world_id", "")) == world_id:
				record["display_name"] = new_name
				return Format.Result.success({"world_id": world_id})
		return Format.Result.failure(&"world_not_found", "The selected world was not found.")

	func prepare_launch(world_id: String) -> Format.Result:
		prepare_count += 1
		last_prepared_world_id = world_id
		return prepared_result

	func user_message(code: StringName) -> String:
		if code == &"source_unavailable":
			return "This world is unavailable. Your current world is unchanged. Try again."
		if code == &"stale_head":
			return "This world changed while opening. Refresh and try again."
		return "This local world could not be opened. Try again."


var _touch_pointer := MenuTouchPointer.new()
var _checks := 0
var _failures := 0
var _mobile := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> int:
	_mobile = OS.get_cmdline_user_args().has("--mobile-menu")
	root.size = Vector2i(844, 390) if _mobile else Vector2i(1280, 720)
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	var startup_scene := str(ProjectSettings.get_setting("application/run/main_scene"))
	if not _check(change_scene_to_file(startup_scene) == OK, "the configured startup scene should open"):
		return _finish()
	var menu := await _wait_for_title()
	if not _check(is_instance_valid(menu), "startup should reach the normal Title scene"):
		return _finish()

	var library := FakeLocalWorldLibrary.new()
	library.records = [
		{
			"world_id": LOCAL_WORLD_ID,
			"display_name": "Willow Bend",
			"bounds_text": "128 × 128 m",
			"environment_text": "Woodland",
			"can_open": true,
			"can_rename": true,
		},
		{
			"world_id": SECOND_WORLD_ID,
			"display_name": "Mossy Path",
			"bounds_text": "64 × 64 m",
			"environment_text": "Woodland",
			"can_open": true,
			"can_rename": true,
		},
	]
	var play := menu.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	await _activate_button(play)
	if not await _wait_for_menu_idle(menu):
		return _finish()
	var atlas := menu.get_atlas_preview() as AtlasPreviewScript
	var my_worlds_button := atlas.get_node_or_null("DesignCanvas/MyWorldsButton") as BaseButton
	if not _check(atlas != null and my_worlds_button != null,
			"normal Title → Play should show Atlas with its My Worlds opener"):
		return _finish()
	await _activate_button(my_worlds_button)
	var view := atlas.get_my_worlds_view() as MyWorldsViewScript
	if not _check(atlas.is_my_worlds_open()
			and view.library_state == MyWorldsViewScript.LibraryState.READY
			and view._entry_summaries.is_empty()
			and view.find_child("EmptyTitle", true, false) != null,
			"normal startup should bind an empty, readable local revision library"):
		return _finish()
	menu.set_local_world_library(library)
	await process_frame
	if not _check(view.library_state == MyWorldsViewScript.LibraryState.READY,
			"the injected local library should refresh the open My Worlds view"):
		return _finish()
	if not _check(view.selected_world_id == LOCAL_WORLD_ID and library.refresh_count == 1,
			"the first local UUID should be selected from a single library refresh"):
		return _finish()

	var create_button := view.find_child("CreateWorldButton", true, false) as BaseButton
	await _activate_button(create_button)
	var dialog := view.find_child("NameDialog", true, false) as Control
	var name_input := dialog.find_child("WorldNameInput", true, false) as LineEdit
	var submit_button := dialog.find_child("SubmitButton", true, false) as BaseButton
	if not _check(dialog.visible and name_input != null and submit_button != null,
			"Create should open the shared name dialog"):
		return _finish()
	name_input.text = "Clover Field"
	await _activate_button(submit_button)
	if not _check(library.create_count == 1 and view.selected_world_id == CREATED_WORLD_ID,
			"Create should call the typed library API and retain the created UUID"):
		return _finish()
	if not _check(library.refresh_count == 2 and not dialog.visible,
			"a successful create should refresh once and close the dialog"):
		return _finish()

	var created_actions := _entry_actions(view, CREATED_WORLD_ID)
	var rename_button := created_actions.get("rename") as BaseButton
	await _activate_button(rename_button)
	name_input = dialog.find_child("WorldNameInput", true, false) as LineEdit
	submit_button = dialog.find_child("SubmitButton", true, false) as BaseButton
	if not _check(dialog.visible and name_input != null and submit_button != null,
			"Rename should reuse the shared name dialog"):
		return _finish()
	name_input.text = "Clover Hollow"
	await _activate_button(submit_button)
	var summaries: Dictionary = view.get("_entries_by_id")
	var renamed_summary := summaries.get(CREATED_WORLD_ID) as MyWorldsViewScript.EntrySummary
	if not _check(library.rename_count == 1 and library.refresh_count == 3
			and renamed_summary != null and renamed_summary.display_name == "Clover Hollow"
			and view.selected_world_id == CREATED_WORLD_ID,
			"Rename should refresh the same UUID and preserve selection"):
		return _finish()

	var library_back := view.find_child("BackButton", true, false) as BaseButton
	await _activate_button(library_back)
	await process_frame
	if not _check(not atlas.is_my_worlds_open()
			and StringName(atlas.get("selected_destination_id")) == &"rooftop_gym"
			and my_worlds_button.has_focus(),
			"My Worlds Back should close the overlay and retain the selected official Atlas pin"):
		return _finish()

	await _activate_button(my_worlds_button)
	view = atlas.get_my_worlds_view() as MyWorldsViewScript
	view.select_world(LOCAL_WORLD_ID)
	var first_actions := _entry_actions(view, LOCAL_WORLD_ID)
	var local_play := first_actions.get("play") as BaseButton
	local_play.grab_focus()
	library.prepared_result = Format.Result.failure(&"source_unavailable", "private read failure")
	await _activate_button(local_play)
	if not await _wait_for_menu_idle(menu):
		return _finish()
	_check(current_scene == menu, "failed local preparation should preserve the current Title scene")
	_check(atlas.is_my_worlds_open(), "failed local preparation should preserve the My Worlds overlay")
	_check(library.prepare_count == 1, "failed local preparation should call the library once")
	var launch_error_message := str(view.get("_launch_error_message"))
	_check(not launch_error_message.strip_edges().is_empty()
			and not launch_error_message.contains("private read failure"),
			"failed local preparation should show safe copy without diagnostic details")
	_check(view.get_stable_focus_key() == "entry:%s:play" % LOCAL_WORLD_ID,
		"failed local preparation should restore the selected world's Play focus key")
	if _failures > 0:
		return _finish()

	var refreshes_before_stale_launch := library.refresh_count
	library.prepared_result = Format.Result.failure(&"stale_head", "the observed head changed")
	var stale_actions := _entry_actions(view, LOCAL_WORLD_ID)
	local_play = stale_actions.get("play") as BaseButton
	await _activate_button(local_play)
	if not await _wait_for_menu_idle(menu):
		return _finish()
	_check(library.refresh_count == refreshes_before_stale_launch + 1,
		"a stale local launch should refresh the committed head before showing its failure")
	_check(view.selected_world_id == LOCAL_WORLD_ID
			and view.get_stable_focus_key() == "entry:%s:play" % LOCAL_WORLD_ID
			and str(view.get("_launch_error_message")).contains("changed while opening"),
			"a refreshed valid head should keep the same world selected and retryable")
	if _failures > 0:
		return _finish()

	var prepared_fixture := _copy_and_prepare_fixture()
	if not _check(prepared_fixture != null and prepared_fixture.ok,
			"the shared #161 loader should prepare the local integration fixture (%s: %s)"
			% [str(prepared_fixture.code) if prepared_fixture != null else "null",
			str(prepared_fixture.detail) if prepared_fixture != null else "no result"]):
		return _finish()
	library.prepared_result = prepared_fixture
	var retry_actions := _entry_actions(view, LOCAL_WORLD_ID)
	local_play = retry_actions.get("play") as BaseButton
	await _activate_button(local_play)
	var world := await _wait_for_authored_world(menu)
	if not _check(world != null and world.has_method("return_to_atlas"),
			"retry through the same launch path should publish the authored world"):
		return _finish()
	var runner: Object = world.get("runner")
	var hud: CanvasLayer = runner.get("touch_hud") as CanvasLayer if is_instance_valid(runner) else null
	if not _check(is_instance_valid(hud)
			and StringName(hud.get("pause_atlas_return_destination")) == StringName(LOCAL_WORLD_ID),
			"the staged local runner should receive its stable UUID return route"):
		return _finish()

	hud.call("set_menu_open", true)
	await process_frame
	var journal: Control = hud.find_child("Journal", true, false) as Control
	if not _check(journal != null and bool(hud.get("menu_open")),
			"Pause should open the shared journal"):
		return _finish()
	journal.call("select_page", PauseJournalScript.Page.OPTIONS)
	await process_frame
	var return_button := journal.find_child("ReturnToAtlasButton", true, false) as BaseButton
	if not _check(return_button != null and return_button.text == "Return to Atlas",
			"local pause Options should expose the Atlas return action"):
		return _finish()
	await _activate_button(return_button)
	var returned_menu := await _wait_for_title()
	if not _check(is_instance_valid(returned_menu),
			"Pause → Options → Return to Atlas should return to Title"):
		return _finish()
	if not await _wait_for_menu_idle(returned_menu):
		return _finish()
	var returned_atlas := returned_menu.get_atlas_preview() as AtlasPreviewScript
	if not _check(returned_atlas != null and returned_atlas.is_my_worlds_open(),
			"the return route should reopen the local library after the Atlas transition"):
		return _finish()
	returned_menu.set_local_world_library(library)
	var returned_view := returned_atlas.get_my_worlds_view() as MyWorldsViewScript
	await process_frame
	if not _check(returned_view.selected_world_id == LOCAL_WORLD_ID
			and returned_view.get_stable_focus_key() == "entry:%s:play" % LOCAL_WORLD_ID,
			"the UUID route should select and focus the same local entry after return"):
		return _finish()

	print("My Worlds flow: %d checks, mode=%s, result=%s" % [
		_checks, "landscape touch simulation" if _mobile else "desktop UI", "PASS" if _failures == 0 else "FAIL",
	])
	return _finish()


func _wait_for_title() -> MainMenuScript:
	var deadline := Time.get_ticks_msec() + WORLD_LOAD_TIMEOUT_MSEC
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


func _wait_for_authored_world(menu: MainMenuScript) -> Node:
	var deadline := Time.get_ticks_msec() + WORLD_LOAD_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene != menu and current_scene.has_method("return_to_atlas"):
			while not bool(current_scene.call("is_publication_ready")) \
					and Time.get_ticks_msec() < deadline:
				await process_frame
			return current_scene if bool(current_scene.call("is_publication_ready")) else null
	return null


func _copy_and_prepare_fixture() -> Format.Result:
	var manifest_path := FIXTURE_ROOT.path_join("world.json")
	if not FileAccess.file_exists(manifest_path):
		return null
	var fixture_target := "user://authored_worlds/menu_flow_%d" % OS.get_process_id()
	var fixture_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not fixture_manifest is Dictionary:
		return null
	for chunk: Dictionary in fixture_manifest.get("chunks", []):
		var relative_path := str(chunk.get("file", ""))
		var bytes := FileAccess.get_file_as_bytes(FIXTURE_ROOT.path_join(relative_path))
		var absolute_path := ProjectSettings.globalize_path(fixture_target.path_join(relative_path))
		DirAccess.make_dir_recursive_absolute(absolute_path.get_base_dir())
		var output := FileAccess.open(absolute_path, FileAccess.WRITE)
		if output == null:
			return null
		output.store_buffer(bytes)
		output.close()
	var manifest_bytes := FileAccess.get_file_as_bytes(manifest_path)
	var absolute_manifest := ProjectSettings.globalize_path(fixture_target.path_join("world.json"))
	DirAccess.make_dir_recursive_absolute(absolute_manifest.get_base_dir())
	var manifest_output := FileAccess.open(absolute_manifest, FileAccess.WRITE)
	if manifest_output == null:
		return null
	manifest_output.store_buffer(manifest_bytes)
	manifest_output.close()
	return Loader.prepare_local(fixture_target)


func _entry_actions(view: Control, world_id: String) -> Dictionary:
	var rows: Dictionary = view.get("_row_controls")
	var actions: Variant = rows.get(world_id, {})
	return actions if actions is Dictionary else {}


func _activate_button(button: BaseButton) -> void:
	if button == null or button.disabled:
		return
	if _mobile:
		await _tap_with_raw_touch(button)
	else:
		button.pressed.emit()
		await process_frame


func _tap_with_raw_touch(control: Control) -> void:
	var position := control.get_global_rect().get_center()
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


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % description)
		return true
	_failures += 1
	push_error("FAIL: %s" % description)
	return false


func _finish() -> int:
	var exit_code := 1 if _failures > 0 else 0
	quit(exit_code)
	return exit_code
