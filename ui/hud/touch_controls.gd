class_name TouchControlsHUD
extends CanvasLayer

## Routes each finger to its starting control for the lifetime of that touch.

const Circle := preload("res://ui/hud/touch_control_circle.gd")
const SAFE_AREA_SCRIPT := preload("res://ui/layout/safe_area.gd")
const TOUCH_PALETTE := preload("res://ui/hud/touch_hud_palette.gd")
const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const SYSTEM_BACK_INTERVAL := 0.2

enum Role { NONE, MOVE, LOOK, JUMP, SLIDE, PICKUP, GEAR, EXPRESSIONS, HOTBAR_1, HOTBAR_2, HOTBAR_3, HOTBAR_4, HOTBAR_5, HOTBAR_6, CONSOLE, GRIP }

const STICK_RANGE := 48.0
const STICK_DEADZONE := 7.0
const HOTBAR_ACTION_PREFIX := "hotbar_slot_"
const ACTION_ROLES := [Role.JUMP, Role.SLIDE, Role.PICKUP, Role.GRIP]
const Journal := preload("res://ui/menu/journal/pause_journal.gd")
const Flyleaf := preload("res://features/hollow/journal/flyleaf.gd")
const LevelProgressProvider := preload("res://ui/hud/journal_level_progress_provider.gd")
const LevelMapGeometry := preload("res://ui/menu/journal/level_map_geometry.gd")
const LevelMapRenderer := preload("res://ui/menu/journal/level_map_renderer.gd")
const HotbarHUD := preload("res://ui/hud/inventory_hotbar_hud.gd")
const PaperStatusCard := preload("res://ui/hud/paper_status_card.gd")
const PickupFeedbackScript := preload("res://ui/hud/pickup_feedback.gd")
const EmojiPicker := preload("res://ui/emoji_picker.gd")
const GameConsoleSessionScript := preload("res://features/console/game_console_session.gd")
const GameConsoleHUDScript := preload("res://features/console/game_console_hud.gd")
const COLONY_RECONNECT_DIALOG_PATH := "res://ui/hud/colony_reconnect_dialog.gd"
const LAN_TRANSFER_OFFER_DIALOG_PATH := "res://ui/hud/lan_transfer_offer_dialog.gd"
const MAIN_MENU_SCRIPT_PATH := "res://ui/menu/scripts/main_menu.gd"

@export var chibi_input: ChibiInput

var touch_visible := false
var menu_open := false

## The Strawberry tab asked to open (true) or close (false) LAN hosting.
signal console_open_changed(open: bool)
signal lan_hosting_requested(open: bool)
signal lan_change_region_requested
signal lan_transfer_response_requested(follow: bool)
signal loot_mode_requested(mode: StringName)
var _loot_mode: StringName = &"shared"
var _can_change_loot_mode := false
var _show_loot_mode := false

var _mobile := false
var _previously_paused := false
var pause_atlas_return_destination: StringName = &""
var _menu_owner_tree: SceneTree
var _quit_policy_tree: SceneTree
var _root: Control
var _touch_root: Control
var _menu_root: Control
var _pause_backdrop: TextureRect
var _pause_backdrop_scrim: ColorRect
var _journal: Journal
## An optional area-specific book binding. Default menus keep their own
## shortcuts, pause policy, panels and exit route.
var story_book: Node
var _expression_picker: EmojiPicker
var _console_session: Node
var _console_hud: Control
var _console_touch_button: Button
var _world_designer_entry := Callable()
var _developer_build_entry := Callable()
var _world_authoring_permission := Callable()
var _world_authoring_command := Callable()
var _console_only := false
var _console_open := false
var _console_prior_focus: Control
var _console_prior_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _console_prior_input_menu_open := false
var _hotbar_hud: InventoryHotbarHUD
var _player_equipment: PlayerEquipment
var _pickup_feedback: PickupFeedback
var _chunk_unavailable_alert: PaperStatusCard
var _chunk_alert_timer: Timer
var _colony_lan_details: Dictionary = {}
var _colony_lan_status_message := ""
var _placement_touch: Callable
var _placement_menu_state: Callable
var _placement_cancel_touches: Callable
var journal_level_progress_provider: LevelProgressProvider
var _level_map_geometry: LevelMapGeometry
var _level_map_area_name := ""
var _level_map_pins: Array[Dictionary] = []
var _level_map_travel := Callable()
var _level_map_marker_provider := Callable()
var _level_map_companion_marker_provider := Callable()
var _level_map_use_clouds := false
var _level_map_renderer: LevelMapRenderer
var _journal_pointer := preload("res://ui/hud/menu_touch_pointer.gd").new()
var _prior_quit_on_back := true
var _owns_quit_on_back := false
var _system_back_guard: Timer
var _pause_capture_generation := 0
var _pause_capture_pending := false
var _pause_capture_root_was_visible := true
var _pause_focus_after_capture := false
var _gameplay_input_suppressed := false
var _world_modal := false
var _world_modal_handles_system_back := false
var _world_modal_prior_focus: Control
var _colony_network_waiting := false
var _presentation_clock: Node
var _colony_waiting_prior_input_menu_open := false
var _colony_reconnect_dialog: Control
var _colony_reconnect_destination_id: StringName = &""
var _lan_transfer_offer_dialog: Control
var _lan_transfer_offer_opened_menu := false
var _lan_multiplayer_active := false
var _recapture_after_focus := false
var _stick: Circle
var _circles: Dictionary[int, Circle] = {}
var _owners: Dictionary[int, int] = {}
var _stick_origin := Vector2.ZERO
var _bounds := Rect2()
var _layout_scale := 1.0
var _state_name := ""
var _scarf_available := false
var _scarf_active := false
var _pickup_available := false
var _pickup_icon: Texture2D
var _pickup_name := ""


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_presentation_clock = get_node_or_null(^"/root/WorldClock")
	_system_back_guard = Timer.new()
	_system_back_guard.one_shot = true
	_system_back_guard.ignore_time_scale = true
	_system_back_guard.wait_time = SYSTEM_BACK_INTERVAL
	_system_back_guard.timeout.connect(_on_system_back_guard_elapsed)
	add_child(_system_back_guard)
	_mobile = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")
	_root = _full_control(self, "HUDRoot")
	_touch_root = _full_control(_root, "TouchRoot")
	_stick = _make_circle(_touch_root, "Joystick", "", "stick", TOUCH_PALETTE.MINT)
	_stick.held = true
	_stick.hide()
	_circles[Role.JUMP] = _make_circle(_touch_root, "Jump", "Jump", "jump", TOUCH_PALETTE.MINT)
	_circles[Role.SLIDE] = _make_circle(_touch_root, "Slide", "Slide", "slide", TOUCH_PALETTE.LAVENDER)
	_circles[Role.PICKUP] = _make_circle(_touch_root, "Pickup", "Pick Up", "pickup", TOUCH_PALETTE.PEACH)
	_circles[Role.GRIP] = _make_circle(_touch_root, "Grip", "Grip", "ledge", TOUCH_PALETTE.MINT)
	_circles[Role.GRIP].hide()
	_circles[Role.PICKUP].hide()
	_circles[Role.PICKUP].hit_padding = 10.0
	_circles[Role.PICKUP].focus_mode = Control.FOCUS_NONE
	_pickup_feedback = PickupFeedbackScript.new() as PickupFeedback
	_pickup_feedback.name = "PickupFeedback"
	_root.add_child(_pickup_feedback)
	set_pickup_available(false)
	_circles[Role.GEAR] = _make_circle(_root, "PauseGear", "", "gear", TOUCH_PALETTE.LAVENDER)
	_circles[Role.GEAR].hit_padding = 14.0
	_circles[Role.EXPRESSIONS] = _make_circle(_root, "Expressions", "Expressions", "expressions", TOUCH_PALETTE.PEACH)
	_circles[Role.EXPRESSIONS].hit_padding = 0.0
	_circles[Role.EXPRESSIONS].focus_mode = Control.FOCUS_ALL
	_circles[Role.EXPRESSIONS].tooltip_text = "Open Expressions"
	_set_accessibility_label(_circles[Role.EXPRESSIONS], "Open Expressions")
	_build_console_touch_button()
	_build_menu()
	_hotbar_hud = HotbarHUD.new()
	_hotbar_hud.name = "InventoryHotbarHUD"
	_hotbar_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hotbar_hud)
	_build_chunk_unavailable_alert()
	get_viewport().size_changed.connect(_layout)
	SAFE_AREA_SCRIPT.watch(self, _layout)
	_layout()
	_root.move_child(_hotbar_hud, _root.get_child_count() - 1)
	set_touch_visible(_mobile)


