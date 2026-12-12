class_name RooftopGymController
extends Node3D

const RunnerWindField3D := preload("res://features/runner/movement/wind_field_3d.gd")
const PLANT_RESPONSE_SCRIPT := preload("res://features/vegetation/plant_response/plant_proximity_response.gd")
const BOULDER_MOSS_RESPONSE_SCRIPT := preload("res://levels/first_steps/environment/scripts/boulder_moss_response.gd")
const AMBIENT_BREEZE_SCRIPT := preload("res://levels/first_steps/environment/scripts/ambient_breeze.gd")

## Owns practice waypoint travel and fall recovery in the gym.

const LevelProgressProvider := preload("res://ui/hud/journal_level_progress_provider.gd")
const LanRegionSessionScript := preload("res://features/network/session_lan/lan_region_session.gd")
const MAP_WAYPOINTS := {
	&"flow": "Flow, Vaults & Slides",
	&"wall_run": "Wall-Run & Beveled Ledges",
	&"climb_tower": "Climb Tower",
	&"aerial": "Aerial Apparatus",
	&"swim": "Swim Training Basin",
}

@export var player_path: NodePath = NodePath("ChibiRunner")
@export var journal_area_name := "Rooftop Parkour Gym"
## Arrival points in the same order as MAP_WAYPOINTS. The first is also fall recovery.
@export var zone_spawns: Array[Vector3] = [
	Vector3(0.0, 0.1, 6.0),     # Zone 1: Flow, Vaults & Slide Gates
	Vector3(-18.0, 0.1, 2.0),   # Zone 2: Wall-Run Corridor & Beveled Ledge Tower
	Vector3(38.5, 0.1, -23.8),  # Climb Tower: clear approach from its south face
	Vector3(0.0, 0.1, -22.0),   # Zone 4: Aerial Apparatus Circuit
	Vector3(24.0, 0.35, -16.0), # Zone 5: Dry approach to the basin
]

## This visit's world session, created in _ready() and freed with the level. Pass it down; never look it up.
var world_session: WorldSession

var _player: ParkourController
var lan_session: LanRegionSession
var _plant_response: PlantProximityResponse
var _pending_zone := -1
var _journal_progress_provider: LevelProgressProvider
var _covered_load_input_suppressed := false


func _ready() -> void:
	_player = get_node_or_null(player_path) as ParkourController
	world_session = LivingWorld.open(self, &"rooftop_gym", _player, true)
	_journal_progress_provider = LevelProgressProvider.new(journal_area_name)
	if _player != null:
		_arm_covered_load_input_guard()
		_player.wind_field = get_node_or_null("WindTunnel") as RunnerWindField3D
		_setup_vegetation_response()
		var meadow := get_node_or_null("RaisedMeadow") as RaisedMeadow
		if meadow != null:
			meadow.bind_runner(_player, _plant_response)
		var reactions := preload("res://levels/rooftop_gym/scripts/rooftop_reactions.gd").new()
		reactions.name = "RooftopReactions"
		add_child(reactions)
		reactions.setup(_player)
		_player.expression_director.requests_cleared.connect(reactions.reset)
		if _player.touch_hud != null:
			_player.touch_hud.bind_journal_level_progress(_journal_progress_provider)
			_player.touch_hud.bind_level_map(
				LevelMapGeometry.load_for_scene(scene_file_path), "Rooftop Gym", get_map_waypoints(),
				request_map_travel, get_map_character_marker, true
			)
		_setup_lan_session()


func _setup_lan_session() -> void:
	if _player == null:
		return
	var session := LanRegionSessionScript.new() as LanRegionSession
	session.name = "LanSession"
	add_child(session)
	if session.configure(_player, &"rooftop_gym", _player.global_transform):
		lan_session = session
		if session.is_guest_session():
			world_session.role = WorldSession.Role.GUEST
		if _player.touch_hud != null:
			_player.touch_hud.set_level_map_companion_marker_provider(
				Callable(session, &"companion_marker_snapshot")
			)
	else:
		push_warning("Rooftop Gym could not initialize its optional LAN presence session.")
		session.queue_free()


func _setup_vegetation_response() -> void:
	_plant_response = PLANT_RESPONSE_SCRIPT.new() as PlantProximityResponse
	_plant_response.name = "PlantProximityResponse"
	add_child(_plant_response)
	var explicit_growable_roots: Array[Node3D] = []
	var meadow_root := get_node_or_null("RaisedMeadow")
	if meadow_root != null:
		for root_name in [&"SmallMushroomA", &"SmallMushroomB", &"SmallBellflowers"]:
			var growable_root := meadow_root.get_node_or_null(NodePath(String(root_name))) as Node3D
			if growable_root != null:
				explicit_growable_roots.append(growable_root)
	_plant_response.bind_level(self, _player, explicit_growable_roots)
	var moss_response := BOULDER_MOSS_RESPONSE_SCRIPT.new()
	moss_response.name = "BoulderMossResponse"
	add_child(moss_response)
	moss_response.bind_level(self, _player)
	var breeze := AMBIENT_BREEZE_SCRIPT.new() as FirstStepsAmbientBreeze
	breeze.name = "AmbientBreeze"
	breeze.configure_level(self, _player, false)
	add_child(breeze)


