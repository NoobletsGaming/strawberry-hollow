class_name RooftopGymController
extends Node3D
## Owns the original Gym's scene lifetime and hosts its Chibi session.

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

## Arrival points in the same order as MAP_WAYPOINTS.
@export var zone_spawns: Array[Vector3] = DEFAULT_ZONE_SPAWNS.duplicate()
var world_session: WorldSession
var lan_session: LanRegionSession
var _adaptive_session: Node
var _adaptive_covered := false


func _enter_tree() -> void:
	var transition := get_tree().root.get_node_or_null("AtlasCloudTransition")
	_adaptive_covered = transition != null and bool(transition.call("is_covered"))
	if _adaptive_covered:
		get_node("Player").set("capture_pointer_on_ready", false)
	var session_script := load("res://levels/rooftop_gym/scripts/rooftop_gym_session.gd") as Script
	_adaptive_session = Node3D.new()
	_adaptive_session.name = "AdaptiveSession"
	_adaptive_session.set_script(session_script)
	_adaptive_session.call("configure_gym_host", self)
	add_child(_adaptive_session)


func _ready() -> void:
	_adaptive_session.call("initialize_gym_world")
	world_session = _adaptive_session.get("world_session") as WorldSession
	if _adaptive_covered:
		_adaptive_session.call("refresh_local_controls")
		_adaptive_session.set_process_input(false)


func get_active_player() -> Node:
	return get_node_or_null("Player")


func pause_game() -> void:
	_adaptive_session.call("pause_game")


func resume_game() -> void:
	_adaptive_session.call("resume_game")


func return_to_atlas() -> void:
	_adaptive_session.call("return_to_atlas")


func finish_covered_load_preparation() -> void:
	if not _adaptive_covered:
		return
	_adaptive_covered = false
	var active := get_node_or_null("Player")
	if active != null:
		active.set("capture_pointer_on_ready", not (OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")))
	if is_instance_valid(_adaptive_session):
		_adaptive_session.call("refresh_local_controls")
		_adaptive_session.set_process_input(true)


func _exit_tree() -> void:
	_adaptive_covered = false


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
	return _adaptive_session.call("_map_character_marker") if is_instance_valid(_adaptive_session) else {}


func request_map_travel(id: StringName) -> bool:
	return not _adaptive_covered and is_instance_valid(_adaptive_session) and bool(_adaptive_session.call("_travel_to_waypoint", id))


func teleport_to_zone(index: int) -> void:
	if index >= 0 and index < MAP_WAYPOINTS.size():
		request_map_travel(MAP_WAYPOINTS.keys()[index])
