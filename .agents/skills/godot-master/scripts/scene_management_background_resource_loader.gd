# background_resource_loader.gd
# Async resource loading with progress tracking
extends Node

signal scene_load_failed(path: String, error: Error)

# EXPERT NOTE: For large levels, use ResourceLoader.load_threaded_request 
# to prevent the game from freezing while loading a new scene.

var _pending_scene: String = ""

func load_scene(path: String) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	if not _pending_scene.is_empty():
		return ERR_BUSY
	_pending_scene = path
	var error := ResourceLoader.load_threaded_request(path)
	if error != OK:
		_pending_scene = ""
		scene_load_failed.emit(path, error)
	return error

func _process(_delta: float) -> void:
	if _pending_scene == "": return
	
	var progress: Array[float] = []
	var path := _pending_scene
	var status := ResourceLoader.load_threaded_get_status(path, progress)
	
	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			# Update loading bar: progress[0]
			pass
		ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(path) as PackedScene
			_pending_scene = ""
			if scene == null:
				scene_load_failed.emit(path, ERR_INVALID_DATA)
				return
			var error := get_tree().change_scene_to_packed(scene)
			if error != OK:
				scene_load_failed.emit(path, error)
		ResourceLoader.THREAD_LOAD_FAILED:
			_pending_scene = ""
			scene_load_failed.emit(path, ERR_CANT_OPEN)
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_pending_scene = ""
			scene_load_failed.emit(path, ERR_INVALID_DATA)
# =============================================================================
# GDSkills research links (agents) — does not affect runtime
# Official docs:
# - https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html
# - https://docs.godotengine.org/en/stable/classes/class_resourceloader.html
# - https://docs.godotengine.org/en/stable/classes/class_packedscene.html
# Related skills:
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-performance-optimization/SKILL.md — avoid main-thread load stalls on large scenes
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-autoload-architecture/SKILL.md — host loader as Autoload when crossing levels
# Parent skill: https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-scene-management/SKILL.md
# =============================================================================
