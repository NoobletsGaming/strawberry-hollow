# multi_threaded_chunk_gen.gd
# Offloading heavy proc-gen tasks to WorkerThreadPool
extends Node

signal chunk_ready(chunk_pos: Vector2i, height_data: PackedFloat32Array)

@export var world_seed: int = 0
@export var chunk_size: int = 16

var _tasks: Array[Dictionary] = []

func request_chunk(chunk_pos: Vector2i) -> void:
	var task_state := {
		"id": -1,
		"chunk_pos": chunk_pos,
		"worker_result": {},
	}
	var noise := FastNoiseLite.new()
	noise.seed = world_seed
	noise.frequency = 0.05
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	var task_id := WorkerThreadPool.add_task(
		_generate_chunk_task.bind(task_state["worker_result"], chunk_pos, chunk_size, noise)
	)
	task_state["id"] = task_id
	_tasks.append(task_state)

func _generate_chunk_task(worker_result: Dictionary, pos: Vector2i, size: int, noise: FastNoiseLite) -> void:
	# This Resource is created on the main thread, bound to one task, then read-only.
	var data := _calc_data(pos, size, noise)
	# The worker exclusively owns this result container until its task completes.
	worker_result["height_data"] = data

func _calc_data(pos: Vector2i, size: int, noise: FastNoiseLite) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(size * size)
	for y in size:
		for x in size:
			var wx := pos.x * size + x
			var wy := pos.y * size + y
			data[y * size + x] = noise.get_noise_2d(float(wx), float(wy))
	return data

func _process(_delta: float) -> void:
	for task_state in _tasks.duplicate():
		var task_id: int = task_state["id"]
		if not WorkerThreadPool.is_task_completed(task_id):
			continue
		WorkerThreadPool.wait_for_task_completion(task_id)
		var data: PackedFloat32Array = task_state["worker_result"].get("height_data", PackedFloat32Array())
		_tasks.erase(task_state)
		chunk_ready.emit(task_state["chunk_pos"], data)

func _exit_tree() -> void:
	# Drain outstanding tasks before this node is released.
	for task_state in _tasks:
		WorkerThreadPool.wait_for_task_completion(task_state["id"])
	_tasks.clear()
# =============================================================================
# GDSkills research links (agents) — does not affect runtime
# Official docs:
# - https://docs.godotengine.org/en/stable/classes/class_workerthreadpool.html
# - https://docs.godotengine.org/en/stable/tutorials/performance/using_multiple_threads.html
# - https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html
# Related skills:
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-genre-open-world/SKILL.md — chunk request radii around the player
# - https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-scene-management/SKILL.md — main-thread scene attach after deferred finalize
# Parent skill: https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-procedural-generation/SKILL.md
# =============================================================================
