# async_chunk_loader.gd
extends Node
class_name AsyncChunkLoader

signal chunk_load_failed(chunk_id: String, path: String, error: int)

# Background Async Chunk Streamer
# Loads massive open-world chunks dynamically without stalling the main thread.

var _loading_tasks: Dictionary = {}

func request_chunk_load(chunk_id: String, path: String) -> void:
    if chunk_id.is_empty() or path.is_empty() or _loading_tasks.has(chunk_id):
        chunk_load_failed.emit(chunk_id, path, ERR_INVALID_PARAMETER)
        return
    # Pattern: Use ResourceLoader.load_threaded_request for non-blocking I/O.
    var error := ResourceLoader.load_threaded_request(path)
    if error == OK:
        _loading_tasks[chunk_id] = path
    else:
        chunk_load_failed.emit(chunk_id, path, error)

func _process(_delta: float) -> void:
    for chunk_id in _loading_tasks.keys():
        var path: String = _loading_tasks[chunk_id]
        var status := ResourceLoader.load_threaded_get_status(path)
        
        if status == ResourceLoader.THREAD_LOAD_LOADED:
            var chunk_scene := ResourceLoader.load_threaded_get(path) as PackedScene
            _loading_tasks.erase(chunk_id)
            if chunk_scene == null:
                chunk_load_failed.emit(chunk_id, path, ERR_INVALID_DATA)
                continue
            # Instantiation and tree changes are performed on the main thread.
            call_deferred("_finalize_chunk_instance", chunk_id, chunk_scene)
        elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
            _loading_tasks.erase(chunk_id)
            var error := ERR_CANT_OPEN if status == ResourceLoader.THREAD_LOAD_FAILED else ERR_INVALID_DATA
            chunk_load_failed.emit(chunk_id, path, error)

func _finalize_chunk_instance(_chunk_id: String, scene: PackedScene) -> void:
    if scene:
        var instance := scene.instantiate()
        add_child(instance)
# =============================================================================
# GDSkills research links (agents) — does not affect runtime
# Official docs:
# - https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html
# - https://docs.godotengine.org/en/stable/classes/class_resourceloader.html
# - https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html
# Related skills:
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-scene-management/SKILL.md — finalize instantiate on main thread via call_deferred
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-gdscript-mastery/SKILL.md — ResourceLoader status polling patterns
# Parent skill: https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-genre-open-world/SKILL.md
# =============================================================================
