class_name RooftopGymController
extends Node3D

const RunnerWindField3D := preload("res://features/runner/movement/wind_field_3d.gd")
const FootprintTrail := preload("res://features/runner/vfx/footprint_trail.gd")
const RooftopFootprintReceiver := preload("res://levels/rooftop_gym/scripts/rooftop_footprint_receiver.gd")
const PLANT_RESPONSE_SCRIPT := preload("res://features/vegetation/plant_response/plant_proximity_response.gd")
const BOULDER_MOSS_RESPONSE_SCRIPT := preload("res://features/environment/woodland/boulder_moss_response.gd")
const AMBIENT_BREEZE_SCRIPT := preload("res://features/environment/woodland/ambient_breeze.gd")
const FOOTPRINT_SHADER_PATH := "res://levels/rooftop_gym/shaders/gym_grid.gdshader"

## Owns practice waypoint travel and fall recovery in the gym.

const AdaptiveComposition := preload("res://levels/rooftop_gym/scripts/rooftop_adaptive_composition.gd")
## Reversible rollout switch. The command line can opt in for a single run.
@export var adaptive_gym := false
var _adaptive_active := false
var _adaptive_session: Node
var _adaptive_covered := false


func _enter_tree() -> void:
	_adaptive_active = scene_file_path == "res://levels/rooftop_gym/rooftop_parkour_gym.tscn" \
		and (adaptive_gym or OS.get_cmdline_user_args().has("--adaptive-gym"))
	if not _adaptive_active:
		return
	# Adaptive has no LAN authority bridge yet. Preserve the legacy session
	# path for guests joining or reconnecting and hosts opening or playing.
	var lan := get_node_or_null("/root/ColonyLan")
	if lan != null:
		var hosting_state: StringName = lan.call("hosting_snapshot").get("state", &"solo")
		if bool(lan.call("is_guest")) or bool(lan.call("is_host")) \
				or hosting_state in [&"starting", &"open"]:
			_adaptive_active = false
			return
	# Replace the legacy actor before any child enters the tree.
	var meter := get_node_or_null("TowerFallMeter")
	if meter != null:
		meter.free()
	var legacy := get_node_or_null("ChibiRunner")
	if legacy != null:
		legacy.free()
	if has_node("AdaptiveSession"):
		_adaptive_session = get_node("AdaptiveSession")
		return
	AdaptiveComposition.add_course(self)
	AdaptiveComposition.add_player_and_hud(self)
	var berry := get_node_or_null("Zone1_FlowAndSlides/StrawberryPickup")
	if berry != null:
		berry.add_to_group(&"chibi_interest")
	var transition := get_tree().root.get_node_or_null("AtlasCloudTransition")
	_adaptive_covered = transition != null and bool(transition.call("is_covered"))
	if _adaptive_covered:
		get_node("Player").set("capture_pointer_on_ready", false)
	var session_script := load("res://levels/rooftop_gym/scripts/rooftop_gym_new_chibi.gd") as Script
	_adaptive_session = Node3D.new()
	_adaptive_session.name = "AdaptiveSession"
	_adaptive_session.set_script(session_script)
	_adaptive_session.call("configure_gym_host", self)
	add_child(_adaptive_session)
	player_path = NodePath("Player")


func is_adaptive_gym() -> bool:
	return _adaptive_active


func get_active_player() -> Node:
	return get_node_or_null("Player") if _adaptive_active else get_node_or_null(player_path)


func pause_game() -> void:
	if is_instance_valid(_adaptive_session):
		_adaptive_session.call("pause_game")


func resume_game() -> void:
	if is_instance_valid(_adaptive_session):
		_adaptive_session.call("resume_game")


func return_to_atlas() -> void:
	if is_instance_valid(_adaptive_session):
		_adaptive_session.call("return_to_atlas")

const LevelProgressProvider := preload("res://ui/hud/journal_level_progress_provider.gd")
const LanRegionSessionScript := preload("res://features/network/session_lan/lan_region_session.gd")
const MAP_WAYPOINTS := {
	&"flow": "Flow, Vaults & Slides",
	&"wall_run": "Wall-Run & Beveled Ledges",
	&"climb_tower": "Climb Tower",
	&"aerial": "Aerial Apparatus",
	&"swim": "Swim Training Basin",
}