func _exit_tree() -> void:
	if not _console_only and is_instance_valid(_presentation_clock) \
			and _presentation_clock.has_method("set_presentation_multiplayer_active"):
		_presentation_clock.call("set_presentation_multiplayer_active", false)
	_presentation_clock = null
	_close_console_editor()
	if menu_open and is_instance_valid(_menu_owner_tree):
		_menu_owner_tree.paused = _previously_paused
	menu_open = false
	_menu_owner_tree = null
	_lan_transfer_offer_opened_menu = false
	_restore_quit_on_back()
	_expression_picker = null


## Bind the shared journal and touch controls to a reusable Adaptive player.
## The caller supplies the visit's pickup adapter when one is available.
func bind_adaptive_player(player: ChibiPlayer, pickup: ChibiPickupAdapter = null) -> void:
	if not is_instance_valid(player):
		return
	var bridge := preload("res://features/character_adapters/chibi_hud_input.gd").new()
	bridge.name = "AdaptiveInput"
	add_child(bridge)
	bridge.bind_player(player, pickup)
	chibi_input = bridge
	if pickup != null:
		bind_player_inventory(pickup.inventory, pickup.hotbar, pickup.equipment)
		pickup.pickup_availability_changed.connect(set_pickup_available)
		pickup.pickup_rejected.connect(show_pickup_rejected)
	var director := player.chibi.get_node_or_null("ExpressionDirector")
	if director == null:
		director = preload("res://features/runner/expressions/scripts/expression_director.gd").new()
		director.name = "ExpressionDirector"
		player.chibi.add_child(director)
	setup_expression_picker(player.chibi)
	set_touch_visible(touch_visible)


## Bind only the developer console to a player whose host owns the rest of the HUD.
## The host forwards pause and network suppression through set_gameplay_input_suppressed.
func bind_adaptive_console(player: ChibiPlayer, pickup: ChibiPickupAdapter = null) -> void:
	if not is_instance_valid(player) or _console_only:
		return
	_console_only = true
	var bridge := preload("res://features/character_adapters/chibi_hud_input.gd").new()
	bridge.name = "ConsoleInput"
	add_child(bridge)
	bridge.bind_player(player, pickup)
	chibi_input = bridge
	setup_console(player)
	_sync_visibility()


func is_console_open() -> bool:
	return _console_open


func is_world_modal() -> bool:
	return _world_modal


func is_system_back_guarded() -> bool:
	return is_instance_valid(_system_back_guard) and not _system_back_guard.is_stopped()


## The runner initializes this only after its expression director exists.
func setup_expression_picker(player: Node) -> void:
	if is_instance_valid(_expression_picker):
		setup_console(player)
		return
	_expression_picker = EmojiPicker.new()
	_expression_picker.name = "EmojiPicker"
	add_child(_expression_picker)
	_expression_picker.setup(player, self, chibi_input)
	setup_console(player)
	try_bind_level_map_from_runner.call_deferred(player)
	_sync_visibility()
	_expression_picker.refresh_trigger_layout()


## Binds the shared command registry and the game-owned presentation to this
## playable HUD. The runner is supplied by the level's Chibi composition.
func setup_console(runner: Node) -> void:
	if is_instance_valid(_console_session):
		return
	_console_session = GameConsoleSessionScript.new()
	_console_session.name = "GameConsoleSession"
	add_child(_console_session)
	_console_hud = GameConsoleHUDScript.new() as Control
	_console_hud.name = "GameConsoleHUD"
	_root.add_child(_console_hud)
	_console_session.call("setup", self, runner)
	if _world_designer_entry.is_valid():
		_console_session.call("bind_world_designer_entry", _world_designer_entry)
	if _developer_build_entry.is_valid():
		_console_session.call("bind_developer_build_entry", _developer_build_entry)
	if _world_authoring_permission.is_valid() and _world_authoring_command.is_valid():
		_console_session.call("bind_world_authoring_commands",
			_world_authoring_permission, _world_authoring_command)
	var mode_changed := Callable(self, "_on_console_developer_mode_changed")
	if _console_session.has_signal("developer_mode_changed") \
			and not _console_session.is_connected("developer_mode_changed", mode_changed):
		_console_session.connect("developer_mode_changed", mode_changed)
	_console_hud.call("bind_registry", _console_session.get("registry"))
	_console_hud.call("set_touch_layout", _mobile or touch_visible)
	_console_hud.connect("submitted", Callable(self, "_on_console_submitted"))
	_sync_visibility()


## The world composition injects its entry without making the HUD load editor code.
## The callable takes no arguments and returns a ShConsoleResult.
func bind_world_designer_entry(entry: Callable) -> void:
	_world_designer_entry = entry
	if is_instance_valid(_console_session):
		_console_session.call("bind_world_designer_entry", entry)
	if is_node_ready() and is_instance_valid(_root):
		_sync_visibility()


## Bind the level's Arrange entry whether the console exists yet or not.
func bind_developer_build_entry(entry: Callable) -> void:
	_developer_build_entry = entry
	if is_instance_valid(_console_session):
		_console_session.call("bind_developer_build_entry", entry)


## Injects the authored-world command policy and dispatcher without making the
## gameplay HUD load Designer implementation files.
func bind_world_authoring_commands(permission: Callable, command: Callable) -> void:
	_world_authoring_permission = permission
	_world_authoring_command = command
	if is_instance_valid(_console_session):
		_console_session.call("bind_world_authoring_commands", permission, command)


func is_solo_console_session() -> bool:
	return not _lan_multiplayer_active and not _colony_network_waiting


func _notify_presentation_multiplayer_state() -> void:
	if _console_only:
		return
	if is_instance_valid(_presentation_clock) \
			and _presentation_clock.has_method("set_presentation_multiplayer_active"):
		_presentation_clock.call("set_presentation_multiplayer_active", not is_solo_console_session())


func uses_expression_touch_button() -> bool:
	return (_mobile or touch_visible) and is_instance_valid(_expression_picker)


func expression_touch_button_rect() -> Rect2:
	if not _circles.has(Role.EXPRESSIONS):
		return Rect2()
	return _circles[Role.EXPRESSIONS].get_global_rect()


func is_gameplay_input_suppressed() -> bool:
	return _gameplay_input_suppressed or _colony_network_waiting or _world_modal or _console_open


func handle_expression_system_back() -> bool:
	if not is_instance_valid(_expression_picker) or not _expression_picker.is_open():
		return false
	# Android may also send KEY_BACK after this notification. Keep quit-on-back
	# disabled until the duplicate input has passed the shared HUD guard.
	if _system_back_guard.is_stopped():
		_system_back_guard.start()
	_expression_picker.close_picker()
	return true


func handle_console_system_back() -> bool:
	if not _console_open:
		return false
	# Android may report Back through both the native notification and ui_cancel.
	# Keep the app-level quit policy suppressed until both paths have passed.
	guard_system_back()
	_close_console_editor()
	return true


## Call when another modal world surface consumes system Back before it closes.
## This keeps Android's duplicate ui_cancel from opening Pause afterwards.
func guard_system_back() -> void:
	if is_instance_valid(_system_back_guard):
		_system_back_guard.start()


func set_expression_picker_open(open: bool) -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	if open:
		if not _owns_quit_on_back:
			_prior_quit_on_back = tree.quit_on_go_back
			_owns_quit_on_back = true
			_quit_policy_tree = tree
		tree.quit_on_go_back = false
	else:
		_restore_quit_on_back_if_idle()


