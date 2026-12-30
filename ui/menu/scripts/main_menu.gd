extends Control

const DESIGN_SIZE := Vector2(1280, 720)
const TRANSITION_DURATION := 0.30
const ATLAS_PREVIEW_SCENE := preload("res://ui/menu/atlas/atlas_preview.tscn")
const OPTIONS_SCENE := preload("res://ui/menu/options/options.tscn")
const OptionsBook := preload("res://ui/menu/options/options.gd")
const SettingsStore := preload("res://settings/game_settings.gd")
const CLOUD_TRANSITION_SCRIPT := preload("res://ui/menu/atlas/atlas_cloud_transition.gd")
const IntroLoad := preload("res://features/hollow/intro_load.gd")
const StoryEntry := preload("res://features/hollow/story_entry.gd")
const SafeArea := preload("res://ui/layout/safe_area.gd")
const AtlasCatalog := preload("res://ui/menu/atlas/atlas_catalog.gd")
const RunnerAppearance := preload("res://features/runner/appearance/runner_appearance.gd")
const AuthoredWorldLoader := preload("res://features/world_loading/authored_world_loader.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const LocalWorldLibraryScript := preload("res://features/world_library/local_world_library.gd")
const MyWorldsViewScript := preload("res://ui/menu/atlas/my_worlds/my_worlds_view.gd")
const MOBILE_CROP_TOP_FRACTION := 0.10
static var _pending_atlas_return_destination: StringName = &""
static var _pending_atlas_return_notice := ""


class TransitionRevealOwner extends Node:
	const ROOFTOP_SCENE_PATH := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
	const RooftopGymController := preload("res://levels/rooftop_gym/scripts/rooftop_gym_controller.gd")
	const FIRST_FRAME_TIMEOUT_MSEC := 2500
	const WARMUP_FRAME_TIMEOUT_MSEC := 1000
	var transition_layer: CanvasLayer
	var target_scene_path := ""
	var _cancelled := false
	var _rooftop_controller: RooftopGymController
	var _covered_intro: Node
	var _eye_warmup_face: Node
	var _drawn_frames := 0

	func begin_after_scene_change(scene_path: String) -> void:
		target_scene_path = scene_path
		call_deferred("_reveal_after_first_scene_frame")

	func _reveal_after_first_scene_frame() -> void:
		var scene_tree := get_tree()
		if scene_tree == null:
			queue_free()
			return
		if DisplayServer.get_name() == "headless":
			await scene_tree.process_frame
		elif target_scene_path == ROOFTOP_SCENE_PATH and RenderingServer.get_current_rendering_method() == "mobile":
			RenderingServer.frame_post_draw.connect(_on_frame_drawn)
			_rooftop_controller = await _wait_for_rooftop(scene_tree)
			if is_instance_valid(_rooftop_controller):
				await _warm_rooftop_eye_fade(scene_tree)
			RenderingServer.frame_post_draw.disconnect(_on_frame_drawn)
		else:
			await RenderingServer.frame_post_draw
			if target_scene_path == IntroLoad.INTRO and _cover_is_available() and not _cancelled:
				await _prepare_intro(scene_tree)
		_bind_rooftop(scene_tree)
		if is_instance_valid(transition_layer):
			if target_scene_path == ROOFTOP_SCENE_PATH:
				_emit_timing_mark(&"rooftop_cloud_reveal_started")
			await transition_layer.call("reveal")
			if target_scene_path == ROOFTOP_SCENE_PATH:
				_emit_timing_mark(&"rooftop_cloud_reveal_finished")
			_finish_rooftop_preparation()
			if is_instance_valid(transition_layer):
				transition_layer.queue_free()
		else:
			_finish_rooftop_preparation()
		queue_free()

	func _on_frame_drawn() -> void:
		_drawn_frames += 1

	# Wait for the actual Act I root, after the first cloud-covered draw.
	# A saved game is already on the far bank and needs none of these steps.
	func _prepare_intro(scene_tree: SceneTree) -> void:
		var intro := scene_tree.current_scene
		if not is_instance_valid(intro) or intro.scene_file_path != target_scene_path \
				or not intro.has_method("prepare_covered_bank") or intro.get("phase") != &"ride":
			return
		var deadline := Time.get_ticks_msec() + FIRST_FRAME_TIMEOUT_MSEC
		_covered_intro = intro
		transition_layer.tree_exiting.connect(_finish_intro_preparation, CONNECT_ONE_SHOT)
		RenderingServer.frame_post_draw.connect(_on_frame_drawn)
		await scene_tree.process_frame
		for part in 3:
			if _cancelled or not is_instance_valid(_covered_intro) or scene_tree.current_scene != intro \
					or not _cover_is_available() or Time.get_ticks_msec() >= deadline:
				break
			if not intro.call("prepare_covered_bank", part):
				break
			if not await _wait_for_draws(scene_tree, intro, 1, deadline):
				break
		_finish_intro_preparation()
		if RenderingServer.frame_post_draw.is_connected(_on_frame_drawn):
			RenderingServer.frame_post_draw.disconnect(_on_frame_drawn)

	func _finish_intro_preparation() -> void:
		if is_instance_valid(_covered_intro):
			_covered_intro.call("finish_covered_bank")
		_covered_intro = null

	func _wait_for_rooftop(scene_tree: SceneTree) -> RooftopGymController:
		var deadline := Time.get_ticks_msec() + FIRST_FRAME_TIMEOUT_MSEC
		while Time.get_ticks_msec() < deadline and not _cancelled:
			if not _cover_is_available():
				return null
			var rooftop := scene_tree.current_scene as RooftopGymController
			if rooftop != null and rooftop.scene_file_path == ROOFTOP_SCENE_PATH:
				if await _wait_for_draws(scene_tree, rooftop, 1, deadline):
					return rooftop
				return null
			await scene_tree.process_frame
		return null

	func _cover_is_available() -> bool:
		return is_instance_valid(transition_layer) and bool(transition_layer.call("is_covered"))

	func _wait_for_draws(scene_tree: SceneTree, target: Node, count: int, deadline: int) -> bool:
		var start := _drawn_frames
		while _drawn_frames - start < count:
			if _cancelled or not is_instance_valid(target) or scene_tree.current_scene != target \
					or not _cover_is_available() or Time.get_ticks_msec() >= deadline:
				return false
			await scene_tree.process_frame
		return true

	func _warm_rooftop_eye_fade(scene_tree: SceneTree) -> void:
		await scene_tree.process_frame
		if not is_instance_valid(_rooftop_controller) or scene_tree.root.get_viewport().get_camera_3d() == null:
			return
		_eye_warmup_face = _rooftop_controller.get_node_or_null("Player/Chibi/HeroFace")
		if _eye_warmup_face == null:
			return
		_eye_warmup_face.call("set_expression", "blink")
		await _wait_for_draws(scene_tree, _rooftop_controller, 2, Time.get_ticks_msec() + WARMUP_FRAME_TIMEOUT_MSEC)
		_end_eye_warmup()

	func _end_eye_warmup() -> void:
		if is_instance_valid(_eye_warmup_face):
			_eye_warmup_face.call("clear_expression_override")
		_eye_warmup_face = null

	func _bind_rooftop(scene_tree: SceneTree) -> void:
		if target_scene_path == ROOFTOP_SCENE_PATH and is_instance_valid(scene_tree):
			var rooftop := scene_tree.current_scene as RooftopGymController
			if is_instance_valid(rooftop) and rooftop.scene_file_path == ROOFTOP_SCENE_PATH:
				_rooftop_controller = rooftop

	func _finish_rooftop_preparation() -> void:
		if not is_instance_valid(_rooftop_controller):
			_bind_rooftop(get_tree())
		if is_instance_valid(_rooftop_controller):
			_rooftop_controller.finish_covered_load_preparation()
		_rooftop_controller = null

	func _emit_timing_mark(event_name: StringName) -> void:
		if OS.is_debug_build():
			print("CHIBI_PERF_MARK,%s,%d" % [event_name, Time.get_ticks_usec()])

	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			_cancelled = true

	func _exit_tree() -> void:
		if RenderingServer.frame_post_draw.is_connected(_on_frame_drawn):
			RenderingServer.frame_post_draw.disconnect(_on_frame_drawn)
		_finish_intro_preparation()
		_finish_rooftop_preparation()
		_end_eye_warmup()


var _pointer := preload("res://ui/hud/menu_touch_pointer.gd").new()
var _atlas_preview: Control
var _pending_session_notice := ""
var _transitioning := false
var _intro_load := IntroLoad.new()
var _intro_cloud: CanvasLayer
var _lan_session: Node
var _lan_connection_state: StringName = &"disconnected"
var _lan_connection_reason: StringName = &""
var _join_flow_pending := false
var _join_attempt_owned := false
static var _last_join_address := ""
var _local_world_library: LocalWorldLibraryScript
var _my_worlds_requested_selection_id := ""

@onready var artwork_canvas: Control = $ArtworkCanvas
@onready var title_art: Control = $ArtworkCanvas/TitleArt
@onready var title_controls: Control = $ArtworkCanvas/TitleControls
@onready var backdrop: TextureRect = $Backdrop


func _exit_tree() -> void:
	# A direct ResourceLoader.load cannot be cancelled. Discard its
	# result before freeing the menu, including on a mid-load quit.
	_intro_load.finish()
	if is_instance_valid(_intro_cloud):
		_intro_cloud.queue_free()
	_intro_cloud = null


func _ready() -> void:
	# Returning to the Atlas ends the active adventure binding. A new LAN
	# admission will bind the host again before opening the destination.
	var identity := get_node_or_null(^"/root/AdventureIdentity")
	if identity != null:
		identity.clear_guest_adventure()
		identity.set_practice(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_bind_lan_session()
	if _local_world_library == null:
		_local_world_library = _new_production_local_world_library()
	if OS.get_cmdline_user_args().has("--mobile-menu"):
		get_window().title = "Strawberry Hollow · Mobile preview"
	resized.connect(_fit_canvas)
	get_viewport().size_changed.connect(_fit_canvas)
	SafeArea.watch(self, _fit_canvas)
	_fit_canvas()
	title_controls.connect("play_requested", _open_atlas)
	title_controls.connect("options_requested", _open_options)
	var return_destination := _pending_atlas_return_destination
	_pending_session_notice = _pending_atlas_return_notice
	_pending_atlas_return_destination = &""
	_pending_atlas_return_notice = ""
	if not return_destination.is_empty():
		_open_atlas(return_destination)


static func request_atlas_return(destination_id: StringName, notice: String = "") -> void:
	destination_id = AtlasCatalog.canonical_destination_id(destination_id)
	var catalog := AtlasCatalog.new()
	catalog.read_catalog()
	var is_curated_destination := catalog.destinations.has(destination_id)
	var is_local_world := WorldFormat.is_canonical_uuid(String(destination_id))
	_pending_atlas_return_destination = destination_id if is_curated_destination or is_local_world else catalog.default_id
	_pending_atlas_return_notice = notice


static func cancel_atlas_return() -> void:
	_pending_atlas_return_destination = &""
	_pending_atlas_return_notice = ""


## Public access for app-root overlays that survive gameplay scene replacement.
func get_atlas_preview() -> Control:
	return _atlas_preview


## Inject a library adapter for tests or alternate entry roots. Passing null
## restores the production adapter backed by the shared loader and local store.
func set_local_world_library(library: LocalWorldLibraryScript) -> void:
	_local_world_library = library if is_instance_valid(library) else _new_production_local_world_library()
	if _is_my_worlds_open():
		_refresh_my_worlds_view()


func show_atlas_session_notice(message: String) -> void:
	var clean_message := message.strip_edges()
	if clean_message.is_empty():
		return
	if is_instance_valid(_atlas_preview) and _atlas_preview.is_inside_tree():
		_atlas_preview.call("show_session_notice", clean_message)
	else:
		_pending_session_notice = clean_message


func _fit_canvas() -> void:
	var bounds := get_viewport().get_visible_rect()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var mobile_layout := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")
	title_art.size = DESIGN_SIZE
	var aspect_ratio := bounds.size.x / bounds.size.y
	var wide_mobile := mobile_layout and aspect_ratio > DESIGN_SIZE.x / DESIGN_SIZE.y
	var fit_scale := maxf(bounds.size.x / DESIGN_SIZE.x, bounds.size.y / DESIGN_SIZE.y) if wide_mobile else minf(bounds.size.x / DESIGN_SIZE.x, bounds.size.y / DESIGN_SIZE.y)
	title_art.scale = Vector2.ONE * fit_scale
	title_art.position = bounds.get_center() - DESIGN_SIZE * fit_scale * 0.5
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	if wide_mobile:
		var vertical_crop := maxf(0.0, DESIGN_SIZE.y * fit_scale - bounds.size.y)
		title_art.position.y = bounds.position.y - vertical_crop * MOBILE_CROP_TOP_FRACTION
		backdrop.hide()
		title_controls.call("set_wide_cover_layout", true)
		title_controls.call("set_lower_decoration_band", Rect2())
	else:
		backdrop.show()
		title_controls.call("set_wide_cover_layout", false)
		var frame_rect := Vector4(
			(title_art.position.x - bounds.position.x) / bounds.size.x,
			(title_art.position.y - bounds.position.y) / bounds.size.y,
			DESIGN_SIZE.x * fit_scale / bounds.size.x,
			DESIGN_SIZE.y * fit_scale / bounds.size.y
		)
		var backdrop_material := backdrop.material as ShaderMaterial
		backdrop_material.set_shader_parameter("fitted_art_rect", frame_rect)
		backdrop_material.set_shader_parameter("viewport_size", bounds.size)
		var art_bottom := title_art.position.y + DESIGN_SIZE.y * fit_scale
		var band_top := clampf(art_bottom, bounds.position.y, bounds.end.y)
		title_controls.call(
			"set_lower_decoration_band",
			Rect2(Vector2(bounds.position.x, band_top), Vector2(bounds.size.x, bounds.end.y - band_top))
		)
	title_controls.call("fit_to_visible_area")
	if is_instance_valid(_atlas_preview):
		_atlas_preview.call("fit_to_visible_area")


func _open_options() -> void:
	if _transitioning or is_instance_valid(_atlas_preview) or not title_controls.visible:
		return
	var options := OPTIONS_SCENE.instantiate() as OptionsBook
	options.compact = bool(title_controls.get("mobile_layout"))
	options.settings = get_node("/root/GameSettings") as SettingsStore
	title_art.hide()
	title_controls.hide()
	options.back_requested.connect(_close_options.bind(options))
	add_child(options)


func _close_options(options: Control) -> void:
	options.hide()
	options.queue_free()
	title_art.show()
	title_controls.show()
	title_controls.get_node("OptionsButton").grab_focus.call_deferred()


func _open_atlas(destination_id: StringName = &"") -> void:
	if _transitioning or is_instance_valid(_atlas_preview):
		return
	var returning_to_local_world := WorldFormat.is_canonical_uuid(String(destination_id))
	_transitioning = true
	_atlas_preview = ATLAS_PREVIEW_SCENE.instantiate() as Control
	_atlas_preview.modulate.a = 0.0
	_atlas_preview.connect("back_requested", _return_to_title)
	_atlas_preview.connect("launch_requested", _launch_scene)
	_atlas_preview.connect("world_launch_requested", _launch_world)
	_atlas_preview.connect("my_worlds_opened", _on_my_worlds_opened)
	_atlas_preview.connect("join_requested", _on_join_requested)
	_atlas_preview.connect("join_cancelled", _on_join_cancelled)
	_atlas_preview.connect("continue_guest_requested", _continue_guest_session)
	add_child(_atlas_preview)
	_push_lan_state_to_atlas()
	if not _pending_session_notice.is_empty():
		_atlas_preview.call("show_session_notice", _pending_session_notice)
		_pending_session_notice = ""
	var offered_story := StoryEntry.offer(_atlas_preview, destination_id)
	if not destination_id.is_empty() and not returning_to_local_world:
		_atlas_preview.call("_set_selected_destination", destination_id)
	_atlas_preview.call("set_interaction_enabled", false)
	_atlas_preview.call("fit_to_visible_area")
	var tween := create_tween().set_parallel(true)
	tween.tween_property(title_art, "modulate:a", 0.0, TRANSITION_DURATION)
	tween.tween_property(title_controls, "modulate:a", 0.0, TRANSITION_DURATION)
	tween.tween_property(_atlas_preview, "modulate:a", 1.0, TRANSITION_DURATION)
	await tween.finished
	if not is_instance_valid(_atlas_preview):
		return
	title_art.hide()
	title_controls.hide()
	title_art.modulate.a = 1.0
	title_controls.modulate.a = 1.0
	_atlas_preview.modulate.a = 1.0
	_transitioning = false
	_atlas_preview.call("set_interaction_enabled", true)
	if returning_to_local_world:
		_atlas_preview.call("open_my_worlds", String(destination_id))
		var local_view := _my_worlds_view()
		if is_instance_valid(local_view):
			local_view.focus_stable_key("entry:%s:play" % String(destination_id))
	elif not offered_story or not StoryEntry.focus_postcard(_atlas_preview):
		_atlas_preview.call("focus_back")


func _return_to_title() -> void:
	if _transitioning or not is_instance_valid(_atlas_preview):
		return
	_transitioning = true
	_atlas_preview.call("set_interaction_enabled", false)
	title_art.show()
	title_controls.show()
	title_art.modulate.a = 0.0
	title_controls.modulate.a = 0.0
	var preview := _atlas_preview
	var tween := create_tween().set_parallel(true)
	tween.tween_property(title_art, "modulate:a", 1.0, TRANSITION_DURATION)
	tween.tween_property(title_controls, "modulate:a", 1.0, TRANSITION_DURATION)
	tween.tween_property(preview, "modulate:a", 0.0, TRANSITION_DURATION)
	await tween.finished
	if is_instance_valid(preview):
		preview.hide()
		preview.queue_free()
	_atlas_preview = null
	_transitioning = false
	title_controls.get_node("PlayButton").grab_focus.call_deferred()


func _on_my_worlds_opened(selected_world_id: String) -> void:
	_my_worlds_requested_selection_id = selected_world_id.strip_edges()
	var view := _my_worlds_view()
	if not is_instance_valid(view):
		return
	if not view.open_world_requested.is_connected(_launch_local_world):
		view.open_world_requested.connect(_launch_local_world)
	if not view.create_world_requested.is_connected(_create_local_world):
		view.create_world_requested.connect(_create_local_world)
	if not view.rename_world_requested.is_connected(_rename_local_world):
		view.rename_world_requested.connect(_rename_local_world)
	if not view.retry_requested.is_connected(_retry_my_worlds):
		view.retry_requested.connect(_retry_my_worlds)
	_refresh_my_worlds_view()


func _my_worlds_view() -> MyWorldsViewScript:
	if not is_instance_valid(_atlas_preview) or not _atlas_preview.has_method("get_my_worlds_view"):
		return null
	return _atlas_preview.call("get_my_worlds_view") as MyWorldsViewScript


func _is_my_worlds_open() -> bool:
	return is_instance_valid(_atlas_preview) and _atlas_preview.has_method("is_my_worlds_open") \
		and bool(_atlas_preview.call("is_my_worlds_open"))


func _refresh_my_worlds_view() -> void:
	var view := _my_worlds_view()
	if not is_instance_valid(view) or not is_instance_valid(_local_world_library):
		return
	view.set_template_options(_local_world_library.template_options())
	var result: WorldFormat.Result = _local_world_library.refresh()
	if not result.ok:
		view.set_discovery_unavailable(_local_world_user_message(result.code))
		return
	var entries: Array[MyWorldsViewScript.EntrySummary] = []
	for source_entry: LocalWorldLibraryScript.Entry in result.data.get("entries", []):
		var entry := MyWorldsViewScript.EntrySummary.new()
		entry.world_id = source_entry.world_id
		entry.display_name = source_entry.display_name
		entry.bounds_text = source_entry.bounds_text
		entry.environment_text = source_entry.environment_text
		entry.status_text = source_entry.status_text
		entry.can_open = source_entry.can_open
		entry.can_rename = source_entry.can_rename
		entries.append(entry)
	view.set_world_entries(entries)
	if not _my_worlds_requested_selection_id.is_empty() \
			and view.select_world(_my_worlds_requested_selection_id):
		view.focus_stable_key("entry:%s:play" % _my_worlds_requested_selection_id)


func _retry_my_worlds() -> void:
	var view := _my_worlds_view()
	if is_instance_valid(view):
		view.set_library_loading()
	_refresh_my_worlds_view()


func _create_local_world(world_name: String, size_id: int) -> void:
	var view := _my_worlds_view()
	if not is_instance_valid(view) or not is_instance_valid(_local_world_library):
		return
	view.set_name_submission_state(true)
	var result: WorldFormat.Result = _local_world_library.create(world_name, size_id)
	if not result.ok:
		view.set_name_submission_state(false, _local_world_user_message(result.code))
		return
	var world_id := str(result.data.get("world_id", ""))
	if not WorldFormat.is_canonical_uuid(world_id):
		view.set_name_submission_state(false, _local_world_user_message(&"invalid_store_result"))
		return
	_my_worlds_requested_selection_id = world_id
	view.complete_name_submission(world_id)
	_refresh_my_worlds_view()


func _rename_local_world(world_id: String, new_name: String) -> void:
	var view := _my_worlds_view()
	if not is_instance_valid(view) or not is_instance_valid(_local_world_library):
		return
	view.set_name_submission_state(true)
	var result: WorldFormat.Result = _local_world_library.rename(world_id, new_name)
	if not result.ok:
		if result.code == &"stale_head":
			_my_worlds_requested_selection_id = world_id
			_refresh_my_worlds_view()
		view.set_name_submission_state(false, _local_world_user_message(result.code))
		return
	_my_worlds_requested_selection_id = world_id
	view.complete_name_submission(world_id)
	_refresh_my_worlds_view()


func _local_world_user_message(code: StringName) -> String:
	if is_instance_valid(_local_world_library):
		return _local_world_library.user_message(code)
	return "Your local worlds could not be read. Try again."


func _new_production_local_world_library() -> LocalWorldLibraryScript:
	var authorize_local_write := Callable(self, "_authorize_local_world_write")
	var revision_store := AuthoredWorldLoader.local_revision_store(authorize_local_write)
	return LocalWorldLibraryScript.new(
		revision_store,
		Callable(AuthoredWorldLoader, "prepare_local_revision")
	)


## The store rechecks this before publishing create and rename operations. A
## host with only its local roster entry is still playing solo.
func _authorize_local_world_write(operation: StringName, _world_id: String) -> bool:
	if operation not in [&"create", &"rename"]:
		return false
	if not is_instance_valid(_lan_session):
		return true
	if not _lan_session.has_method("is_guest") or not _lan_session.has_method("roster_snapshot"):
		return false
	if bool(_lan_session.call("is_guest")):
		return false
	var roster_value: Variant = _lan_session.call("roster_snapshot")
	if not roster_value is Array:
		return false
	for participant_value: Variant in roster_value:
		if not participant_value is Dictionary or not bool(participant_value.get("local", false)):
			return false
	return true


func _bind_lan_session() -> void:
	_lan_session = get_node_or_null("/root/ColonyLan")
	if not is_instance_valid(_lan_session):
		return
	_connect_lan_signal(&"connection_state_changed", Callable(self, "_on_lan_connection_state_changed"))
	_connect_lan_signal(&"join_ready", Callable(self, "_on_lan_join_ready"))
	_lan_connection_state = StringName(_lan_session.get("connection_state"))
	_lan_connection_reason = &""


func _connect_lan_signal(signal_name: StringName, callback: Callable) -> void:
	if not _lan_session.has_signal(signal_name) or _lan_session.is_connected(signal_name, callback):
		return
	_lan_session.connect(signal_name, callback)


func _on_lan_connection_state_changed(state: StringName, reason: StringName) -> void:
	_lan_connection_state = state
	_lan_connection_reason = reason
	if state in [&"failed", &"disconnected"]:
		_join_flow_pending = false
	_push_lan_state_to_atlas()


func _on_lan_join_ready(_actor_id: StringName, initial_packet: Dictionary) -> void:
	if not _join_flow_pending:
		return
	_join_flow_pending = false
	_join_attempt_owned = false
	if not is_instance_valid(_atlas_preview):
		if is_instance_valid(_lan_session):
			_lan_session.call("stop")
		return
	var host_region_id := StringName(str(initial_packet.get(
		"region_id", _lan_session.get("current_region_id") if is_instance_valid(_lan_session) else &""
	)))
	if not _is_launchable_region(host_region_id):
		if is_instance_valid(_lan_session):
			_lan_session.call("stop")
		if is_instance_valid(_atlas_preview):
			_atlas_preview.call("show_launch_error", "The host region is unavailable in this build.")
		return
	_atlas_preview.call("_set_selected_destination", host_region_id)
	_push_lan_state_to_atlas()
	_atlas_preview.call("launch_selected_destination")


func _on_join_requested(address: String) -> void:
	var policy := get_node_or_null("/root/DeveloperConsolePolicy")
	if policy == null or not bool(policy.call("is_lan_enabled")):
		return
	if _transitioning or not is_instance_valid(_atlas_preview) \
			or not _is_launchable_region(StringName(str(_atlas_preview.get("selected_destination_id")))):
		return
	if not is_instance_valid(_lan_session):
		_lan_connection_state = &"failed"
		_lan_connection_reason = &"host_unavailable"
		_push_lan_state_to_atlas()
		return
	_last_join_address = address.strip_edges()
	_atlas_preview.call("set_last_join_address", _last_join_address)
	_lan_session.call("set_local_profile", _selected_local_profile())
	_join_flow_pending = true
	_join_attempt_owned = true
	var result := int(_lan_session.call("join_by_ip", _last_join_address))
	if result != OK:
		_join_flow_pending = false
		_lan_connection_state = &"failed"
		_lan_connection_reason = &"join_in_progress" if result == ERR_BUSY else &"host_unavailable"
		_push_lan_state_to_atlas()


func _on_join_cancelled() -> void:
	if not _join_attempt_owned:
		return
	_join_flow_pending = false
	_join_attempt_owned = false
	if is_instance_valid(_lan_session):
		_lan_session.call("stop")


func _continue_guest_session() -> void:
	if _lan_connection_state != &"connected" or not _is_guest_session() \
			or not is_instance_valid(_atlas_preview):
		return
	var region_id := StringName(str(_lan_session.get("current_region_id")))
	if not _is_launchable_region(region_id):
		_atlas_preview.call("show_launch_error", "The current host region is unavailable in this build.")
		return
	_atlas_preview.call("_set_selected_destination", region_id)
	_atlas_preview.call("launch_selected_destination")


func _is_launchable_region(region_id: StringName) -> bool:
	region_id = AtlasCatalog.canonical_destination_id(region_id)
	var catalog := AtlasCatalog.new()
	catalog.read_catalog()
	var record: Variant = catalog.destinations.get(region_id)
	return record is Dictionary and AtlasCatalog.supports_lan(record)


func _selected_local_profile() -> Dictionary:
	var selected := RunnerAppearance.selected_preset()
	var saved := RunnerAppearance.saved_character(selected)
	var wardrobe := RunnerAppearance.load_catalog()
	var presets: Dictionary = wardrobe.get("presets", {})
	var base := str(saved.get("base", selected if presets.has(selected) else "chibi"))
	var base_record: Dictionary = presets.get(base, presets.get("chibi", {}))
	return {
		"name": str(saved.get("name", base_record.get("label", "Chibi"))),
		"appearance": {
			"base": base,
			"styles": saved.get("styles", {}).duplicate(true),
			"colors": saved.get("colors", {}).duplicate(true),
		},
	}


func _is_guest_session() -> bool:
	return is_instance_valid(_lan_session) and not StringName(_lan_session.get("guest_actor_id")).is_empty()


func _push_lan_state_to_atlas() -> void:
	if not is_instance_valid(_atlas_preview):
		return
	_atlas_preview.call(
		"set_join_connection_state", _lan_connection_state, _lan_connection_reason, _is_guest_session()
	)
	_atlas_preview.call("set_last_join_address", _last_join_address)


func _select_launch_identity() -> bool:
	var identity := get_node_or_null(^"/root/AdventureIdentity")
	if identity == null:
		return false
	var selector := RunnerAppearance.selected_preset()
	return bool(identity.is_selected(selector) or identity.select_character(selector))


func _launch_scene(scene_path: String) -> void:
	if not _select_launch_identity():
		if is_instance_valid(_atlas_preview):
			_atlas_preview.call("show_launch_error", "Your Chibi could not be loaded. Try again.")
		return
	if _transitioning or not is_instance_valid(_atlas_preview):
		return
	var preview := _atlas_preview
	if scene_path.is_empty():
		preview.call("show_launch_error", "This destination is not ready to open. Press Retry to try again.")
		return
	var focus_owner := get_viewport().gui_get_focus_owner()
	var restore_focus_path := NodePath()
	if focus_owner != null and preview.is_ancestor_of(focus_owner):
		restore_focus_path = preview.get_path_to(focus_owner)
	_transitioning = true
	preview.call("set_interaction_enabled", false)
	preview.call("set_launch_pending", true)
	var transition_layer := CLOUD_TRANSITION_SCRIPT.new() as CanvasLayer
	transition_layer.name = "AtlasCloudTransition"
	transition_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(transition_layer)
	transition_layer.call("cover", str(preview.call("get_selected_destination_name")))
	transition_layer.call("set_progress", 0.0)
	var postcard_tween: Tween = preview.call("slide_postcard_right", TRANSITION_DURATION)

	var target_scene: PackedScene
	var request_result := OK
	if scene_path == IntroLoad.INTRO:
		_intro_cloud = transition_layer
		transition_layer.add_to_group(&"hollow_entry_cover")
		var started := _intro_load.start()
		if started == OK:
			while _intro_load.running():
				transition_layer.call("set_progress", _intro_load.progress())
				await get_tree().process_frame
				if not is_inside_tree() or _intro_cloud != transition_layer:
					return
				if not is_instance_valid(transition_layer):
					break
			target_scene = _intro_load.finish()
		if target_scene == null or not is_instance_valid(transition_layer) or not is_instance_valid(preview):
			var detail := "Intro load interrupted or unavailable" if started == OK else error_string(started)
			await _restore_atlas_after_launch_failure(
				preview if is_instance_valid(preview) else null, restore_focus_path, scene_path,
				detail, transition_layer if is_instance_valid(transition_layer) else null
			)
			_intro_cloud = null
			return
		transition_layer.call("set_progress", 1.0)
	else:
		# Terrain3D loads can stall if the loader recursively spawns subthreads.
		request_result = ResourceLoader.load_threaded_request(scene_path, "PackedScene", false)
	if request_result != OK and request_result != ERR_BUSY:
		await _restore_atlas_after_launch_failure(
			preview,
			restore_focus_path,
			scene_path,
			"threaded load request failed: %s" % error_string(request_result),
			transition_layer
		)
		return

	while target_scene == null:
		var load_progress: Array = []
		var load_status := ResourceLoader.load_threaded_get_status(scene_path, load_progress)
		if load_status == ResourceLoader.THREAD_LOAD_LOADED:
			target_scene = ResourceLoader.load_threaded_get(scene_path) as PackedScene
			if target_scene == null:
				await _restore_atlas_after_launch_failure(
					preview,
					restore_focus_path,
					scene_path,
					"loaded resource is not a PackedScene",
					transition_layer
				)
				return
			transition_layer.call("set_progress", 1.0)
			break
		if load_status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await _restore_atlas_after_launch_failure(
				preview,
				restore_focus_path,
				scene_path,
				"threaded load failed (status %d)" % load_status,
				transition_layer
			)
			return
		var progress_value := float(load_progress[0]) if not load_progress.is_empty() else 0.0
		transition_layer.call("set_progress", progress_value)
		await get_tree().process_frame

	while not bool(transition_layer.call("is_covered")) or not bool(transition_layer.call("is_progress_complete")):
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(transition_layer):
			return
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	if postcard_tween != null and postcard_tween.is_running():
		await postcard_tween.finished
	if not is_inside_tree() or not is_instance_valid(preview) or not is_instance_valid(transition_layer):
		return
	var scene_tree := get_tree()
	# A successful scene change removes this menu synchronously. The
	# reveal owner needs its root cloud to survive that exit.
	_intro_cloud = null
	var change_result: Error = scene_tree.change_scene_to_packed(target_scene)
	if change_result != OK:
		await _restore_atlas_after_launch_failure(
			preview,
			restore_focus_path,
			scene_path,
			"scene change failed: %s" % error_string(change_result),
			transition_layer
		)
		return
	var reveal_owner := TransitionRevealOwner.new()
	reveal_owner.name = "TransitionRevealOwner"
	reveal_owner.transition_layer = transition_layer
	scene_tree.root.add_child(reveal_owner)
	reveal_owner.begin_after_scene_change(scene_path)


func _launch_world(pin: Dictionary, destination_id: StringName) -> void:
	if not is_instance_valid(_atlas_preview):
		return
	var prepare := Callable(AuthoredWorldLoader, "prepare_pinned").bind(pin)
	_launch_authored_world(
		prepare,
		destination_id,
		"pinned world %s" % str(pin.get("source_key", "")),
		str(_atlas_preview.call("get_selected_destination_name")),
		false
	)


func _launch_local_world(world_id: String) -> void:
	if not WorldFormat.is_canonical_uuid(world_id):
		return
	var prepare := Callable(_local_world_library, "prepare_launch").bind(world_id)
	_launch_authored_world(
		prepare, StringName(world_id), "local world %s" % world_id, "My Worlds", true
	)


func _launch_authored_world(
	prepare: Callable,
	return_destination_id: StringName,
	source_label: String,
	transition_title: String,
	is_local_source: bool
) -> void:
	if not _select_launch_identity():
		if is_instance_valid(_atlas_preview):
			_atlas_preview.call("show_launch_error", "Your Chibi could not be loaded. Try again.")
		return
	if _transitioning or not is_instance_valid(_atlas_preview):
		return
	var preview := _atlas_preview
	var focus_owner := get_viewport().gui_get_focus_owner()
	var restore_focus_path := NodePath()
	if focus_owner != null and preview.is_ancestor_of(focus_owner):
		restore_focus_path = preview.get_path_to(focus_owner)
	var restore_focus_key := ""
	if is_local_source:
		var local_view := _my_worlds_view()
		if is_instance_valid(local_view):
			restore_focus_key = local_view.get_stable_focus_key()
		if restore_focus_key.is_empty():
			restore_focus_key = "entry:%s:play" % String(return_destination_id)
	_transitioning = true
	preview.call("set_interaction_enabled", false)
	preview.call("set_launch_pending", true)
	var transition_layer := CLOUD_TRANSITION_SCRIPT.new() as CanvasLayer
	transition_layer.name = "AtlasCloudTransition"
	transition_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(transition_layer)
	transition_layer.call("cover", transition_title)
	transition_layer.call("set_progress", 0.0)
	var postcard_tween: Tween = preview.call("slide_postcard_right", TRANSITION_DURATION)
	var scene_tree := get_tree()
	if DisplayServer.get_name() == "headless":
		await scene_tree.process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_instance_valid(preview) or not is_instance_valid(transition_layer):
		await _restore_atlas_after_launch_failure(
			preview, restore_focus_path, source_label,
			"Atlas launch transition was interrupted before preparation.", transition_layer,
			"World loading was interrupted. Press Retry to try again.", restore_focus_key
		)
		return

	var prepared: Variant = prepare.call()
	if prepared == null or not prepared.ok:
		var prepared_code: StringName = prepared.code if prepared != null else &"source_unavailable"
		if is_local_source and prepared_code == &"stale_head":
			_my_worlds_requested_selection_id = String(return_destination_id)
			_refresh_my_worlds_view()
		await _restore_atlas_after_launch_failure(
			preview, restore_focus_path, source_label,
			"world preparation failed (%s)" % prepared_code, transition_layer,
			_user_message_for_world_failure(prepared_code, is_local_source), restore_focus_key
		)
		return
	transition_layer.call("set_progress", 0.35)
	var stage_input: Dictionary = prepared.data.duplicate()
	stage_input["atlas_destination_id"] = String(return_destination_id)
	var staged: Variant = await AuthoredWorldLoader.stage(stage_input, scene_tree)
	if staged == null or not staged.ok:
		var stage_code: StringName = staged.code if staged != null else &"stage_failed"
		await _restore_atlas_after_launch_failure(
			preview, restore_focus_path, source_label,
			"world staging failed (%s)" % stage_code, transition_layer,
			AuthoredWorldLoader.user_message(stage_code), restore_focus_key
		)
		return
	if is_local_source and not _set_local_atlas_return(staged.data):
		AuthoredWorldLoader.discard_staged(staged.data)
		await _restore_atlas_after_launch_failure(
			preview, restore_focus_path, source_label,
			"the staged local runner has no Atlas return HUD", transition_layer,
			"This world could not be opened. Your current world is unchanged. Try again.", restore_focus_key
		)
		return
	transition_layer.call("set_progress", 1.0)
	while is_instance_valid(transition_layer) and (
			not bool(transition_layer.call("is_covered"))
			or not bool(transition_layer.call("is_progress_complete"))
	):
		await scene_tree.process_frame
	if postcard_tween != null and postcard_tween.is_running():
		await postcard_tween.finished
	if DisplayServer.get_name() == "headless":
		await scene_tree.process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_instance_valid(preview) or not is_instance_valid(transition_layer):
		AuthoredWorldLoader.discard_staged(staged.data)
		if is_instance_valid(preview):
			await _restore_atlas_after_launch_failure(
				preview, restore_focus_path, source_label,
				"Atlas launch transition was interrupted after staging.", transition_layer,
				"World loading was interrupted. Press Retry to try again.", restore_focus_key
			)
		elif is_instance_valid(transition_layer):
			await transition_layer.call("reveal")
			if is_instance_valid(transition_layer):
				transition_layer.queue_free()
		if is_instance_valid(self):
			_transitioning = false
		return
	var activate_result: Error = AuthoredWorldLoader.activate(staged.data, scene_tree)
	if activate_result != OK:
		AuthoredWorldLoader.discard_staged(staged.data)
		await _restore_atlas_after_launch_failure(
			preview, restore_focus_path, source_label,
			"world activation failed (%s)" % error_string(activate_result), transition_layer,
			AuthoredWorldLoader.user_message(&"world_activation_failed"), restore_focus_key
		)
		return
	var reveal_owner := TransitionRevealOwner.new()
	reveal_owner.name = "TransitionRevealOwner"
	reveal_owner.transition_layer = transition_layer
	scene_tree.root.add_child(reveal_owner)
	reveal_owner.begin_after_scene_change("authored_world")


func _user_message_for_world_failure(code: StringName, is_local_source: bool) -> String:
	if is_local_source and is_instance_valid(_local_world_library):
		return _local_world_library.user_message(code)
	return AuthoredWorldLoader.user_message(code)


func _set_local_atlas_return(staged: Dictionary) -> bool:
	var staged_root := staged.get("root") as AuthoredWorldRoot
	return is_instance_valid(staged_root) and staged_root.configure_pause_atlas_return()


func _restore_atlas_after_launch_failure(
	preview: Control, focus_path: NodePath, scene_path: String, failure_detail: String,
	transition_layer: CanvasLayer, safe_message: String = "", focus_key: String = ""
) -> void:
	push_warning("Could not launch atlas destination %s: %s" % [scene_path, failure_detail])
	if not is_instance_valid(preview):
		_atlas_preview = null
		if is_instance_valid(transition_layer):
			await transition_layer.call("reveal")
			if is_instance_valid(transition_layer):
				transition_layer.queue_free()
		_transitioning = false
		return
	var message := safe_message if not safe_message.is_empty() else "Could not open this level. Press Retry to try again."
	preview.call("show_launch_error", message)
	var postcard_restore: Tween = preview.call("restore_postcard", TRANSITION_DURATION * 0.75)
	if is_instance_valid(transition_layer):
		await transition_layer.call("reveal")
		if is_instance_valid(transition_layer):
			transition_layer.queue_free()
	if postcard_restore != null and postcard_restore.is_running():
		await postcard_restore.finished
	if not is_instance_valid(preview):
		_transitioning = false
		return
	preview.call("set_launch_pending", false)
	preview.call("set_interaction_enabled", true)
	_transitioning = false
	if not focus_key.is_empty() and preview.has_method("is_my_worlds_open") \
			and bool(preview.call("is_my_worlds_open")):
		var local_view: MyWorldsViewScript = preview.call("get_my_worlds_view")
		if is_instance_valid(local_view):
			local_view.focus_stable_key(focus_key)
			return
	var restore_focus := preview.get_node_or_null(focus_path) as Control if not focus_path.is_empty() else null
	if restore_focus != null and restore_focus.is_visible_in_tree() and restore_focus.focus_mode != Control.FOCUS_NONE:
		restore_focus.grab_focus.call_deferred()
	else:
		preview.call("focus_back")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pointer.reset(get_viewport())
		if is_instance_valid(_atlas_preview):
			_atlas_preview.call("cancel_touch_gesture")


func _input(event: InputEvent) -> void:
	if is_instance_valid(_atlas_preview) and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		if bool(_atlas_preview.call("handle_raw_touch_event", event)):
			_pointer.reset(get_viewport())
			get_viewport().set_input_as_handled()
			return
	_pointer.forward(get_viewport(), event)
	if _transitioning or (event.is_echo() and event.is_action(&"ui_accept")):
		get_viewport().set_input_as_handled()
		return
	# Keep the title's confirm/back bindings local. In gameplay B is slide/roll.
	if event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B]:
		var action := &"ui_accept" if event.button_index == JOY_BUTTON_A else &"ui_cancel"
		if not event.is_action(action):
			var menu_event := InputEventAction.new()
			menu_event.action = action
			menu_event.pressed = event.pressed
			get_viewport().set_input_as_handled()
			get_viewport().push_input(menu_event, true)
