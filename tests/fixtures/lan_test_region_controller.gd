extends Node3D

const LivingWorldScript := preload("res://features/living_world/living_world.gd")
const LanRegionSessionScript := preload("res://features/network/session_lan/lan_region_session.gd")
const LevelProgressProviderScript := preload("res://ui/hud/journal_level_progress_provider.gd")

@export var runner_path: NodePath = NodePath("Player")

var world_session: WorldSession
var lan_session: LanRegionSession
var _lan: LanRuntime
var journal: Control


func _ready() -> void:
	var runner := get_node_or_null(runner_path) as ChibiPlayer
	if runner == null:
		push_error("LAN test fixture has no ChibiPlayer.")
		return
	_lan = get_node_or_null("/root/ColonyLan") as LanRuntime
	if not is_instance_valid(_lan):
		push_error("LAN test fixture requires the ColonyLan autoload.")
		return
	var region_id := _lan.current_region_id
	if region_id.is_empty():
		region_id = &"lan_test_region"
	world_session = LivingWorldScript.open(self, region_id, runner.chibi, true)
	journal = preload("res://ui/menu/journal/pause_journal.gd").new()
	journal.name = "Journal"
	add_child(journal)
	journal.hide()
	journal.connect("resume_requested", resume_game)
	journal.bind_level_progress_provider(LevelProgressProviderScript.new("LAN Test Region"))
	var session := LanRegionSessionScript.new() as LanRegionSession
	session.name = "LanSession"
	add_child(session)
	if session.configure_player(runner, journal, Callable(), region_id,
			runner.chibi.global_transform, Callable()):
		lan_session = session
		if session.is_guest_session():
			world_session.role = WorldSession.Role.GUEST
	else:
		push_error("LAN test fixture could not attach region %s." % region_id)
		session.queue_free()


func pause_game() -> void:
	journal.show()
	(get_node(runner_path) as ChibiPlayer).set_controls_enabled(false)


func resume_game() -> void:
	journal.hide()
	(get_node(runner_path) as ChibiPlayer).set_controls_enabled(true)