const DEFAULT_ZONE_SPAWNS: Array[Vector3] = [
	Vector3(0.0, 0.1, 6.0),     # Zone 1: Flow, Vaults & Slide Gates
	Vector3(-18.0, 0.1, 2.0),   # Zone 2: Wall-Run Corridor & Beveled Ledge Tower
	Vector3(38.5, 0.1, -23.8),  # Climb Tower: clear approach from its south face
	Vector3(0.0, 0.1, -22.0),   # Zone 4: Aerial Apparatus Circuit
	Vector3(24.0, 0.35, -16.0), # Zone 5: Dry approach to the basin
]

@export var player_path: NodePath = NodePath("ChibiRunner")
@export var journal_area_name := "Rooftop Parkour Gym"
## Arrival points in the same order as MAP_WAYPOINTS. The first is also fall recovery.
@export var zone_spawns: Array[Vector3] = DEFAULT_ZONE_SPAWNS.duplicate()

## This visit's world session, created in _ready() and freed with the level. Pass it down; never look it up.
var world_session: WorldSession

var _player: ParkourController
var _camera_ctrl: ChibiCameraController
var _touch_hud: TouchControlsHUD
var lan_session: LanRegionSession
var _plant_response: PlantProximityResponse
var _pending_zone := -1
var _journal_progress_provider: LevelProgressProvider
var _footprint_trail: FootprintTrail
var _footprint_deck_bodies: Array[StaticBody3D] = []
var _footprint_deck_material: ShaderMaterial
var _footprint_surface_meshes_by_rid: Dictionary = {}
var _footprint_surface_receivers_by_mesh: Dictionary = {}
var _footprint_surface_receivers: Array[RooftopFootprintReceiver] = []
var _covered_load_input_suppressed := false


func _ready() -> void:
	if _adaptive_active:
		_adaptive_session.call("initialize_gym_world")
		world_session = _adaptive_session.get("world_session") as WorldSession
		if _adaptive_covered:
			get_node("Player").call("set_controls_enabled", false)
			_adaptive_session.set_process_input(false)
		return
	_player = get_node_or_null(player_path) as ParkourController
	if _player != null:
		_camera_ctrl = _player.camera_ctrl
		_touch_hud = _player.touch_hud
		var world_sky := get_node_or_null("WorldSky") as WorldSky
		if world_sky != null:
			world_sky.bind_level(_camera_ctrl, _player.chibi_input, _touch_hud)
	world_session = LivingWorld.open(self, &"rooftop_gym", _player, true)
	_journal_progress_provider = LevelProgressProvider.new(journal_area_name)
	if _player != null:
		_arm_covered_load_input_guard()
		_player.wind_field = get_node_or_null("WindTunnel") as RunnerWindField3D
		_setup_vegetation_response()
		var meadow := get_node_or_null("RaisedMeadow") as RaisedMeadow
		if meadow != null:
			meadow.bind_runner(_player, _plant_response, get_node_or_null("AmbientBreeze") as WoodlandAmbientBreeze)
		_setup_rooftop_footprints()
		var reactions := preload("res://features/runner/expressions/scripts/runner_automatic_reactions.gd").new()
		reactions.name = "RooftopReactions"
		add_child(reactions)
		reactions.setup(_player)
		_player.expression_director.requests_cleared.connect(reactions.reset)
		if is_instance_valid(_touch_hud):
			_touch_hud.bind_journal_level_progress(_journal_progress_provider)
			_touch_hud.bind_level_map(
				LevelMapGeometry.load_for_scene(scene_file_path), "Rooftop Gym", get_map_waypoints(),
				request_map_travel, get_map_character_marker, true
			)
		_setup_lan_session()
		if _footprint_deck_material != null:
			_footprint_trail = FootprintTrail.new()
			_footprint_trail.name = "FootprintTrail"
			add_child(_footprint_trail)
			_footprint_trail.setup(Callable(self, &"_publish_rooftop_footprints"))
		_player.ground_footstep_planted.connect(_on_ground_footstep_planted)
		_player.ground_footsteps_reset.connect(_clear_rooftop_footprints)