func _notification(what: int) -> void:
	if _console_only and what == NOTIFICATION_WM_GO_BACK_REQUEST and not _console_open and not _world_modal:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _lan_transfer_offer_is_visible():
			_respond_to_lan_transfer_offer(false)
			if _system_back_guard.is_stopped():
				_system_back_guard.start()
			return
		if _colony_network_waiting:
			if _system_back_guard.is_stopped():
				_system_back_guard.start()
			return
		if _world_modal and _world_modal_handles_system_back:
			# A modal world editor owns this Back press; consume the duplicate input
			# if its close path clears the modal before Android sends KEY_BACK.
			guard_system_back()
			return
		if handle_console_system_back():
			return
		if handle_expression_system_back():
			return
		if menu_open and _system_back_guard.is_stopped():
			# Android can deliver one Back press through both native input paths.
			_system_back_guard.start()
			_handle_menu_back()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_reset_touches()
		if _pause_capture_pending:
			_cancel_pause_capture()
			_recapture_after_focus = menu_open
	if (what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN) and _recapture_after_focus and menu_open:
		_recapture_after_focus = false
		_start_pause_capture()


func _full_control(parent: Node, control_name: String) -> Control:
	var control := Control.new()
	control.name = control_name
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return control


func _make_circle(parent: Control, control_name: String, caption: String, symbol: String, accent: Color) -> Circle:
	var control := Circle.new()
	control.name = control_name
	control.caption = caption
	control.symbol = symbol
	control.accent = accent
	parent.add_child(control)
	return control


func _build_console_touch_button() -> void:
	_console_touch_button = Button.new()
	_console_touch_button.name = "TouchConsole"
	_console_touch_button.text = "Console"
	_console_touch_button.custom_minimum_size = Vector2(128.0, 48.0)
	_console_touch_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_console_touch_button.focus_mode = Control.FOCUS_ALL
	_console_touch_button.tooltip_text = "Open the developer console"
	_console_touch_button.accessibility_description = \
		"Opens the developer console after developer mode is enabled on the title screen."
	_set_accessibility_label(_console_touch_button, "Open developer console")
	PaperStatusCard.style_action(_console_touch_button, 14)
	_console_touch_button.hide()
	_console_touch_button.pressed.connect(_on_console_touch_pressed)
	_root.add_child(_console_touch_button)


func _build_menu() -> void:
	_menu_root = _full_control(_root, "PauseMenu")
	_menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_root.hide()
	_pause_backdrop_scrim = ColorRect.new()
	_pause_backdrop_scrim.name = "BackdropScrim"
	_pause_backdrop_scrim.color = Color(Circle.INK, 0.56)
	_pause_backdrop_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(_pause_backdrop_scrim)
	_pause_backdrop_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop = TextureRect.new()
	_pause_backdrop.name = "GameplayBackdrop"
	_pause_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pause_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pause_backdrop.modulate = Color(0.56, 0.56, 0.56, 1.0)
	_menu_root.add_child(_pause_backdrop)
	_pause_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_root.move_child(_pause_backdrop_scrim, 0)
	_menu_root.move_child(_pause_backdrop, 1)


func _start_pause_capture() -> void:
	if not menu_open or _root == null or _pause_backdrop == null:
		return
	_cancel_pause_capture()
	_pause_capture_generation += 1
	var capture_generation := _pause_capture_generation
	_pause_backdrop.texture = null
	_pause_backdrop_scrim.show()
	if DisplayServer.get_name() == "headless":
		return
	_pause_capture_pending = true
	_pause_capture_root_was_visible = _root.visible
	_root.hide()
	_capture_pause_backdrop(capture_generation)


func _capture_pause_backdrop(capture_generation: int) -> void:
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or get_tree() == null:
		return
	if capture_generation != _pause_capture_generation or not _pause_capture_pending:
		return
	_pause_capture_pending = false
	if menu_open:
		var viewport := get_viewport()
		var image := viewport.get_texture().get_image()
		if image != null and not image.is_empty():
			if is_instance_valid(story_book):
				story_book.keep_preview(image)
			var snapshot := ImageTexture.create_from_image(_make_bokeh_blurred_snapshot(image))
			_pause_backdrop.texture = snapshot
			_pause_backdrop_scrim.hide()
	_root.visible = _pause_capture_root_was_visible
	if _lan_transfer_offer_is_visible() and _root.visible:
		_pause_focus_after_capture = false
		_lan_transfer_offer_dialog.call_deferred("focus_offer")
	elif _pause_focus_after_capture and menu_open and _root.visible and _journal != null:
		_pause_focus_after_capture = false
		_journal.focus_active_page()


func _make_bokeh_blurred_snapshot(image: Image) -> Image:
	var original_size := image.get_size()
	# Bound CPU work to a small image; the full-rect TextureRect scales it to cover.
	var uniform_scale := minf(0.125, 256.0 / float(maxi(original_size.x, original_size.y)))
	var reduced_size := Vector2i(
		maxi(1, roundi(float(original_size.x) * uniform_scale)),
		maxi(1, roundi(float(original_size.y) * uniform_scale))
	)
	var reduced: Image = image.duplicate()
	reduced.resize(reduced_size.x, reduced_size.y, Image.INTERPOLATE_LANCZOS)
	var softened := Image.create(reduced_size.x, reduced_size.y, false, Image.FORMAT_RGBA8)
	for y in range(reduced_size.y):
		for x in range(reduced_size.x):
			var total := Color(0.0, 0.0, 0.0, 0.0)
			var brightest := 0.0
			for offset_y in range(-1, 2):
				for offset_x in range(-1, 2):
					var sample: Color = reduced.get_pixel(
						clampi(x + offset_x, 0, reduced_size.x - 1),
						clampi(y + offset_y, 0, reduced_size.y - 1)
					)
					var weight := 4.0 if offset_x == 0 and offset_y == 0 else 2.0 if offset_x == 0 or offset_y == 0 else 1.0
					total += sample * weight
					brightest = maxf(brightest, maxf(sample.r, maxf(sample.g, sample.b)))
			var color := total / 16.0
			var bokeh_glow := maxf(brightest - 0.78, 0.0) * 0.12
			color.r = clampf(color.r + bokeh_glow, 0.0, 1.0)
			color.g = clampf(color.g + bokeh_glow * 0.88, 0.0, 1.0)
			color.b = clampf(color.b + bokeh_glow * 0.96, 0.0, 1.0)
			color.a = 1.0
			softened.set_pixel(x, y, color)
	return softened


func _cancel_pause_capture() -> void:
	if not _pause_capture_pending:
		return
	_pause_capture_generation += 1
	_pause_capture_pending = false
	if _root != null:
		_root.visible = _pause_capture_root_was_visible


func _prepare_journal() -> void:
	if _journal == null:
		_journal = Journal.new()
		_journal.name = "Journal"
		_journal.configure(_mobile)
		_journal.returns_to_atlas = not pause_atlas_return_destination.is_empty()
		_menu_root.add_child(_journal)
		_journal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if pause_atlas_return_destination == &"intro":
			_journal.set_map_flyleaf(Flyleaf.new())
		_journal.resume_requested.connect(set_menu_open.bind(false))
		_journal.quit_to_main_menu_requested.connect(_quit_to_main_menu, CONNECT_DEFERRED)
		_journal.toggle_touch_requested.connect(func() -> void: set_touch_visible(not touch_visible))
		_journal.lan_hosting_requested.connect(lan_hosting_requested.emit)
		_journal.lan_change_region_requested.connect(lan_change_region_requested.emit)
		_journal.lan_transfer_response_requested.connect(lan_transfer_response_requested.emit)
		_journal.loot_mode_requested.connect(loot_mode_requested.emit)
		if _show_loot_mode:
			_journal.set_loot_mode(_loot_mode, _can_change_loot_mode)
		if _level_map_geometry != null:
			_journal.bind_level_map(_level_map_geometry, _level_map_area_name, _level_map_pins, _level_map_travel, _level_map_marker_provider, _level_map_use_clouds, _get_level_map_texture())
	else:
		_journal.configure(_mobile)
	_journal.bind_level_progress_provider(journal_level_progress_provider)
	_journal.bind_player_inventory(_hotbar_hud.inventory, _hotbar_hud.hotbar, _player_equipment)
	_journal.set_companion_marker_provider(_level_map_companion_marker_provider)
	_journal.set_colony_lan_status(_colony_lan_status_message)
	_journal.set_colony_lan_details(_colony_lan_details)
	_refresh_menu_labels()


## Bind level-owned journal data without coupling the HUD to the active scene.
func bind_journal_level_progress(provider: LevelProgressProvider) -> void:
	journal_level_progress_provider = provider
	if _journal != null:
		_journal.bind_level_progress_provider(provider)


