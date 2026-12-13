extends Node3D

var world_session: WorldSession


func _ready() -> void:
	world_session = LivingWorld.open(self, &"test_non_sim", null, false)