func _setup_lan_session() -> void:
	if _player == null:
		return
	var session := LanRegionSessionScript.new() as LanRegionSession
	session.name = "LanSession"
	add_child(session)
	if session.configure(_player, _camera_ctrl, _touch_hud,
			&"rooftop_gym", _player.global_transform):
		lan_session = session
		if session.is_guest_session():
			world_session.role = WorldSession.Role.GUEST
		if is_instance_valid(_touch_hud):
			_touch_hud.set_level_map_companion_marker_provider(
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
	var breeze := AMBIENT_BREEZE_SCRIPT.new() as WoodlandAmbientBreeze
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
	if is_instance_valid(_touch_hud):
		_touch_hud.set_gameplay_input_suppressed(true)
	_covered_load_input_suppressed = true


## Existing jump dust is emitted in the active Rooftop viewport and returned to
## the reveal owner so it can be hidden/freed after the first covered draw.
func spawn_cover_jump_dust_warmup() -> Node3D:
	if _adaptive_active:
		return null
	if not _covered_load_input_suppressed or not is_instance_valid(_player) \
			or _player.juice == null or get_viewport().get_camera_3d() == null:
		return null
	return _player.juice.spawn_dust(_jump_dust_warmup_position())


func finish_covered_load_preparation() -> void:
	if _adaptive_covered:
		_adaptive_covered = false
		var active := get_node_or_null("Player")
		if active != null:
			active.set("capture_pointer_on_ready", not (OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")))
			active.call("set_controls_enabled", true)
		if is_instance_valid(_adaptive_session):
			_adaptive_session.set_process_input(true)
	if not _covered_load_input_suppressed:
		return
	_covered_load_input_suppressed = false
	if not is_instance_valid(_player):
		return
	if _player.chibi_input != null:
		_player.chibi_input.set_gameplay_input_suppressed(false)
	if is_instance_valid(_touch_hud) and _touch_hud.is_inside_tree():
		_touch_hud.set_gameplay_input_suppressed(false)


func _exit_tree() -> void:
	if _adaptive_active:
		_adaptive_covered = false
		return
	finish_covered_load_preparation()


func _jump_dust_warmup_position() -> Vector3:
	var player_read_view := _player.get_read_view()
	var point := player_read_view.get_world_position()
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
		point = player_read_view.get_world_position()
	else:
		point.y = Vector3(ground_hit.position).y + 0.02
	var visible_bounds := viewport.get_visible_rect().grow(-12.0)
	if camera.is_position_behind(point) or not visible_bounds.has_point(camera.unproject_position(point)):
		point = player_read_view.get_world_position()
	return point


func _setup_rooftop_footprints() -> void:
	var rooftop_deck := get_node_or_null("RooftopDeck")
	if rooftop_deck != null:
		for child in rooftop_deck.get_children():
			if not child is StaticBody3D or not child.name.begins_with("MainDeck"):
				continue
			var deck_body := child as StaticBody3D
			var has_grid_footprint_surface := false
			for component in deck_body.get_children():
				if not component is MeshInstance3D:
					continue
				var deck_mesh := component as MeshInstance3D
				var source_material := deck_mesh.material_override as ShaderMaterial
				if source_material == null or source_material.shader == null \
					or source_material.shader.resource_path != FOOTPRINT_SHADER_PATH:
					continue
				if _footprint_deck_material == null:
					_footprint_deck_material = source_material.duplicate() as ShaderMaterial
				deck_mesh.material_override = _footprint_deck_material
				has_grid_footprint_surface = true
			if has_grid_footprint_surface:
				_footprint_deck_bodies.append(deck_body)


func _register_rooftop_surface_body(body: CollisionObject3D) -> void:
	if body == null or not body.get_rid().is_valid() or _footprint_deck_bodies.has(body):
		return
	var surface_meshes: Array[MeshInstance3D] = []
	for child in body.get_children():
		if child is MeshInstance3D and (child.name == "Body" or child.name == "RouteCap"):
			var mesh := child as MeshInstance3D
			if mesh.visible and mesh.mesh != null:
				surface_meshes.append(mesh)
	if surface_meshes.is_empty():
		for child in body.get_children():
			if child is MeshInstance3D:
				var mesh := child as MeshInstance3D
				if mesh.visible and mesh.mesh != null:
					surface_meshes.append(mesh)
	if surface_meshes.is_empty():
		for descendant in body.find_children("*", "MeshInstance3D", true, false):
			if descendant is MeshInstance3D:
				var mesh := descendant as MeshInstance3D
				if mesh.visible and mesh.mesh != null:
					surface_meshes.append(mesh)
	if surface_meshes.is_empty():
		var ancestor := body.get_parent()
		while ancestor != null and ancestor != self:
			if ancestor is MeshInstance3D:
				var mesh := ancestor as MeshInstance3D
				if mesh.visible and mesh.mesh != null:
					surface_meshes.append(mesh)
					break
			ancestor = ancestor.get_parent()
	if not surface_meshes.is_empty():
		_footprint_surface_meshes_by_rid[body.get_rid()] = surface_meshes


func _publish_rooftop_footprints(count: int, poses: PackedVector4Array, styles: PackedVector4Array) -> void:
	if _footprint_deck_material == null:
		return
	_footprint_deck_material.set_shader_parameter(&"footprint_count", count)
	if count == 0:
		return
	_footprint_deck_material.set_shader_parameter(&"footprint_pose", poses)
	_footprint_deck_material.set_shader_parameter(&"footprint_style", styles)


func _on_ground_footstep_planted(side: StringName, position: Vector3, normal: Vector3, forward: Vector3,
		support: Node3D, support_rid: RID) -> void:
	if not support is CollisionObject3D or not support_rid.is_valid():
		return
	var support_body := support as CollisionObject3D
	if support_body.get_rid() != support_rid:
		return
	var contact_normal := normal.normalized()
	if contact_normal.is_zero_approx() or contact_normal.dot(Vector3.UP) < 0.25:
		return
	if support is StaticBody3D and _footprint_deck_bodies.has(support):
		if _footprint_trail != null:
			_footprint_trail.stamp(position, forward, side)
		return
	if not _footprint_surface_meshes_by_rid.has(support_rid):
		_register_rooftop_surface_body(support_body)
	var surface_meshes: Array = _footprint_surface_meshes_by_rid.get(support_rid, [])
	for surface_mesh in surface_meshes:
		if not is_instance_valid(surface_mesh):
			continue
		var mesh_id: int = surface_mesh.get_instance_id()
		var receiver := _footprint_surface_receivers_by_mesh.get(mesh_id) as RooftopFootprintReceiver
		if not is_instance_valid(receiver):
			receiver = RooftopFootprintReceiver.new()
			receiver.name = "RooftopFootprintReceiver"
			surface_mesh.add_child(receiver)
			receiver.setup(surface_mesh)
			_footprint_surface_receivers_by_mesh[mesh_id] = receiver
			_footprint_surface_receivers.append(receiver)
		receiver.stamp(position, contact_normal, forward, side)


func _clear_rooftop_footprints() -> void:
	if _footprint_trail != null:
		_footprint_trail.clear()
	for receiver in _footprint_surface_receivers:
		if is_instance_valid(receiver):
			receiver.clear()


func _physics_process(_delta: float) -> void:
	if _adaptive_active:
		return
	if _player == null or _covered_load_input_suppressed:
		return
	if _pending_zone < 0 and _player.get_read_view().get_world_position().y < -10.0 and not zone_spawns.is_empty():
		_pending_zone = 0
	if _pending_zone >= 0:
		var index := _pending_zone
		_pending_zone = -1
		_player.reset_for_respawn(to_global(zone_spawns[index]))
		var fall_meter := get_node_or_null("TowerFallMeter")
		if fall_meter != null:
			fall_meter.call("reset_measurement")
		if is_instance_valid(_camera_ctrl):
			_camera_ctrl.reset_after_teleport()


func get_map_waypoints() -> Array[Dictionary]:
	return map_waypoints_for(zone_spawns)


static func map_waypoints_for(spawns: Array[Vector3]) -> Array[Dictionary]:
	var waypoints: Array[Dictionary] = []
	var ids := MAP_WAYPOINTS.keys()
	for index in mini(ids.size(), spawns.size()):
		var id: StringName = ids[index]
		waypoints.append({"id": id, "label": MAP_WAYPOINTS[id], "position": spawns[index]})
	return waypoints


func get_map_character_marker() -> Dictionary:
	if is_instance_valid(_adaptive_session):
		return _adaptive_session.call("_map_character_marker")
	return _player.get_map_character_marker(self) if is_instance_valid(_player) else {}


## The HUD resumes after acceptance so the normal physics tick can apply the travel.
func request_map_travel(id: StringName) -> bool:
	if is_instance_valid(_adaptive_session):
		return not _adaptive_covered and bool(_adaptive_session.call("_travel_to_waypoint", id))
	var index := MAP_WAYPOINTS.keys().find(id)
	if _covered_load_input_suppressed or _pending_zone >= 0 or not _can_teleport_to_zone(index):
		return false
	_pending_zone = index
	return true


## Indexed entry point for Rooftop Gym gameplay fixtures.
func teleport_to_zone(index: int) -> void:
	if is_instance_valid(_adaptive_session):
		if index >= 0 and index < MAP_WAYPOINTS.size():
			request_map_travel(MAP_WAYPOINTS.keys()[index])
		return
	if _can_teleport_to_zone(index):
		_pending_zone = index


func _can_teleport_to_zone(index: int) -> bool:
	return is_instance_valid(_player) and index >= 0 and index < zone_spawns.size()