## A loaded level supplies its shared geometry, named pins, and optional travel action.
func bind_level_map(geometry: LevelMapGeometry, area_name: String, pins: Array[Dictionary], travel: Callable = Callable(), marker_provider: Callable = Callable(), use_clouds: bool = false) -> void:
	_level_map_geometry = geometry
	_level_map_area_name = area_name
	_level_map_pins = pins.duplicate(true)
	_level_map_travel = travel
	_level_map_marker_provider = marker_provider
	_level_map_use_clouds = use_clouds
	_prepare_level_map_renderer(geometry)
	if _journal != null:
		_journal.bind_level_map(_level_map_geometry, _level_map_area_name, _level_map_pins, _level_map_travel, _level_map_marker_provider, _level_map_use_clouds, _get_level_map_texture())
		_journal.set_companion_marker_provider(_level_map_companion_marker_provider)


## A loaded LAN region supplies live markers independently of the local-player provider.
func set_level_map_companion_marker_provider(provider: Callable) -> void:
	_level_map_companion_marker_provider = provider
	if _journal != null:
		_journal.set_companion_marker_provider(provider)


func _prepare_level_map_renderer(geometry: LevelMapGeometry) -> void:
	if geometry == null and pause_atlas_return_destination == &"intro" and is_instance_valid(_level_map_renderer):
		_level_map_renderer.queue_free()
		_level_map_renderer = null
	if geometry == null or geometry.mesh == null or not geometry.bounds_xz.has_area() or _root == null:
		return
	if _level_map_renderer == null:
		_level_map_renderer = LevelMapRenderer.new()
		_level_map_renderer.name = "LevelMapRenderer"
		_root.add_child(_level_map_renderer)
	_level_map_renderer.prepare(geometry)


func _get_level_map_texture() -> Texture2D:
	return _level_map_renderer.get_texture() if _level_map_renderer != null else null


func try_bind_level_map_from_runner(runner: Node) -> void:
	if _level_map_geometry != null or not is_instance_valid(runner):
		return
	var ancestors: Array[Node] = []
	var cursor := runner.get_parent()
	while cursor != null:
		ancestors.push_front(cursor)
		cursor = cursor.get_parent()
	for level_root in ancestors:
		var scene_path := str(level_root.get("scene_file_path"))
		if scene_path.is_empty():
			continue
		var geometry := LevelMapGeometry.load_for_scene(scene_path)
		if geometry == null:
			continue
		var pins: Array[Dictionary] = geometry.landmarks.duplicate(true)
		var provider := Callable(runner, "get_map_character_marker").bind(level_root) if runner.has_method("get_map_character_marker") else Callable()
		bind_level_map(geometry, geometry.area_name, pins, Callable(), provider, false)
		return


func bind_player_inventory(inventory: PlayerInventory, hotbar: PlayerHotbar, equipment: PlayerEquipment = null) -> void:
	_player_equipment = equipment
	_hotbar_hud.bind_data(inventory, hotbar)
	if _pickup_feedback != null:
		_pickup_feedback.bind_inventory(inventory)
	if _journal != null:
		_journal.bind_player_inventory(inventory, hotbar, equipment)


## The active world's placement UI can own specific fingers before gameplay assigns them.
func bind_placement_controls(touch_event: Callable, menu_state: Callable, cancel_touches: Callable) -> void:
	_placement_touch = touch_event
	_placement_menu_state = menu_state
	_placement_cancel_touches = cancel_touches


## Forward the active region LAN state to the journal when it is open.
func set_colony_lan_status(message: String) -> void:
	_colony_lan_status_message = message.strip_edges()
	if _journal != null:
		_journal.set_colony_lan_status(_colony_lan_status_message)


func set_loot_mode(mode: StringName, can_change: bool) -> void:
	_loot_mode = mode
	_can_change_loot_mode = can_change
	_show_loot_mode = true
	if _journal != null:
		_journal.set_loot_mode(mode, can_change)


## Keep the current host access and local address available whenever the journal opens.
func set_colony_lan_details(details: Dictionary) -> void:
	_colony_lan_details = details.duplicate(true)
	if _journal != null:
		_journal.set_colony_lan_details(_colony_lan_details)


## Keep the connected peer alive while pausing only this local runner's input.
func set_lan_multiplayer_active(active: bool) -> void:
	var changed := _lan_multiplayer_active != active
	_lan_multiplayer_active = active
	_notify_presentation_multiplayer_state()
	if not changed:
		return
	if is_node_ready():
		_sync_visibility()
	if menu_open and is_inside_tree():
		var tree := get_tree()
		if tree != null:
			tree.paused = false if active else true
			if chibi_input != null:
				chibi_input.set_menu_open(true)


## Show a modal choice over the journal or gameplay until the guest responds.
func show_lan_transfer_offer(destination_name: String) -> void:
	if not is_inside_tree() or _root == null:
		return
	var tree := get_tree()
	if tree == null:
		return
	var transfer_overlay := tree.root.get_node_or_null("LanRegionTransferOverlay")
	if is_instance_valid(transfer_overlay) and transfer_overlay.has_method("is_offer_active") \
			and bool(transfer_overlay.call("is_offer_active")):
		return
	set_lan_multiplayer_active(true)
	if not menu_open:
		_lan_transfer_offer_opened_menu = true
		set_menu_open(true)
	if not is_instance_valid(_lan_transfer_offer_dialog):
		var dialog_script := load(LAN_TRANSFER_OFFER_DIALOG_PATH) as GDScript
		if dialog_script == null:
			push_error("Could not load the guest region transfer prompt.")
			if _lan_transfer_offer_opened_menu:
				_lan_transfer_offer_opened_menu = false
				set_menu_open(false)
			return
		_lan_transfer_offer_dialog = dialog_script.new() as Control
		_lan_transfer_offer_dialog.name = "LanTransferOfferDialog"
		_lan_transfer_offer_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
		_root.add_child(_lan_transfer_offer_dialog)
		_lan_transfer_offer_dialog.connect(
			"response_requested", _on_lan_transfer_offer_response
		)
	_lan_transfer_offer_dialog.call("present", destination_name)


## Hide the prompt after cancellation, transfer, or return to the Atlas.
func hide_lan_transfer_offer() -> void:
	if is_instance_valid(_lan_transfer_offer_dialog):
		_lan_transfer_offer_dialog.hide()
	if _lan_transfer_offer_opened_menu:
		_lan_transfer_offer_opened_menu = false
		if menu_open and is_inside_tree():
			set_menu_open(false)
		elif is_inside_tree():
			var tree := get_tree()
			if tree != null and tree.paused != _previously_paused:
				tree.paused = _previously_paused
	elif menu_open and is_inside_tree() and is_instance_valid(_journal) and _journal.is_inside_tree():
		_journal.focus_active_page.call_deferred()


func _lan_transfer_offer_is_visible() -> bool:
	return is_instance_valid(_lan_transfer_offer_dialog) and _lan_transfer_offer_dialog.is_visible_in_tree()


func _on_lan_transfer_offer_response(follow: bool) -> void:
	if is_instance_valid(_journal) and _journal.is_inside_tree():
		_journal.lan_transfer_response_requested.emit(follow)
	else:
		lan_transfer_response_requested.emit(follow)
	hide_lan_transfer_offer()


func _respond_to_lan_transfer_offer(follow: bool) -> void:
	if _lan_transfer_offer_is_visible():
		_lan_transfer_offer_dialog.call("respond", follow)


## Freeze the guest's local runner while the host snapshot is stale or reconnecting.
## Networking remains live, so this intentionally does not pause SceneTree.
func set_colony_network_waiting(waiting: bool) -> void:
	var changed := _colony_network_waiting != waiting
	_colony_network_waiting = waiting
	_notify_presentation_multiplayer_state()
	if not changed:
		return
	if waiting and _console_open:
		_close_console_editor()
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	if waiting and chibi_input != null:
		_colony_waiting_prior_input_menu_open = chibi_input.is_menu_open()
	_reset_touches()
	if is_instance_valid(_expression_picker):
		_expression_picker.close_picker()
		_expression_picker.refresh_trigger_layout()
	if chibi_input != null:
		chibi_input.set_menu_open(
			true if waiting else (_colony_waiting_prior_input_menu_open or menu_open)
		)
		chibi_input.set_gameplay_input_suppressed(_gameplay_input_suppressed or _colony_network_waiting)
	if waiting:
		if not _owns_quit_on_back:
			_prior_quit_on_back = tree.quit_on_go_back
			_owns_quit_on_back = true
			_quit_policy_tree = tree
		tree.quit_on_go_back = false
	else:
		_restore_quit_on_back_if_idle()
	_sync_visibility()


