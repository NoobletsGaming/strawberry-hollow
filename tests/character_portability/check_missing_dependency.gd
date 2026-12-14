extends "res://tests/sandboxed_test.gd"
## Proves the preset cannot silently load when its declared motor is absent.

const PLAYER_SCENE := "res://features/character/chibi_player.tscn"
const REQUIRED_SCENE := "res://addons/sh_character/sh_character_3d.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if FileAccess.file_exists(REQUIRED_SCENE):
		printerr("FAIL: negative project unexpectedly contains %s" % REQUIRED_SCENE)
		quit(1)
		return
	var resource := ResourceLoader.load(PLAYER_SCENE, "", ResourceLoader.CACHE_MODE_IGNORE)
	var unavailable := resource == null
	if not unavailable and resource is PackedScene:
		var instance := (resource as PackedScene).instantiate()
		unavailable = instance == null or instance.get_node_or_null("Chibi") == null
		if instance != null:
			instance.free()
	if not unavailable:
		printerr("FAIL: preset loaded without its sh_character dependency")
		quit(1)
		return
	print("EXPECTED MISSING DEPENDENCY: %s requires sh_character 0.3.0 at addons/sh_character/." % PLAYER_SCENE)
	quit(0)