## Arm before the incoming Rooftop gets its first hidden render frame.
func _arm_covered_load_input_guard() -> void:
	if not is_inside_tree() or not is_instance_valid(_player) or _player.chibi_input == null:
		return
	var transition_layer := get_tree().root.get_node_or_null("AtlasCloudTransition")
	if transition_layer == null or not bool(transition_layer.call("is_covered")):
		return
	_player.chibi_input.set_gameplay_input_suppressed(true)
	if _player.touch_hud != null:
		_player.touch_hud.set_gameplay_input_suppressed(true)
	_covered_load_input_suppressed = true


## Existing jump dust is emitted in the active Rooftop viewport and returned to
## the reveal owner so it can be hidden/freed after the first covered draw.
func spawn_cover_jump_dust_warmup() -> Node3D:
	if not _covered_load_input_suppressed or not is_instance_valid(_player) \
			or _player.juice == null or get_viewport().get_camera_3d() == null:
		return null
	return _player.juice.spawn_dust(_jump_dust_warmup_position())


func finish_covered_load_preparation() -> void:
	if not _covered_load_input_suppressed:
		return
	_covered_load_input_suppressed = false
	if not is_instance_valid(_player):
		return
	if _player.chibi_input != null:
		_player.chibi_input.set_gameplay_input_suppressed(false)
	if _player.touch_hud != null and _player.touch_hud.is_inside_tree():
		_player.touch_hud.set_gameplay_input_suppressed(false)


func _exit_tree() -> void:
	finish_covered_load_preparation()


func _jump_dust_warmup_position() -> Vector3:
	var point := _player.global_position
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	if camera == null:
		return point
	var side := camera.global_basis.x
	side.y = 0.0
	if not side.is_zero_approx():
		point += side.normalized() * 0.9
	var ground_query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 2.0,
		point - Vector3.UP * 3.0,
		1,
		[_player.get_rid()]
	)
	var ground_hit := get_world_3d().direct_space_state.intersect_ray(ground_query)
	if ground_hit.is_empty():
		point = _player.global_position
	else:
		point.y = Vector3(ground_hit.position).y + 0.02
	var visible_bounds := viewport.get_visible_rect().grow(-12.0)
	if camera.is_position_behind(point) or not visible_bounds.has_point(camera.unproject_position(point)):
		point = _player.global_position
	return point


func _physics_process(_delta: float) -> void:
	if _player == null or _covered_load_input_suppressed:
		return
	if _pending_zone < 0 and _player.global_position.y < -10.0 and not zone_spawns.is_empty():
		_pending_zone = 0
	if _pending_zone >= 0:
		var index := _pending_zone
		_pending_zone = -1
		_player.reset_for_respawn(to_global(zone_spawns[index]))
		var fall_meter := get_node_or_null("TowerFallMeter")
		if fall_meter != null:
			fall_meter.call("reset_measurement")
		if _player.camera_ctrl != null:
			_player.camera_ctrl.reset_after_teleport()


func get_map_waypoints() -> Array[Dictionary]:
	var waypoints: Array[Dictionary] = []
	var ids := MAP_WAYPOINTS.keys()
	for index in mini(ids.size(), zone_spawns.size()):
		var id: StringName = ids[index]
		waypoints.append({"id": id, "label": MAP_WAYPOINTS[id], "position": zone_spawns[index]})
	return waypoints


func get_map_character_marker() -> Dictionary:
	return _player.get_map_character_marker(self) if is_instance_valid(_player) else {}


## The HUD resumes after acceptance so the normal physics tick can apply the travel.
func request_map_travel(id: StringName) -> bool:
	var index := MAP_WAYPOINTS.keys().find(id)
	if _covered_load_input_suppressed or _pending_zone >= 0 or not _can_teleport_to_zone(index):
		return false
	_pending_zone = index
	return true


## Indexed entry point for Rooftop Gym gameplay fixtures.
func teleport_to_zone(index: int) -> void:
	if _can_teleport_to_zone(index):
		_pending_zone = index


func _can_teleport_to_zone(index: int) -> bool:
	return is_instance_valid(_player) and index >= 0 and index < zone_spawns.size()