func show_colony_reconnect(status: String, destination_id: StringName = &"") -> void:
	if not is_inside_tree() or _root == null:
		return
	_colony_reconnect_destination_id = destination_id
	set_colony_network_waiting(true)
	if not is_instance_valid(_colony_reconnect_dialog):
		var dialog_script := load(COLONY_RECONNECT_DIALOG_PATH) as GDScript
		if dialog_script == null:
			push_error("Could not load the guest reconnect screen.")
			return
		_colony_reconnect_dialog = dialog_script.new() as Control
		_colony_reconnect_dialog.name = "ColonyReconnectDialog"
		_root.add_child(_colony_reconnect_dialog)
		_colony_reconnect_dialog.connect(
			"back_to_atlas_requested", _return_to_reconnect_atlas, CONNECT_DEFERRED
		)
	_colony_reconnect_dialog.call("show_connection_status", status)


func update_colony_reconnect_status(status: String) -> void:
	if is_instance_valid(_colony_reconnect_dialog):
		_colony_reconnect_dialog.call("update_connection_status", status)


func hide_colony_reconnect() -> void:
	if is_instance_valid(_colony_reconnect_dialog):
		_colony_reconnect_dialog.hide()
	set_colony_network_waiting(false)


func _return_to_reconnect_atlas() -> void:
	return_to_atlas(_colony_reconnect_destination_id)


## Return to a playable postcard, keeping the optional notice for the Atlas screen.
func return_to_atlas(destination_id: StringName, notice: String = "") -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	var colony_lan := get_node_or_null("/root/ColonyLan")
	if is_instance_valid(colony_lan) and colony_lan.has_method("stop"):
		colony_lan.call("stop")
	hide_lan_transfer_offer()
	_previously_paused = false
	if menu_open:
		set_menu_open(false)
	var main_menu_script := load(MAIN_MENU_SCRIPT_PATH) as GDScript
	if main_menu_script == null:
		push_error("Could not load the Atlas return route.")
		return
	if notice.is_empty():
		main_menu_script.request_atlas_return(destination_id)
	else:
		main_menu_script.request_atlas_return(destination_id, notice)
	tree.paused = false
	var result := tree.change_scene_to_file(TITLE_SCENE_PATH)
	if result != OK:
		push_error("Could not return to the %s postcard: %s" % [destination_id, error_string(result)])


## Show one short, non-modal alert after the active world confirms a missing chunk asset.
func show_chunk_unavailable_alert() -> void:
	if _chunk_unavailable_alert == null or _chunk_alert_timer == null or _chunk_alert_timer.time_left > 0.0:
		return
	_chunk_alert_timer.start()
	_sync_visibility()
	_position_chunk_unavailable_alert()


func _layout() -> void:
	var layout_bounds: Rect2 = SAFE_AREA_SCRIPT.view_bounds(get_viewport())
	if layout_bounds != _bounds:
		_reset_touches()
		_bounds = layout_bounds

	_layout_scale = clampf(minf(_bounds.size.x / 520.0, _bounds.size.y / 450.0), 0.55, 1.0)
	_hotbar_hud.layout_slots(_bounds)
	if _pickup_feedback != null:
		_pickup_feedback.set_safe_bounds(_bounds)
	_position_chunk_unavailable_alert()
	var corner := _bounds.end
	_place_circle(_circles[Role.JUMP], corner + Vector2(-85, -85) * _layout_scale, 110.0)
	_place_circle(_circles[Role.SLIDE], corner + Vector2(-214, -79) * _layout_scale, 92.0)
	_place_circle(_circles[Role.GRIP], corner + Vector2(-326, -79) * _layout_scale, 86.0)
	_circles[Role.PICKUP].hit_padding = 12.0
	_place_circle(_circles[Role.PICKUP], corner + Vector2(-78, -206) * _layout_scale, 90.0)
	if _pickup_feedback != null:
		_pickup_feedback.set_touch_action_rect(_circles[Role.PICKUP].get_global_rect().grow(
			_circles[Role.PICKUP].hit_padding
		))
	var gear_center := Vector2(corner.x, _bounds.position.y) + Vector2(-56.0, 52.0) * _layout_scale
	_circles[Role.GEAR].hit_padding = 14.0 * _layout_scale
	_place_circle(_circles[Role.GEAR], gear_center, 72.0)
	var expressions_diameter := 64.0
	var expressions_center := gear_center + Vector2(0.0, 36.0 + 16.0 + expressions_diameter * 0.5) * _layout_scale
	_place_circle(_circles[Role.EXPRESSIONS], expressions_center, expressions_diameter)
	_position_chunk_unavailable_alert()
	if _console_touch_button != null:
		_console_touch_button.size = Vector2(128.0, 48.0) * _layout_scale
		_console_touch_button.position = Vector2(
			_bounds.get_center().x - _console_touch_button.size.x * 0.5,
			_bounds.position.y + 16.0 * _layout_scale
		)


func _place_circle(circle: Circle, center: Vector2, diameter: float) -> void:
	circle.size = Vector2.ONE * diameter * _layout_scale
	circle.position = center - circle.size * 0.5


func set_touch_visible(show_controls: bool) -> void:
	if touch_visible != show_controls:
		_reset_touches()
	touch_visible = show_controls
	if chibi_input != null:
		chibi_input.set_touch_mode(touch_visible)
	if _pickup_feedback != null:
		_pickup_feedback.set_touch_controls_visible(touch_visible)
	if is_instance_valid(_console_hud):
		_console_hud.call("set_touch_layout", _mobile or touch_visible)
	_sync_visibility()
	_refresh_menu_labels()
	if is_instance_valid(_expression_picker):
		_expression_picker.refresh_trigger_layout()


func set_menu_open(open_menu: bool) -> void:
	if menu_open == open_menu:
		return
	if open_menu and _console_open:
		_close_console_editor()
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	if open_menu and is_instance_valid(story_book):
		if not story_book.can_open():
			return
		story_book.before_open()
	_reset_touches()
	menu_open = open_menu
	if chibi_input != null:
		chibi_input.set_menu_open(menu_open or _colony_network_waiting)
	_sync_visibility()
	if is_instance_valid(_expression_picker):
		_expression_picker.refresh_trigger_layout()
	if menu_open:
		_previously_paused = tree.paused
		_menu_owner_tree = tree
		tree.paused = false if _lan_multiplayer_active else true
		if not _owns_quit_on_back:
			_prior_quit_on_back = tree.quit_on_go_back
			_owns_quit_on_back = true
			_quit_policy_tree = tree
		tree.quit_on_go_back = false
		_prepare_journal()
		if is_instance_valid(story_book):
			story_book.opened(_journal)
		_pause_focus_after_capture = DisplayServer.get_name() != "headless"
		_start_pause_capture()
	else:
		_pause_focus_after_capture = false
		_cancel_pause_capture()
		_recapture_after_focus = false
		_journal.close_guide()
		# SceneTree checks its quit policy after the HUD receives the notification.
		_restore_quit_on_back_if_idle()
		tree.paused = _previously_paused
		_menu_owner_tree = null
		if is_instance_valid(story_book):
			story_book.closed()
	if _placement_menu_state.is_valid():
		_placement_menu_state.call(menu_open)


func _on_system_back_guard_elapsed() -> void:
	_restore_quit_on_back_if_idle()


func _restore_quit_on_back_if_idle() -> void:
	if not _system_back_guard.is_stopped() or menu_open or _colony_network_waiting \
			or _console_open or _world_modal \
			or (is_instance_valid(_expression_picker) and _expression_picker.is_open()):
		return
	_restore_quit_on_back()


