extends "res://features/character_practice/character_practice.gd"
## Rooftop Gym adapter for the reusable Chibi actor. The authored course keeps
## its original fixtures, while this player uses standard run, jump, and roll.

const Journal := preload("res://ui/menu/journal/pause_journal.gd")
const Gym := preload("res://levels/rooftop_gym/scripts/rooftop_gym_controller.gd")
const ProgressProvider := preload("res://ui/hud/journal_level_progress_provider.gd")
const ORIGINAL_GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"

const RunnerWindField3D := preload("res://features/runner/movement/wind_field_3d.gd")
const ChibiActorReadViewScript := preload("res://features/character_adapters/chibi_actor_read_view.gd")
const ChibiPickupAdapterScript := preload("res://features/character_adapters/chibi_pickup_adapter.gd")
const ChibiCarryAdapterScript := preload("res://features/character_adapters/chibi_carry_adapter.gd")
const ChibiWindAdapterScript := preload("res://features/character_adapters/chibi_wind_adapter.gd")
const ChibiWaterAdapterScript := preload("res://features/character_adapters/chibi_water_adapter.gd")
const InventoryHotbarHUDScript := preload("res://ui/hud/inventory_hotbar_hud.gd")
const PickupFeedbackScript := preload("res://ui/hud/pickup_feedback.gd")

const CAMERA_ARM_LENGTH := 2.3
const CAMERA_FOV := 59.0
const CAMERA_PIVOT_OFFSET := Vector3(0.24, 0.94, 0.0)
const CAMERA_ZOOM_MIN := 1.9
const CAMERA_ZOOM_MAX := 3.7
const CAMERA_ZOOM_STEP := 0.125
const SAFE_FALL_Y := -10.0

var world_session: WorldSession
var pickup_adapter: ChibiPickupAdapter
var carry_adapter: ChibiCarryAdapter
var wind_adapter: ChibiWindAdapter
var water_adapter: ChibiWaterAdapter
var actor_read_view: ChibiActorReadView

var gym_root: Node3D
var _journal: Journal
var _show_touch_controls := false
var _station_interactor: Node
var _traversal_controller: Node
var _adapter_hud_layer: CanvasLayer
var _hotbar_hud: InventoryHotbarHUD
var _pickup_feedback: PickupFeedback


func _init() -> void:
	player_path = NodePath("Player")
	playground_hud_path = NodePath()


## Configure when this controller is hosted beside the player in the original Gym.
func configure_gym_host(host: Node3D) -> void:
	gym_root = host
	destination_id = &"rooftop_gym"
	player_path = NodePath("../Player")
	touch_controls_path = NodePath("../PracticeHUD/TouchControls")


func _gym() -> Node3D:
	return gym_root if is_instance_valid(gym_root) else self


func _zone_spawns() -> Array[Vector3]:
	if is_instance_valid(gym_root):
		return gym_root.get("zone_spawns")
	return Gym.DEFAULT_ZONE_SPAWNS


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
		_traversal_controller = player.chibi.get_node_or_null("TraversalController")
		if is_instance_valid(_traversal_controller) and is_instance_valid(_station_interactor):
			_traversal_controller.set(
				"external_priority_owner_path",
				_traversal_controller.get_path_to(_station_interactor)
			)
		if not is_instance_valid(gym_root):
			initialize_gym_world()
	if is_instance_valid(touch_controls):
		touch_controls.set_grip_enabled(true)
		if not touch_controls.grip_changed.is_connected(_on_touch_grip_changed):
			touch_controls.grip_changed.connect(_on_touch_grip_changed)


## Hosted sessions open after the Gym root finishes entering its children.
func initialize_gym_world() -> void:
	if is_instance_valid(world_session) or not is_instance_valid(player):
		return
	world_session = LivingWorld.open(_gym(), &"rooftop_gym", player.chibi, true)
	_setup_character_adapters()


func _exit_tree() -> void:
	if is_instance_valid(water_adapter):
		water_adapter.unbind()
	if is_instance_valid(pickup_adapter):
		pickup_adapter.unbind()
	if is_instance_valid(carry_adapter):
		carry_adapter.unbind()
	if is_instance_valid(wind_adapter):
		wind_adapter.unbind()
	if is_instance_valid(_station_interactor) and _station_interactor.has_method("set_touch_perch_hold"):
		_station_interactor.call("set_touch_perch_hold", false)
	super._exit_tree()


func get_actor_read_view() -> ChibiActorReadView:
	return actor_read_view


