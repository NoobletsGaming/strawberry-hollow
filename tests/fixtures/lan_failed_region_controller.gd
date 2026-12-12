extends Node

const ROOFTOP_SCENE_PATH := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"

var _lan: LanRuntime


func _ready() -> void:
	_lan = get_node_or_null("/root/ColonyLan") as LanRuntime
	if not is_instance_valid(_lan):
		push_error("LAN rollback fixture requires the ColonyLan autoload.")
		return
	_lan.region_transfer_rollback.connect(_on_region_transfer_rollback)
	call_deferred("_fail_transfer")


func _fail_transfer() -> void:
	if is_instance_valid(_lan):
		_lan.fail_region_transfer(&"test_fixture_load_failure")


func _on_region_transfer_rollback(region_id: StringName) -> void:
	if region_id != &"rooftop_gym":
		return
	var tree := get_tree()
	if tree != null:
		var error := tree.change_scene_to_file(ROOFTOP_SCENE_PATH)
		if error != OK:
			push_error("LAN rollback fixture could not reload Rooftop Gym: %s" % error_string(error))