func _restore_quit_on_back() -> void:
	if _owns_quit_on_back:
		var tree := _quit_policy_tree
		if not is_instance_valid(tree) and is_inside_tree():
			tree = get_tree()
		if is_instance_valid(tree):
			tree.quit_on_go_back = _prior_quit_on_back
		_owns_quit_on_back = false
		_quit_policy_tree = null


func _quit_to_main_menu() -> void:
	if not menu_open or not is_inside_tree():
		return
	if is_instance_valid(story_book):
		story_book.confirm_exit()
		return
	if not pause_atlas_return_destination.is_empty():
		return_to_atlas(pause_atlas_return_destination)
		return
	var tree := get_tree()
	if tree == null:
		return
	var result := tree.change_scene_to_file(TITLE_SCENE_PATH)
	if result != OK:
		push_error("Could not return to the main menu: %s" % error_string(result))
		return
	_previously_paused = false
	tree.paused = false


func _sync_visibility() -> void:
	if _console_only:
		_touch_root.hide()
		_circles[Role.GEAR].hide()
		_circles[Role.EXPRESSIONS].hide()
		_hotbar_hud.hide()
		_menu_root.hide()
		if _pickup_feedback != null:
			_pickup_feedback.set_enabled(false)
		if _chunk_unavailable_alert != null:
			_chunk_unavailable_alert.hide()
		if _console_touch_button != null:
			_console_touch_button.visible = (_mobile or touch_visible) and not _world_modal \
				and not _gameplay_input_suppressed and not _console_open and _is_touch_console_available()
		return
	_circles[Role.GRIP].visible = chibi_input != null and chibi_input.has_method("has_touch_grip") \
		and bool(chibi_input.call("has_touch_grip"))
	_touch_root.visible = touch_visible and not menu_open and not _colony_network_waiting and not _console_open
	_circles[Role.GEAR].visible = (_mobile or touch_visible) and not menu_open and not _colony_network_waiting and not _console_open
	_circles[Role.EXPRESSIONS].visible = (_mobile or touch_visible) and not menu_open and not _colony_network_waiting \
		and not _gameplay_input_suppressed and not _console_open and is_instance_valid(_expression_picker)
	if _console_touch_button != null:
		_console_touch_button.visible = (_mobile or touch_visible) and not menu_open \
			and not _colony_network_waiting and not _world_modal and not _gameplay_input_suppressed \
			and not _console_open and _is_touch_console_available()
	_hotbar_hud.visible = not menu_open and not _colony_network_waiting and not _console_open
	if _pickup_feedback != null:
		_pickup_feedback.set_enabled(not menu_open and not _colony_network_waiting and not _console_open)
	if _chunk_unavailable_alert != null:
		_chunk_unavailable_alert.visible = not menu_open and not _colony_network_waiting and not _console_open and _chunk_alert_timer != null \
			and _chunk_alert_timer.time_left > 0.0
	_menu_root.visible = menu_open

func _set_accessibility_label(control: Control, accessible_name: String) -> void:
	for property: Dictionary in control.get_property_list():
		if str(property.get("name", "")) == "accessibility_name":
			control.set("accessibility_name", accessible_name)
			return


func _build_chunk_unavailable_alert() -> void:
	_chunk_unavailable_alert = PaperStatusCard.new()
	_chunk_unavailable_alert.name = "ChunkUnavailableAlert"
	_chunk_unavailable_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chunk_unavailable_alert.focus_mode = Control.FOCUS_NONE
	_root.add_child(_chunk_unavailable_alert)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 2)
	_chunk_unavailable_alert.add_child(content)
	var heading := Label.new()
	heading.text = "Trail unavailable"
	heading.custom_minimum_size = Vector2(0.0, 20.0)
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", PaperStatusCard.status_color(true))
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(heading)
	var detail := Label.new()
	detail.text = "You can keep exploring nearby."
	detail.custom_minimum_size = Vector2(0.0, 18.0)
	detail.add_theme_font_size_override("font_size", 13)
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(detail)
	_chunk_alert_timer = Timer.new()
	_chunk_alert_timer.name = "ChunkUnavailableAlertTimer"
	_chunk_alert_timer.one_shot = true
	_chunk_alert_timer.wait_time = 4.5
	_chunk_alert_timer.timeout.connect(_sync_visibility)
	add_child(_chunk_alert_timer)
	_chunk_unavailable_alert.hide()


func _position_chunk_unavailable_alert() -> void:
	if _chunk_unavailable_alert == null:
		return
	var top_offset := 16.0
	_chunk_unavailable_alert.position = _bounds.position + Vector2(16.0, top_offset)
	_chunk_unavailable_alert.size = Vector2(maxf(180.0, minf(330.0, _bounds.size.x - 32.0)), 70.0)


func _refresh_menu_labels() -> void:
	if _journal != null:
		_journal.set_hud_state(touch_visible)


func update_hud(state_name: String, flow_level: float, speed_mps: float, scarf_available: bool = false, scarf_active: bool = false) -> void:
	if scarf_active and not _scarf_active and _has_normal_jump_action(state_name) and _owners.values().has(Role.JUMP) and is_instance_valid(chibi_input):
		# Keep the owning finger attached to Jump until it lifts, but cancel its held/queued input.
		# It cannot also trigger the newly displayed Drop action when the finger lifts.
		chibi_input.set_touch_jump(false, true)
		_circles[Role.JUMP].held = false
		_circles[Role.JUMP].queue_redraw()
	if state_name == _state_name and scarf_available == _scarf_available and scarf_active == _scarf_active:
		return
	_state_name = state_name
	_scarf_available = scarf_available
	_scarf_active = scarf_active
	var jump := ["Jump", "jump"]
	var slide := ["Slide", "slide"]
	match state_name:
		"PoolSwim":
			jump = ["Rise", "swim_up"]
			slide = ["Dive", "dive"]
		"LedgeHang":
			jump = ["Climb Up", "ledge"]
			slide = ["Drop", "drop"]
		"LedgeShimmy", "LedgeCorner":
			slide = ["Drop", "drop"]
		"RopeLine", "ZipLine":
			jump = ["Jump Off", "off"]
			slide = ["Drop", "drop"]
		"RopeSwing":
			jump = ["Jump Off", "off"]
	var normal_jump_action: bool = jump[1] == "jump"
	if scarf_active and normal_jump_action:
		jump = ["Drop", "drop"]
	elif scarf_available and normal_jump_action:
		jump = ["Glide", "parachute"]
	_set_caption(_circles[Role.JUMP], jump[0], jump[1])
	if _circles[Role.JUMP].inactive:
		_circles[Role.JUMP].inactive = false
		_circles[Role.JUMP].queue_redraw()
	_set_caption(_circles[Role.SLIDE], slide[0], slide[1])
	_circles[Role.SLIDE].visible = state_name != "RopeSwing"


func set_pickup_available(available: bool, icon: Texture2D = null, item_name: String = "") -> void:
	if _pickup_available == available and _pickup_icon == icon and _pickup_name == item_name:
		return
	_pickup_available = available
	_pickup_icon = icon
	_pickup_name = item_name
	var button: Circle = _circles.get(Role.PICKUP)
	if button != null:
		button.visible = available
		if button.item_icon != icon:
			button.item_icon = icon
		button.queue_redraw()
		var readable_name := item_name if not item_name.is_empty() else "item"
		button.accessibility_name = "Pick up %s" % readable_name if available else "Pick up"
		button.accessibility_description = "Within reach. Tap the highlighted item icon to pick it up." \
			if available else ""
		button.tooltip_text = button.accessibility_name if available else ""
	if _pickup_feedback != null:
		_pickup_feedback.set_pickup_available(available, icon, item_name)


func show_pickup_rejected(message: String) -> void:
	if _pickup_feedback != null:
		_pickup_feedback.show_rejected(message)


func show_first_steps_gear_hint_for_pickup(
		result: Dictionary, already_assigned: bool = false) -> void:
	if _pickup_feedback != null:
		_pickup_feedback.show_first_steps_gear_hint_for_pickup(result, already_assigned)


func _has_normal_jump_action(state_name: String) -> bool:
	return state_name not in ["PoolSwim", "LedgeHang", "RopeLine", "ZipLine", "RopeSwing"]


func _set_caption(circle: Circle, caption: String, symbol: String) -> void:
	circle.caption = caption
	circle.symbol = symbol
	circle.queue_redraw()