func _setup_character_adapters() -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.chibi):
		return
	var presenter := player.chibi.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter

	pickup_adapter = ChibiPickupAdapterScript.new() as ChibiPickupAdapter
	pickup_adapter.name = "PickupAdapter"
	add_child(pickup_adapter)
	pickup_adapter.bind(player.chibi)

	carry_adapter = ChibiCarryAdapterScript.new() as ChibiCarryAdapter
	carry_adapter.name = "CarryAdapter"
	add_child(carry_adapter)
	carry_adapter.bind(
		player.chibi,
		presenter,
		pickup_adapter.inventory,
		pickup_adapter.hotbar,
		Callable(self, &"_is_actor_busy_for_carry")
	)

	wind_adapter = ChibiWindAdapterScript.new() as ChibiWindAdapter
	wind_adapter.name = "WindAdapter"
	add_child(wind_adapter)
	wind_adapter.bind(
		player.chibi,
		presenter,
		_gym().get_node_or_null("WindTunnel") as RunnerWindField3D
	)

	water_adapter = ChibiWaterAdapterScript.new() as ChibiWaterAdapter
	water_adapter.name = "WaterAdapter"
	add_child(water_adapter)
	water_adapter.bind(
		player.chibi, presenter, player, Callable(self, &"_is_actor_busy_for_carry"),
		_traversal_controller as ShTraversalController
	)
	actor_read_view = ChibiActorReadViewScript.new(player.chibi, Callable(water_adapter, &"get_water_state"))

	if is_instance_valid(_journal):
		_journal.bind_player_inventory(pickup_adapter.inventory, pickup_adapter.hotbar)
	_build_adapter_hud()


func _build_adapter_hud() -> void:
	if not is_instance_valid(pickup_adapter):
		return
	_adapter_hud_layer = CanvasLayer.new()
	_adapter_hud_layer.name = "AdapterHUD"
	_adapter_hud_layer.layer = 15
	add_child(_adapter_hud_layer)

	_hotbar_hud = InventoryHotbarHUDScript.new() as InventoryHotbarHUD
	_hotbar_hud.name = "InventoryHotbarHUD"
	_adapter_hud_layer.add_child(_hotbar_hud)
	_hotbar_hud.bind_data(pickup_adapter.inventory, pickup_adapter.hotbar)

	_pickup_feedback = PickupFeedbackScript.new() as PickupFeedback
	_pickup_feedback.name = "PickupFeedback"
	_adapter_hud_layer.add_child(_pickup_feedback)
	_pickup_feedback.bind_inventory(pickup_adapter.inventory)
	_pickup_feedback.set_touch_controls_visible(_show_touch_controls)
	pickup_adapter.pickup_availability_changed.connect(_pickup_feedback.set_pickup_available)
	pickup_adapter.pickup_rejected.connect(_pickup_feedback.show_rejected)


func _is_actor_busy_for_carry() -> bool:
	if is_instance_valid(_station_interactor) and _station_interactor.has_method("is_station_active") \
			and bool(_station_interactor.call("is_station_active")):
		return true
	if is_instance_valid(_traversal_controller) and _traversal_controller.has_method("is_traversal_active") \
			and bool(_traversal_controller.call("is_traversal_active")):
		return true
	return false


func pause_game() -> void:
	super.pause_game()
	if is_instance_valid(pickup_adapter):
		pickup_adapter.set_controls_enabled(false)
	if is_instance_valid(_adapter_hud_layer):
		_adapter_hud_layer.visible = false


func reset_player() -> void:
	if is_instance_valid(water_adapter):
		water_adapter.reset()
	if is_instance_valid(carry_adapter):
		carry_adapter.reset_transient_presentation()
	if is_instance_valid(wind_adapter):
		wind_adapter.reset()
	super.reset_player()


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
	if is_instance_valid(pickup_adapter):
		pickup_adapter.set_controls_enabled(true)
	if is_instance_valid(_adapter_hud_layer):
		_adapter_hud_layer.visible = true
	if is_instance_valid(_pickup_feedback):
		_pickup_feedback.set_touch_controls_visible(_show_touch_controls)


func _toggle_journal_touch() -> void:
	_show_touch_controls = not _show_touch_controls
	_journal.set_hud_state(_show_touch_controls, false)
	if is_instance_valid(_pickup_feedback):
		_pickup_feedback.set_touch_controls_visible(_show_touch_controls)


func _physics_process(_delta: float) -> void:
	if _game_paused or not is_instance_valid(player) or not is_instance_valid(player.chibi):
		return
	var feet := player.chibi.global_position
	if feet.y < SAFE_FALL_Y:
		player.reset_player()
		# Let the motor finish clearing stale acting state on respawn first.
		var face := player.chibi.get_node_or_null("HeroFace")
		if face != null:
			face.call_deferred(&"react", "embarrassed", 1.2)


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
		geometry, "Rooftop Gym", Gym.map_waypoints_for(_zone_spawns()),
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
	var spawns := _zone_spawns()
	if index < 0 or index >= spawns.size() or not is_instance_valid(player) or not is_instance_valid(player.chibi):
		return false
	var destination := _gym().to_global(spawns[index])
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
		"position": _gym().to_local(player.chibi.global_position),
	}
