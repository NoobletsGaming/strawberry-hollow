extends "res://features/character_practice/character_practice.gd"
## Rooftop Gym adapter for the reusable Chibi actor. The authored course keeps
## its original fixtures, while this player uses standard run, jump, and roll.

const Journal := preload("res://ui/menu/journal/pause_journal.gd")
const Gym := preload("res://levels/rooftop_gym/scripts/rooftop_gym_controller.gd")
const ProgressProvider := preload("res://ui/hud/journal_level_progress_provider.gd")
const ORIGINAL_GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"

const WaterBody3D := preload("res://features/water/scripts/water_body_3d.gd")

const CAMERA_ARM_LENGTH := 2.3
const CAMERA_FOV := 59.0
const CAMERA_PIVOT_OFFSET := Vector3(0.24, 0.94, 0.0)
const CAMERA_ZOOM_MIN := 1.9
const CAMERA_ZOOM_MAX := 3.7
const CAMERA_ZOOM_STEP := 0.125
const SAFE_FALL_Y := -10.0
const WATER_RECOVERY_DEPTH := 0.15

var _journal: Journal
var _show_touch_controls := false
var _water_bodies: Array[WaterBody3D] = []
var _station_interactor: Node


func _init() -> void:
	player_path = NodePath("Player")
	playground_hud_path = NodePath()


func _ready() -> void:
	super._ready()
	_show_touch_controls = _touch_layout
	_journal.set_hud_state(_show_touch_controls, false)
	if is_instance_valid(player):
		player.camera_target_offset = CAMERA_PIVOT_OFFSET
		player.camera_zoom_min = CAMERA_ZOOM_MIN
		player.camera_zoom_max = CAMERA_ZOOM_MAX
		player.camera_zoom_step = CAMERA_ZOOM_STEP
		player.camera_arm.spring_length = CAMERA_ARM_LENGTH
		player.camera.fov = CAMERA_FOV
		player.refresh_camera_target()
		_station_interactor = player.get_node_or_null("StationInteractor")
		var traversal_controller := player.chibi.get_node_or_null("TraversalController")
		if is_instance_valid(traversal_controller) and is_instance_valid(_station_interactor):
			traversal_controller.set(
				"external_priority_owner_path",
				traversal_controller.get_path_to(_station_interactor)
			)
	if is_instance_valid(touch_controls):
		touch_controls.set_grip_enabled(true)
		if not touch_controls.grip_changed.is_connected(_on_touch_grip_changed):
			touch_controls.grip_changed.connect(_on_touch_grip_changed)
	_cache_water_bodies()


func _exit_tree() -> void:
	if is_instance_valid(_station_interactor) and _station_interactor.has_method("set_touch_perch_hold"):
		_station_interactor.call("set_touch_perch_hold", false)
	super._exit_tree()


func _on_touch_grip_changed(pressed: bool) -> void:
	if is_instance_valid(_station_interactor) and _station_interactor.has_method("set_touch_perch_hold"):
		_station_interactor.call("set_touch_perch_hold", pressed)


func resume_game() -> void:
	if not _game_paused:
		return
	_journal.reset_map_gestures()
	_journal.close_guide()
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null and is_instance_valid(player):
		player.set_camera_settings(float(settings.get("sensitivity")), bool(settings.get("invert_y")))
	super.resume_game()
	touch_controls.set_touch_enabled(_show_touch_controls)


func _toggle_journal_touch() -> void:
	_show_touch_controls = not _show_touch_controls
	_journal.set_hud_state(_show_touch_controls, false)


func _physics_process(_delta: float) -> void:
	if _game_paused or not is_instance_valid(player) or not is_instance_valid(player.chibi):
		return
	var feet := player.chibi.global_position
	if feet.y < SAFE_FALL_Y or _is_submerged(feet):
		player.reset_player()
		# Let the motor finish clearing stale acting state on respawn first.
		var face := player.chibi.get_node_or_null("HeroFace")
		if face != null:
			face.call_deferred(&"react", "embarrassed", 1.2)


func _cache_water_bodies() -> void:
	_water_bodies.clear()
	for node in find_children("*", "Node3D", true, false):
		if node is WaterBody3D:
			_water_bodies.append(node as WaterBody3D)


func _is_submerged(feet: Vector3) -> bool:
	for water in _water_bodies:
		if not is_instance_valid(water) or not water.contains_horizontal(feet):
			continue
		var surface_y := water.get_surface_height_at(feet)
		if is_finite(surface_y) and feet.y <= surface_y - WATER_RECOVERY_DEPTH:
			return true
	return false


func _build_desktop_hints() -> void:
	pass


func _build_pause_menu() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseMenu"
	_pause_layer.layer = 40
	add_child(_pause_layer)

	var scrim := ColorRect.new()
	scrim.color = Color(0.08, 0.13, 0.12, 0.76)
	_pause_root = scrim
	_pause_root.name = "PauseRoot"
	_pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_root.hide()
	_pause_layer.add_child(_pause_root)

	_journal = Journal.new()
	_journal.name = "Journal"
	_journal.returns_to_atlas = true
	_journal.configure(_touch_layout)
	_pause_root.add_child(_journal)
	_journal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_journal.bind_level_progress_provider(ProgressProvider.new("Rooftop Parkour Gym"))
	var geometry := LevelMapGeometry.load_for_scene(ORIGINAL_GYM)
	var map_renderer := LevelMapRenderer.new()
	_pause_layer.add_child(map_renderer)
	_journal.bind_level_map(
		geometry, "Rooftop Gym", Gym.map_waypoints_for(Gym.DEFAULT_ZONE_SPAWNS),
		_travel_to_waypoint, _map_character_marker, true, map_renderer.prepare(geometry)
	)
	_journal.resume_requested.connect(resume_game)
	_journal.toggle_touch_requested.connect(_toggle_journal_touch)
	_journal.quit_to_main_menu_requested.connect(return_to_atlas, CONNECT_DEFERRED)
	_resume_button = _journal.find_child("ResumeButton", true, false) as Button


func _input(event: InputEvent) -> void:
	if _game_paused and _journal != null:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			if _journal.handle_map_raw_touch(event):
				get_viewport().set_input_as_handled()
				return
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and _journal.close_guide():
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed(&"open_map", false, true):
			_open_journal_page(Journal.Page.MAP)
			return
		if event.is_action_pressed(&"open_journal", false, true):
			_open_journal_page(Journal.Page.JOURNAL)
			return
		if event.is_action_pressed(&"open_inventory", false, true):
			_open_journal_page(Journal.Page.GEAR)
			return
	super._input(event)


func _open_journal_page(page: int) -> void:
	pause_game()
	_journal.select_page(page)
	get_viewport().set_input_as_handled()


func _travel_to_waypoint(id: StringName) -> bool:
	var index := Gym.MAP_WAYPOINTS.keys().find(id)
	if index < 0 or not is_instance_valid(player) or not is_instance_valid(player.chibi):
		return false
	var destination := to_global(Gym.DEFAULT_ZONE_SPAWNS[index])
	var pose := Transform3D(global_basis, destination)
	player.travel_to.call_deferred(pose)
	return true


func _map_character_marker() -> Dictionary:
	if not is_instance_valid(player) or not is_instance_valid(player.chibi):
		return {}
	return {
		"id": &"local_player",
		"display_name": "Chibi",
		"appearance": {"base": "chibi"},
		"position": to_local(player.chibi.global_position),
	}