func _handle_menu_back() -> void:
	if menu_open and is_instance_valid(story_book) and story_book.back():
		return
	if menu_open and _journal.close_guide():
		return
	set_menu_open(not menu_open)


## A world tool such as the arranging view takes over input and the screen. The
## HUD steps aside without consuming events, and the runner waits with a free pointer.
func set_world_modal(active: bool, handles_system_back: bool = false) -> void:
	if _world_modal == active:
		_world_modal_handles_system_back = active and handles_system_back
		return
	if active and handles_system_back:
		_world_modal_prior_focus = get_viewport().gui_get_focus_owner()
		if _console_open and is_instance_valid(_console_prior_focus):
			_world_modal_prior_focus = _console_prior_focus
	if active and _console_open:
		_close_console_editor()
	_world_modal = active
	_world_modal_handles_system_back = active and handles_system_back
	if _world_modal_handles_system_back:
		if not _owns_quit_on_back:
			_prior_quit_on_back = get_tree().quit_on_go_back
			_owns_quit_on_back = true
			_quit_policy_tree = get_tree()
		get_tree().quit_on_go_back = false
	_reset_touches()
	if active and is_instance_valid(_expression_picker):
		_expression_picker.close_picker()
	_root.visible = not active
	if chibi_input != null:
		if active:
			chibi_input.set_gameplay_input_suppressed(true)
			chibi_input.set_menu_open(true)
		else:
			chibi_input.set_menu_open(menu_open)
			chibi_input.set_gameplay_input_suppressed(_gameplay_input_suppressed)
	if is_instance_valid(_expression_picker):
		_expression_picker.refresh_trigger_layout()
	if not active:
		var restore_focus := _world_modal_prior_focus
		_world_modal_prior_focus = null
		if is_instance_valid(restore_focus) and restore_focus.is_visible_in_tree() \
				and restore_focus.focus_mode != Control.FOCUS_NONE:
			restore_focus.grab_focus.call_deferred()
		_restore_quit_on_back_if_idle()


## The Atlas may cover a newly loaded Rooftop while rendering warmup runs.
## Clear any active touch ownership and ignore HUD interaction until reveal ends.
func set_gameplay_input_suppressed(suppressed: bool) -> void:
	if _gameplay_input_suppressed == suppressed:
		return
	if suppressed and _console_open:
		_close_console_editor()
	_gameplay_input_suppressed = suppressed
	_reset_touches()
	if suppressed and is_instance_valid(_expression_picker):
		_expression_picker.close_picker()
		_expression_picker.refresh_trigger_layout()
	if chibi_input != null:
		chibi_input.set_menu_open(menu_open or _colony_network_waiting)
		chibi_input.set_gameplay_input_suppressed(_gameplay_input_suppressed or _colony_network_waiting)
	_sync_visibility()


func _console_open_text_for_key(event: InputEventKey) -> String:
	if not event.pressed or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return "__not_console_key__"
	if event.unicode == "/".unicode_at(0) or (event.keycode == KEY_SLASH and not event.shift_pressed):
		return "/"
	if event.unicode == "`".unicode_at(0) \
			or ((event.keycode == KEY_QUOTELEFT or event.physical_keycode == KEY_QUOTELEFT) and not event.shift_pressed):
		return ""
	return "__not_console_key__"


func _is_touch_console_available() -> bool:
	return is_instance_valid(_console_session) \
		and bool(_console_session.call("is_touch_console_available"))


func _on_console_developer_mode_changed() -> void:
	_sync_visibility()


func _on_console_touch_pressed() -> void:
	if not _is_touch_console_available() or not _can_open_console_editor():
		return
	_open_console_editor("")


func _can_open_console_editor() -> bool:
	if not is_instance_valid(_console_hud) or not is_instance_valid(_console_session) \
			or menu_open or get_tree() == null or get_tree().paused \
			or _world_modal or _colony_network_waiting or _gameplay_input_suppressed \
			or _lan_transfer_offer_is_visible():
		return false
	if is_instance_valid(_expression_picker) and _expression_picker.is_open():
		return false
	var focus_owner := get_viewport().gui_get_focus_owner()
	return not (focus_owner is LineEdit or focus_owner is TextEdit)


func _open_console_editor(initial_text: String) -> void:
	if _console_open or not _can_open_console_editor():
		return
	_console_open = true
	_console_prior_focus = get_viewport().gui_get_focus_owner()
	_console_prior_mouse_mode = Input.mouse_mode
	_console_prior_input_menu_open = chibi_input != null and chibi_input.is_menu_open()
	if not _owns_quit_on_back:
		_prior_quit_on_back = get_tree().quit_on_go_back
		_owns_quit_on_back = true
		_quit_policy_tree = get_tree()
	get_tree().quit_on_go_back = false
	_reset_touches()
	if chibi_input != null:
		chibi_input.set_gameplay_input_suppressed(true)
		chibi_input.set_menu_open(true)
	_sync_visibility()
	_console_hud.call("open_editor", initial_text)
	console_open_changed.emit(true)


func _close_console_editor() -> void:
	if not _console_open:
		return
	_console_open = false
	if is_instance_valid(_console_hud):
		_console_hud.call("close_editor")
	_reset_touches()
	if chibi_input != null:
		chibi_input.set_menu_open(
			_console_prior_input_menu_open or menu_open or _colony_network_waiting or _world_modal
		)
		chibi_input.set_gameplay_input_suppressed(
			_gameplay_input_suppressed or _colony_network_waiting or _world_modal
		)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _console_prior_mouse_mode
	_restore_quit_on_back_if_idle()
	var restore_focus := _console_prior_focus
	_console_prior_focus = null
	if is_instance_valid(restore_focus) and restore_focus.is_visible_in_tree() \
			and restore_focus.focus_mode != Control.FOCUS_NONE:
		restore_focus.grab_focus.call_deferred()
	_sync_visibility()
	console_open_changed.emit(false)


func _on_console_submitted(line: String) -> void:
	_close_console_editor()
	if is_instance_valid(_console_session):
		_console_session.call_deferred("execute_line", line)


func _input(event: InputEvent) -> void:
	if is_instance_valid(story_book) and not menu_open and not _console_open and event is InputEventKey:
		var editor := get_viewport().gui_get_focus_owner()
		if editor is LineEdit or editor is TextEdit:
			return
	if _console_only:
		if _world_modal:
			return
		if _console_open:
			if event is InputEventScreenTouch or event is InputEventScreenDrag:
				_journal_pointer.forward(get_viewport(), event)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed(&"ui_cancel") and not event.is_echo():
				handle_console_system_back()
				get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and _can_open_console_editor():
			var initial_text := _console_open_text_for_key(event as InputEventKey)
			if initial_text != "__not_console_key__":
				_open_console_editor(initial_text)
				get_viewport().set_input_as_handled()
		return
	if _world_modal:
		return
	var gamepad_pause: bool = event is InputEventJoypadButton \
		and event.button_index == JOY_BUTTON_START and event.pressed
	if _console_open:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			_journal_pointer.forward(get_viewport(), event)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
			handle_console_system_back()
			get_viewport().set_input_as_handled()
		return
	if _lan_transfer_offer_is_visible() and (event.is_action_pressed(&"ui_cancel") or gamepad_pause):
		_respond_to_lan_transfer_offer(false)
		get_viewport().set_input_as_handled()
		return
	if _colony_network_waiting:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			_journal_pointer.forward(get_viewport(), event)
		return
	if _gameplay_input_suppressed and not (menu_open and is_instance_valid(story_book)):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not menu_open and not get_tree().paused:
		var initial_text := _console_open_text_for_key(event as InputEventKey)
		if initial_text != "__not_console_key__" and _can_open_console_editor():
			_open_console_editor(initial_text)
			get_viewport().set_input_as_handled()
			return
	if not menu_open and not get_tree().paused:
		var requested_page := _page_for_menu_shortcut(event)
		if requested_page >= 0:
			_open_journal_page(requested_page)
			get_viewport().set_input_as_handled()
			return
	if not menu_open and _hotbar_hud != null:
		if event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.pressed and not key_event.echo \
					and not (key_event.shift_pressed or key_event.alt_pressed or key_event.ctrl_pressed or key_event.meta_pressed):
				for slot in PlayerHotbar.SLOT_COUNT:
					var action := StringName(HOTBAR_ACTION_PREFIX + str(slot + 1))
					if key_event.is_action_pressed(action, false, true):
						_hotbar_hud.select_slot(slot)
						get_viewport().set_input_as_handled()
						return
		if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			if _hotbar_hud.hotbar != null:
				_hotbar_hud.hotbar.cycle(-1 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1)
				_hotbar_hud.refresh()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"ui_accept") and not event.is_echo() \
			and _circles[Role.EXPRESSIONS].visible and _circles[Role.EXPRESSIONS].has_focus():
		if is_instance_valid(_expression_picker):
			_expression_picker.open_picker()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"ui_cancel") or gamepad_pause:
		if handle_expression_system_back():
			get_viewport().set_input_as_handled()
			return
		if not _system_back_guard.is_stopped() and not menu_open:
			get_viewport().set_input_as_handled()
			return
		_handle_menu_back()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_touch"):
		set_touch_visible(not touch_visible)
		get_viewport().set_input_as_handled()
	elif menu_open:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			get_viewport().set_input_as_handled()
			if event.device != InputEvent.DEVICE_ID_EMULATION and not _journal.handle_map_raw_touch(event):
				_journal_pointer.forward(get_viewport(), event)
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		var handled := _placement_touch.is_valid() and bool(_placement_touch.call(event))
		if not handled:
			handled = _handle_touch(event) if event is InputEventScreenTouch else _handle_drag(event)
		if handled:
			get_viewport().set_input_as_handled()


