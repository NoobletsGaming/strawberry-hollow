extends Node3D

const LivingWorldScript := preload("res://features/living_world/living_world.gd")
const LanRegionSessionScript := preload("res://features/network/session_lan/lan_region_session.gd")
const LevelProgressProviderScript := preload("res://ui/hud/journal_level_progress_provider.gd")

@export var runner_path: NodePath = NodePath("ChibiRunner")

var world_session: WorldSession
var lan_session: LanRegionSession
var _lan: LanRuntime


func _ready() -> void:
	var runner := get_node_or_null(runner_path) as ParkourController
	if runner == null:
		push_error("LAN test fixture has no ParkourController.")
		return
	_lan = get_node_or_null("/root/ColonyLan") as LanRuntime
	if not is_instance_valid(_lan):
		push_error("LAN test fixture requires the ColonyLan autoload.")
		return
	var region_id := _lan.current_region_id
	if region_id.is_empty():
		region_id = &"lan_test_region"
	world_session = LivingWorldScript.open(self, region_id, runner, true)
	var touch_hud := runner.touch_hud
	if is_instance_valid(touch_hud):
		touch_hud.bind_journal_level_progress(LevelProgressProviderScript.new("LAN Test Region"))
	var session := LanRegionSessionScript.new() as LanRegionSession
	session.name = "LanSession"
	add_child(session)
	if session.configure(runner, runner.camera_ctrl, touch_hud, region_id, runner.global_transform):
		lan_session = session
		if session.is_guest_session():
			world_session.role = WorldSession.Role.GUEST
	else:
		push_error("LAN test fixture could not attach region %s." % region_id)
		session.queue_free()