func _page_for_menu_shortcut(event: InputEvent) -> int:
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo \
				or key.shift_pressed or key.alt_pressed or key.ctrl_pressed or key.meta_pressed:
			return -1
	elif event is InputEventJoypadButton:
		# The D-pad moves focus while the Expressions picker is open.
		if is_instance_valid(_expression_picker) and _expression_picker.is_open():
			return -1
	else:
		return -1
	if event.is_action_pressed(&"open_map", false, true):
		return Journal.Page.MAP
	if event.is_action_pressed(&"open_journal", false, true):
		return Journal.Page.JOURNAL
	if event.is_action_pressed(&"open_inventory", false, true):
		return Journal.Page.GEAR
	return -1


func _handle_touch(event: InputEventScreenTouch) -> bool:
	if event.canceled or not event.pressed:
		if _owners.has(event.index):
			var role := _owners[event.index]
			_owners.erase(event.index)
			_release_role(role, event.position, event.canceled)
			return true
		return menu_open
	if _owners.has(event.index):
		return true
	var role := _role_at(event.position)
	if role == Role.NONE or role in _owners.values():
		return menu_open
	_owners[event.index] = role
	_press_role(role, event.position)
	return true


func _role_at(point: Vector2) -> int:
	if is_instance_valid(_console_touch_button) and _console_touch_button.is_visible_in_tree() \
			and _console_touch_button.get_global_rect().grow(8.0 * _layout_scale).has_point(point):
		return Role.CONSOLE
	if _hotbar_hud != null and _hotbar_hud.is_visible_in_tree() \
			and _hotbar_hud.get_global_rect().has_point(point):
		var hotbar_slot := _hotbar_hud.slot_at(point)
		if hotbar_slot >= 0:
			return Role.HOTBAR_1 + hotbar_slot
		return Role.NONE
	if _circles[Role.GEAR].contains_point(point):
		return Role.GEAR
	if _circles[Role.EXPRESSIONS].contains_point(point):
		return Role.EXPRESSIONS
	if not touch_visible or not _bounds.has_point(point):
		return Role.NONE
	# A tappable prompt in the world, such as the Arrange sign, keeps its own touches.
	for prompt: Control in get_tree().get_nodes_in_group(&"touch_prompts"):
		if prompt.get_global_rect().grow(16.0).has_point(point):
			return Role.NONE
	for role in ACTION_ROLES:
		if _circles[role].contains_point(point):
			return role
	if point.x >= _bounds.get_center().x:
		return Role.LOOK
	if point.y >= _bounds.position.y + _bounds.size.y * 0.45:
		return Role.MOVE
	return Role.NONE


func _press_role(role: int, point: Vector2) -> void:
	if role == Role.CONSOLE:
		_console_touch_button.button_pressed = true
		_console_touch_button.grab_focus()
		return
	if _circles.has(role):
		_circles[role].held = true
		_circles[role].queue_redraw()
	if role == Role.MOVE:
		_stick_origin = point
		_place_circle(_stick, point, 144.0)
		_stick.show()
	if role >= Role.HOTBAR_1 and role <= Role.HOTBAR_6:
		if _hotbar_hud.hotbar != null:
			_hotbar_hud.hotbar.select(role - Role.HOTBAR_1)
			_hotbar_hud.refresh()
		return
	if chibi_input == null:
		return
	match role:
		Role.JUMP:
			if not _circles[Role.JUMP].inactive:
				chibi_input.set_touch_jump(true)
		Role.SLIDE:
			chibi_input.set_touch_slide(true)
		Role.GRIP:
			if chibi_input.has_method("set_touch_grip"):
				chibi_input.call("set_touch_grip", true)
		Role.PICKUP:
			chibi_input.trigger_touch_pickup()


func _release_role(role: int, point: Vector2, canceled: bool) -> void:
	if role == Role.CONSOLE:
		_console_touch_button.button_pressed = false
		if not canceled and _console_touch_button.get_global_rect().grow(8.0 * _layout_scale).has_point(point):
			_console_touch_button.pressed.emit()
		return
	if _circles.has(role):
		_circles[role].held = false
		_circles[role].queue_redraw()
	match role:
		Role.MOVE:
			_stick.hide()
			_stick.stick_offset = Vector2.ZERO
			if chibi_input != null:
				chibi_input.set_touch_move(Vector2.ZERO)
		Role.JUMP:
			if chibi_input != null:
				chibi_input.set_touch_jump(false, canceled)
		Role.SLIDE:
			if chibi_input != null:
				chibi_input.set_touch_slide(false, canceled)
		Role.GRIP:
			if chibi_input != null and chibi_input.has_method("set_touch_grip"):
				chibi_input.call("set_touch_grip", false)
		Role.PICKUP:
			if chibi_input != null and canceled:
				chibi_input.cancel_touch_pickup()
		Role.GEAR:
			if not canceled and _circles[role].contains_point(point):
				set_menu_open(true)
		Role.EXPRESSIONS:
			if not canceled and _circles[role].contains_point(point) and is_instance_valid(_expression_picker):
				_expression_picker.open_picker()

func _handle_drag(event: InputEventScreenDrag) -> bool:
	if not _owners.has(event.index):
		return menu_open
	if _owners[event.index] == Role.CONSOLE:
		return true
	if chibi_input == null:
		return true
	match _owners[event.index]:
		Role.MOVE:
			var reach := STICK_RANGE * _layout_scale
			var deadzone := STICK_DEADZONE * _layout_scale
			var offset := (event.position - _stick_origin).limit_length(reach)
			var magnitude := clampf(inverse_lerp(deadzone, reach, offset.length()), 0.0, 1.0)
			_stick.stick_offset = offset
			_stick.queue_redraw()
			chibi_input.set_touch_move(offset.normalized() * magnitude)
		Role.LOOK:
			var window_size := DisplayServer.window_get_size()
			var shorter_side := mini(window_size.x, window_size.y)
			var delta := event.screen_relative * (720.0 / shorter_side) if shorter_side > 0 else event.relative
			chibi_input.add_touch_look(delta)
	return true


func _open_journal_page(page: int) -> void:
	set_menu_open(true)
	_journal.select_page(page)


func _reset_touches() -> void:
	if _placement_cancel_touches.is_valid():
		_placement_cancel_touches.call()
	if is_instance_valid(_journal):
		_journal.reset_map_gestures()
	_journal_pointer.reset(get_viewport())
	_owners.clear()
	if _stick != null:
		_stick.stick_offset = Vector2.ZERO
		_stick.hide()
	for circle in _circles.values():
		if circle.held:
			circle.held = false
			circle.queue_redraw()
	if is_instance_valid(_console_touch_button):
		_console_touch_button.set_pressed_no_signal(false)
	if is_instance_valid(chibi_input):
		chibi_input.clear_touch_input()
