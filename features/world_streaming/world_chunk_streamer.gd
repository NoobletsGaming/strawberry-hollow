class_name WorldChunkStreamer
extends Node

signal chunk_activated(cell: Vector2i, chunk: Node3D)
signal chunk_retiring(cell: Vector2i, chunk: Node3D)
signal chunk_failed(cell: Vector2i, reason: String)

const DEFAULT_CELL_SIZE := 64.0
const AUTOMATIC_RETRY_DELAY_USEC := 150_000
const MAX_AUTOMATIC_RETRIES := 1

var load_distance: float = 96.0
var unload_distance: float = 128.0

var _chunk_root: Node3D
var _scene_paths: Dictionary = {}
var _available_cells: Array[Vector2i] = []
var _factory_builder: Callable
var _factory_mode := false
var _cell_size: float = DEFAULT_CELL_SIZE
var _tree: SceneTree
var _records: Dictionary = {}
var _attach_queue: Array[Vector2i] = []
var _waiting_for_physics: Array[Vector2i] = []
var _peer_positions: Dictionary[int, Vector3] = {}
var _runner_position := Vector3.ZERO
var _has_runner_position := false
var _cell_leases: Dictionary = {}
var _connected := false
var _shutting_down := false
var _replacement_busy := false


## Configure the transient scene view. Durable world data remains with the caller.
func configure(chunk_root: Node3D, scene_paths: Dictionary, cell_size: float = DEFAULT_CELL_SIZE) -> void:
	_shutting_down = true
	_discard_pending_requests()
	_release_owned_chunks()
	_disconnect_tree()
	_chunk_root = chunk_root
	_scene_paths = scene_paths.duplicate()
	_available_cells.clear()
	for cell_variant in _scene_paths.keys():
		if cell_variant is Vector2i:
			_available_cells.append(cell_variant)
	_factory_builder = Callable()
	_factory_mode = false
	_finish_configuration(cell_size)


## Configure an in-memory source that builds one unattached Node3D per signed cell.
## Returned nodes use the same origin positioning and physics-readiness gate as
## scenes passed to configure(); authored data remains owned by the caller.
func configure_factory(
	chunk_root: Node3D,
	cells: Array[Vector2i],
	build_chunk: Callable,
	cell_size: float = DEFAULT_CELL_SIZE
) -> void:
	_shutting_down = true
	_discard_pending_requests()
	_release_owned_chunks()
	_disconnect_tree()
	_chunk_root = chunk_root
	_scene_paths.clear()
	_available_cells.clear()
	for cell in cells:
		if not _available_cells.has(cell):
			_available_cells.append(cell)
	_factory_builder = build_chunk
	_factory_mode = true
	_finish_configuration(cell_size)


## Stage fresh factory nodes for the ready cells in `cells`. The returned
## lease keeps old nodes alive until either finalize or rollback. It does not
## attach new nodes or change the published cell records.
func stage_factory_replacements(
	cells: Array[Vector2i],
	build_chunk: Callable
) -> Dictionary:
	if not _factory_mode or not build_chunk.is_valid() or _replacement_busy:
		return {}
	var replacements: Dictionary = {}
	var ordered_cells := cells.duplicate()
	ordered_cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x
	)
	for cell in ordered_cells:
		if replacements.has(cell):
			continue
		var record: Dictionary = _records.get(cell, {})
		var state: String = str(record.get("state", ""))
		if state == "failed":
			_rollback_staged_replacements(replacements)
			return {}
		if state != "ready":
			replacements[cell] = {"before": null, "after": null}
			continue
		var before := record.get("chunk") as Node3D
		if not is_instance_valid(before) or before.get_parent() != _chunk_root:
			_rollback_staged_replacements(replacements)
			return {}
		var after_value: Variant = build_chunk.call(cell)
		if not after_value is Node3D or not is_instance_valid(after_value) \
				or (after_value as Node3D).get_parent() != null:
			_free_unattached_factory_value(after_value)
			_rollback_staged_replacements(replacements)
			return {}
		var after := after_value as Node3D
		after.position = Vector3(float(cell.x) * _cell_size, 0.0, float(cell.y) * _cell_size)
		replacements[cell] = {"before": before, "after": after}
	return {
		"owner_id": get_instance_id(),
		"state": &"staged",
		"cells": ordered_cells,
		"replacements": replacements,
		"builder": build_chunk,
		"started_usec": Time.get_ticks_usec(),
	}


## Swap every staged owner in one main-thread phase, then wait for two physics
## frames. Old nodes stay detached and recoverable until finalize or rollback.
func commit_factory_replacements(lease: Dictionary) -> bool:
	if not _replacement_lease_is_valid(lease, &"staged") or _replacement_busy:
		return false
	_replacement_busy = true
	var replacements: Dictionary = lease.get("replacements", {})
	for cell: Vector2i in lease.get("cells", []):
		var record: Dictionary = _records.get(cell, {})
		var current_state := str(record.get("state", ""))
		var replacement: Dictionary = replacements.get(cell, {})
		var before := replacement.get("before") as Node3D
		if before == null:
			if current_state == "ready":
				before = record.get("chunk") as Node3D
				var after_value: Variant = (lease.get("builder") as Callable).call(cell)
				if not is_instance_valid(before) or before.get_parent() != _chunk_root \
						or not after_value is Node3D or not is_instance_valid(after_value) \
						or (after_value as Node3D).get_parent() != null:
					_free_unattached_factory_value(after_value)
					_rollback_staged_replacements(replacements)
					_replacement_busy = false
					return false
				var after := after_value as Node3D
				after.position = Vector3(float(cell.x) * _cell_size, 0.0, float(cell.y) * _cell_size)
				replacement["before"] = before
				replacement["after"] = after
				replacements[cell] = replacement
			elif current_state in ["requested", "queued", "attaching", "waiting_physics", "retry_wait"]:
				_discard_unpublished_cell(cell)
			continue
		if current_state != "ready" or record.get("chunk") != before \
				or before.get_parent() != _chunk_root:
			_rollback_staged_replacements(replacements)
			_replacement_busy = false
			return false
	lease["state"] = &"committing"
	# Remove every old owner before attaching any replacement, so a stable
	# placement ID and its collision bodies are never live twice.
	for cell: Vector2i in lease.get("cells", []):
		var replacement: Dictionary = replacements.get(cell, {})
		var before := replacement.get("before") as Node3D
		if not is_instance_valid(before):
			continue
		_chunk_root.remove_child(before)
		var record: Dictionary = _records.get(cell, {})
		record["state"] = "replacing"
		_records[cell] = record
	for cell: Vector2i in lease.get("cells", []):
		var replacement: Dictionary = replacements.get(cell, {})
		var after := replacement.get("after") as Node3D
		if not is_instance_valid(after):
			continue
		_chunk_root.add_child(after)
	for cell: Vector2i in lease.get("cells", []):
		var replacement: Dictionary = replacements.get(cell, {})
		if replacement.get("before") == null:
			continue
		var after := replacement.get("after") as Node3D
		if not is_instance_valid(after) or after.get_parent() != _chunk_root:
			rollback_factory_replacements(lease)
			return false
		if replacement.get("before") is Node3D:
			var record: Dictionary = _records.get(cell, {})
			record["state"] = "ready"
			record["chunk"] = after
			record["factory_chunk"] = after
			record["ready_ms"] = _elapsed_ms(int(record.get("started_usec", Time.get_ticks_usec())))
			_records[cell] = record
	lease["state"] = &"committed"
	return true


## Finalize a successful swap after its data owner has committed. This releases
## old nodes, publishes the normal streamer signals, and resumes queued work.
func finalize_factory_replacements(lease: Dictionary) -> bool:
	if not _replacement_lease_is_valid(lease, &"committed") or not _replacement_busy:
		return false
	var replacements: Dictionary = lease.get("replacements", {})
	for cell: Vector2i in lease.get("cells", []):
		var replacement: Dictionary = replacements.get(cell, {})
		var before := replacement.get("before") as Node3D
		var after := replacement.get("after") as Node3D
		if is_instance_valid(before):
			chunk_retiring.emit(cell, before)
			if is_instance_valid(before) and before.get_parent() == null:
				before.queue_free()
		if is_instance_valid(after):
			chunk_activated.emit(cell, after)
	lease["state"] = &"finalized"
	_replacement_busy = false
	_reconcile_interest()
	return true


## Restore the detached old owners synchronously. Commit and rollback both
## finish before the next physics step, so rejected edits cannot expose their
## replacement bodies to gameplay.
func rollback_factory_replacements(lease: Dictionary) -> bool:
	if not _replacement_lease_is_valid(lease, [&"staged", &"committing", &"committed"]):
		return false
	var state := StringName(str(lease.get("state", "")))
	var replacements: Dictionary = lease.get("replacements", {})
	if state in [&"committing", &"committed"]:
		for cell: Vector2i in lease.get("cells", []):
			var replacement: Dictionary = replacements.get(cell, {})
			var after := replacement.get("after") as Node3D
			var before := replacement.get("before") as Node3D
			if is_instance_valid(after) and after.get_parent() == _chunk_root:
				_chunk_root.remove_child(after)
			if is_instance_valid(before) and before.get_parent() == null:
				_chunk_root.add_child(before)
			var record: Dictionary = _records.get(cell, {})
			if is_instance_valid(before):
				record["state"] = "ready"
				record["chunk"] = before
				record["factory_chunk"] = before
				_records[cell] = record
			if is_instance_valid(after):
				after.queue_free()
	else:
		_rollback_staged_replacements(replacements)
	lease["state"] = &"rolled_back"
	_replacement_busy = false
	_reconcile_interest()
	return true


func _finish_configuration(cell_size: float) -> void:
	_cell_size = maxf(cell_size, 0.001)
	_tree = _chunk_root.get_tree() if is_instance_valid(_chunk_root) else null
	_records.clear()
	_attach_queue.clear()
	_waiting_for_physics.clear()
	_peer_positions.clear()
	_runner_position = Vector3.ZERO
	_has_runner_position = false
	_cell_leases.clear()
	if _tree != null:
		_tree.process_frame.connect(_on_process_frame)
		_tree.physics_frame.connect(_on_physics_frame)
		_connected = true
	_shutting_down = false


func update_interest(world_position: Vector3) -> void:
	if world_position.is_finite():
		_runner_position = world_position
		_has_runner_position = true
	_reconcile_interest()


## A lease keeps this cell wanted alongside runner and peer positions.
func retain_cell(cell: Vector2i) -> void:
	_cell_leases[cell] = int(_cell_leases.get(cell, 0)) + 1
	_reconcile_interest()


func release_cell(cell: Vector2i) -> void:
	var count := int(_cell_leases.get(cell, 0))
	if count <= 1:
		_cell_leases.erase(cell)
	else:
		_cell_leases[cell] = count - 1
	_reconcile_interest()


func set_peer_interest(peer_id: int, position: Vector3) -> void:
	if position.is_finite():
		_peer_positions[peer_id] = position
		_reconcile_interest()


func remove_peer_interest(peer_id: int) -> void:
	_peer_positions.erase(peer_id)
	_reconcile_interest()


func _reconcile_interest() -> void:
	if _shutting_down or _replacement_busy:
		return
	if not is_instance_valid(_chunk_root) or _tree == null:
		return

	var source_positions: Array[Vector3] = []
	if _has_runner_position:
		source_positions.append(_runner_position)
	for position: Vector3 in _peer_positions.values():
		source_positions.append(position)

	for cell: Vector2i in _available_cells:
		var record: Dictionary = _records.get(cell, {})
		var state: String = record.get("state", "")
		var threshold := unload_distance if state in [
			"requested", "queued", "attaching", "waiting_physics", "ready", "retry_wait"
		] else load_distance
		var distance := INF
		var directly_occupied := false
		for position: Vector3 in source_positions:
			distance = minf(distance, _distance_to_cell(position, cell))
			if cell == cell_for_position(position):
				directly_occupied = true
		var desired := int(_cell_leases.get(cell, 0)) > 0 or distance <= threshold
		if directly_occupied and distance <= maxf(load_distance, _cell_size):
			desired = true

		if desired:
			if record.is_empty():
				_request_cell(cell)
			elif state != "failed":
				record["wanted"] = true
				_records[cell] = record
			continue

		match state:
			"requested":
				record["wanted"] = false
				_records[cell] = record
			"queued", "attaching", "waiting_physics":
				_discard_unpublished_cell(cell)
			"ready":
				_retire_if_present(cell)
			"retry_wait", "failed":
				_records.erase(cell)


func interested_cells(position: Vector3) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _available_cells:
		if _distance_to_cell(position, cell) <= unload_distance:
			cells.append(cell)
	return cells


func cell_for_position(world_position: Vector3) -> Vector2i:
	return Vector2i(floori(world_position.x / _cell_size), floori(world_position.z / _cell_size))


func is_chunk_ready(cell: Vector2i) -> bool:
	return _records.get(cell, {}).get("state", "") == "ready"


## Returns the cells whose chunk scenes are currently attached and ready.
func get_loaded_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell_value in _records.keys():
		var cell: Vector2i = cell_value
		var record: Dictionary = _records.get(cell, {})
		if record.get("state", "") == "ready" and is_instance_valid(record.get("chunk")):
			cells.append(cell)
	cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x
	)
	return cells


func has_chunk_failed(cell: Vector2i) -> bool:
	return _records.get(cell, {}).get("state", "") == "failed"


func is_chunk_unavailable(cell: Vector2i) -> bool:
	var record: Dictionary = _records.get(cell, {})
	return record.get("state", "") == "failed" and bool(record.get("unavailable", false))


func retry_failed_cell(cell: Vector2i) -> void:
	var record: Dictionary = _records.get(cell, {})
	if record.get("state", "") in [
		"requested", "queued", "attaching", "waiting_physics", "ready", "retry_wait"
	]:
		return
	if record.get("state", "") != "failed":
		return

	var configured_path := _configured_path(cell)
	if bool(record.get("unavailable", false)) and String(record.get("path", "")) == configured_path:
		return
	_records.erase(cell)
	_attach_queue.erase(cell)
	_waiting_for_physics.erase(cell)
	_request_cell(cell)


func _configured_path(cell: Vector2i) -> String:
	var path_value: Variant = _scene_paths.get(cell)
	return path_value if path_value is String else ""


func get_chunk(cell: Vector2i) -> Node3D:
	var record: Dictionary = _records.get(cell, {})
	if record.get("state", "") != "ready":
		return null
	var chunk: Node3D = record.get("chunk", record.get("factory_chunk"))
	return chunk if is_instance_valid(chunk) else null


## request_ms is threaded-load time, attachment_ms is main-thread instantiate+attach
## time, and ready_ms is total time through a completed physics step.
func get_chunk_stats(cell: Vector2i) -> Dictionary:
	var record: Dictionary = _records.get(cell, {})
	if record.is_empty():
		return {}
	return {
		"request_ms": record.get("request_ms", -1.0),
		"instantiate_ms": record.get("instantiate_ms", -1.0),
		"scene_entry_ms": record.get("scene_entry_ms", -1.0),
		"attachment_ms": record.get("attachment_ms", -1.0),
		"ready_ms": record.get("ready_ms", -1.0),
	}


func _request_cell(cell: Vector2i, automatic_retry: bool = false) -> void:
	var prior: Dictionary = _records.get(cell, {})
	var state: String = prior.get("state", "")
	if state in ["requested", "queued", "attaching", "waiting_physics", "ready", "failed"]:
		return
	if state == "retry_wait" and not automatic_retry:
		return

	var path := _configured_path(cell)
	var retry_count := int(prior.get("automatic_retry_count", 0)) if automatic_retry else 0
	var started := Time.get_ticks_usec()
	var record := {
		"state": "requested",
		"path": path,
		"started_usec": started,
		"request_ms": -1.0,
		"instantiate_ms": -1.0,
		"scene_entry_ms": -1.0,
		"attachment_ms": -1.0,
		"ready_ms": -1.0,
		"automatic_retry_count": retry_count,
		"wanted": true,
	}
	_records[cell] = record
	if _factory_mode:
		return
	if path.is_empty():
		_handle_attempt_failure(cell, "No scene path configured for cell %s." % cell, true)
		return

	var err := _begin_scene_request(path)
	if err != OK:
		_handle_attempt_failure(
			cell,
			"Threaded request failed for %s (error %d)." % [path, err],
			_is_permanent_request_error(path, err)
		)


func _on_process_frame() -> void:
	if _shutting_down or _replacement_busy:
		return
	_poll_requests()
	_schedule_automatic_retries()
	if is_instance_valid(_chunk_root):
		_attach_one_queued_chunk()


func _poll_requests() -> void:
	var factory_build_budget := 1
	for cell_variant in _records.keys():
		var cell: Vector2i = cell_variant
		var record: Dictionary = _records.get(cell, {})
		if record.get("state", "") != "requested":
			continue
		if _factory_mode:
			if factory_build_budget <= 0:
				continue
			factory_build_budget -= 1
			_build_factory_cell(cell)
			continue
		var path: String = record["path"]
		var status := _scene_request_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var resource := _take_scene_request(path)
			record["request_ms"] = _elapsed_ms(record["started_usec"])
			if not record.get("wanted", false):
				_records.erase(cell)
				continue
			if not (resource is PackedScene):
				_fail_cell(cell, "Loaded resource is not a PackedScene: %s" % path, true)
				continue
			record["packed_scene"] = resource
			record["state"] = "queued"
			_records[cell] = record
			if not _attach_queue.has(cell):
				_attach_queue.append(cell)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			if status == ResourceLoader.THREAD_LOAD_FAILED:
				_take_scene_request(path)
			if not record.get("wanted", false):
				_records.erase(cell)
				continue
			_handle_attempt_failure(
				cell,
				"Threaded load failed for %s (status %d)." % [path, status],
				status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE or not ResourceLoader.exists(path)
			)


func _build_factory_cell(cell: Vector2i) -> void:
	if not _factory_builder.is_valid():
		_fail_cell(cell, "No in-memory chunk factory is configured.", true)
		return
	var build_started := Time.get_ticks_usec()
	var built: Variant = _factory_builder.call(cell)
	var build_ms := _elapsed_ms(build_started)
	var current: Dictionary = _records.get(cell, {})
	if current.get("state", "") != "requested":
		_free_unattached_factory_value(built)
		return
	if not current.get("wanted", false):
		_records.erase(cell)
		_free_unattached_factory_value(built)
		return
	if not (built is Node3D) or not is_instance_valid(built):
		_free_unattached_factory_value(built)
		_fail_cell(cell, "The in-memory chunk factory must return a Node3D.", true)
		return
	if built.get_parent() != null:
		_fail_cell(cell, "The in-memory chunk factory must return an unattached Node3D.", true)
		return
	current["factory_chunk"] = built
	current["request_ms"] = 0.0
	current["instantiate_ms"] = build_ms
	current["state"] = "queued"
	_records[cell] = current
	if not _attach_queue.has(cell):
		_attach_queue.append(cell)


func _free_unattached_factory_value(value: Variant) -> void:
	if value is Node and is_instance_valid(value) and value.get_parent() == null:
		value.queue_free()


func _schedule_automatic_retries() -> void:
	var now := Time.get_ticks_usec()
	var retry_cells: Array[Vector2i] = []
	for cell_variant in _records.keys():
		var cell: Vector2i = cell_variant
		var record: Dictionary = _records.get(cell, {})
		if record.get("state", "") == "retry_wait" and record.get("wanted", false):
			if now >= int(record.get("retry_after_usec", 0)):
				retry_cells.append(cell)
	for cell in retry_cells:
		_request_cell(cell, true)


func _handle_attempt_failure(cell: Vector2i, reason: String, unavailable: bool) -> void:
	var record: Dictionary = _records.get(cell, {})
	if not record.get("wanted", false):
		_records.erase(cell)
		return
	if unavailable:
		_fail_cell(cell, reason, true)
		return

	var retry_count := int(record.get("automatic_retry_count", 0))
	if retry_count < MAX_AUTOMATIC_RETRIES:
		record["state"] = "retry_wait"
		record["automatic_retry_count"] = retry_count + 1
		record["retry_after_usec"] = Time.get_ticks_usec() + AUTOMATIC_RETRY_DELAY_USEC
		_records[cell] = record
		return
	_fail_cell(cell, reason, false)


func _attach_one_queued_chunk() -> void:
	while not _attach_queue.is_empty():
		var cell: Vector2i = _attach_queue.pop_front()
		var record: Dictionary = _records.get(cell, {})
		if record.get("state", "") != "queued":
			continue
		if not record.get("wanted", false):
			_discard_unpublished_cell(cell)
			continue
		var instantiate_started := Time.get_ticks_usec()
		record["state"] = "attaching"
		var instance: Variant
		var instantiate_ms: float
		if _factory_mode:
			instance = record.get("factory_chunk")
			instantiate_ms = float(record.get("instantiate_ms", 0.0))
		else:
			var packed_scene: PackedScene = record.get("packed_scene")
			instance = packed_scene.instantiate() if packed_scene != null else null
			instantiate_ms = float(Time.get_ticks_usec() - instantiate_started) / 1000.0
		if not (instance is Node3D):
			if is_instance_valid(instance):
				instance.queue_free()
			_fail_cell(cell, "Chunk root must be a Node3D.", true)
			return
		var chunk: Node3D = instance
		if chunk.get_parent() != null:
			_fail_cell(cell, "Chunk root must be unattached before streaming.", true)
			return
		chunk.position = Vector3(float(cell.x) * _cell_size, 0.0, float(cell.y) * _cell_size)
		record["chunk"] = chunk
		record["instantiate_ms"] = instantiate_ms
		_records[cell] = record
		var scene_entry_started := Time.get_ticks_usec()
		_chunk_root.add_child(chunk)
		var scene_entry_ms := float(Time.get_ticks_usec() - scene_entry_started) / 1000.0
		var current: Dictionary = _records.get(cell, {})
		if current.get("chunk") != chunk:
			if is_instance_valid(chunk):
				chunk.queue_free()
			return
		if not current.get("wanted", false):
			_discard_unpublished_cell(cell)
			return
		current["scene_entry_ms"] = scene_entry_ms
		current["attachment_ms"] = instantiate_ms + scene_entry_ms
		current["state"] = "waiting_physics"
		current["physics_frames_waited"] = 0
		_records[cell] = current
		if not _waiting_for_physics.has(cell):
			_waiting_for_physics.append(cell)
		return # One scene attachment per rendered frame.


func _on_physics_frame() -> void:
	if _replacement_busy or not is_instance_valid(_chunk_root):
		return
	var ready_cells := _waiting_for_physics.duplicate()
	_waiting_for_physics.clear()
	for cell in ready_cells:
		var record: Dictionary = _records.get(cell, {})
		if record.get("state", "") != "waiting_physics":
			continue
		if not record.get("wanted", false):
			_discard_unpublished_cell(cell)
			continue
		record["physics_frames_waited"] = int(record.get("physics_frames_waited", 0)) + 1
		if record["physics_frames_waited"] < 2:
			_records[cell] = record
			_waiting_for_physics.append(cell)
			continue
		var chunk: Node3D = record.get("chunk")
		if not is_instance_valid(chunk):
			_handle_attempt_failure(cell, "Chunk was removed before physics readiness.", false)
			continue
		record["state"] = "ready"
		record["ready_ms"] = _elapsed_ms(record["started_usec"])
		_records[cell] = record
		chunk_activated.emit(cell, chunk)


func _retire_if_present(cell: Vector2i) -> void:
	var record: Dictionary = _records.get(cell, {})
	if record.get("state", "") != "ready":
		return
	var chunk: Node3D = record.get("chunk")
	_records.erase(cell)
	_waiting_for_physics.erase(cell)
	if is_instance_valid(chunk):
		chunk_retiring.emit(cell, chunk)
		if is_instance_valid(chunk):
			chunk.queue_free()


func _discard_unpublished_cell(cell: Vector2i) -> void:
	var record: Dictionary = _records.get(cell, {})
	if record.get("state", "") == "ready":
		_retire_if_present(cell)
		return
	_records.erase(cell)
	_attach_queue.erase(cell)
	_waiting_for_physics.erase(cell)
	var chunk: Node3D = record.get("chunk", record.get("factory_chunk"))
	if is_instance_valid(chunk):
		chunk.queue_free()


func _fail_cell(cell: Vector2i, reason: String, unavailable: bool = false) -> void:
	var record: Dictionary = _records.get(cell, {})
	if not record.get("wanted", false):
		_records.erase(cell)
		return
	if record.get("state", "") == "failed":
		return
	var chunk: Node3D = record.get("chunk", record.get("factory_chunk"))
	if is_instance_valid(chunk):
		chunk.queue_free()
	_attach_queue.erase(cell)
	_waiting_for_physics.erase(cell)
	record["state"] = "failed"
	record["unavailable"] = unavailable
	record["ready_ms"] = -1.0
	record.erase("chunk")
	record.erase("packed_scene")
	record.erase("factory_chunk")
	_records[cell] = record
	chunk_failed.emit(cell, reason)


func _is_permanent_request_error(path: String, err: Error) -> bool:
	var known_permanent := err in [ERR_FILE_NOT_FOUND, ERR_CANT_OPEN, ERR_FILE_CORRUPT, ERR_INVALID_DATA, ERR_INVALID_PARAMETER]
	return known_permanent or not ResourceLoader.exists(path)


func _begin_scene_request(path: String) -> Error:
	return ResourceLoader.load_threaded_request(path, "PackedScene")


func _scene_request_status(path: String) -> int:
	return ResourceLoader.load_threaded_get_status(path)


func _take_scene_request(path: String) -> Resource:
	return ResourceLoader.load_threaded_get(path)


func _distance_to_cell(position: Vector3, cell: Vector2i) -> float:
	var center_x := (float(cell.x) + 0.5) * _cell_size
	var center_z := (float(cell.y) + 0.5) * _cell_size
	return Vector2(position.x - center_x, position.z - center_z).length()


func _elapsed_ms(started_usec: int) -> float:
	return float(Time.get_ticks_usec() - started_usec) / 1000.0


func _disconnect_tree() -> void:
	if _connected and is_instance_valid(_tree):
		if _tree.process_frame.is_connected(_on_process_frame):
			_tree.process_frame.disconnect(_on_process_frame)
		if _tree.physics_frame.is_connected(_on_physics_frame):
			_tree.physics_frame.disconnect(_on_physics_frame)
	_connected = false


func _release_owned_chunks() -> void:
	var old_records := _records
	_records = {}
	for cell_variant in old_records.keys():
		var cell: Vector2i = cell_variant
		var record: Dictionary = old_records[cell]
		var chunk: Node3D = record.get("chunk", record.get("factory_chunk"))
		if is_instance_valid(chunk):
			if record.get("state", "") == "ready":
				chunk_retiring.emit(cell, chunk)
			if is_instance_valid(chunk):
				chunk.queue_free()
	_attach_queue.clear()
	_waiting_for_physics.clear()
	_replacement_busy = false


func _replacement_lease_is_valid(lease: Dictionary, expected_state: Variant) -> bool:
	if int(lease.get("owner_id", -1)) != get_instance_id():
		return false
	var state := StringName(str(lease.get("state", "")))
	if expected_state is Array:
		return expected_state.has(state)
	return state == expected_state


func _rollback_staged_replacements(replacements: Dictionary) -> void:
	for replacement: Dictionary in replacements.values():
		var after := replacement.get("after") as Node3D
		if is_instance_valid(after) and after.get_parent() == null:
			after.free()


func _exit_tree() -> void:
	_shutting_down = true
	_discard_pending_requests()
	_release_owned_chunks()
	_disconnect_tree()


func _discard_pending_requests() -> void:
	var paths: Array[String] = []
	for record: Dictionary in _records.values():
		if record.get("state", "") == "requested" and not String(record.get("path", "")).is_empty():
			paths.append(record["path"])
	if not paths.is_empty() and is_instance_valid(_tree):
		_drain_requests(_tree, paths)


static func _drain_requests(tree: SceneTree, paths: Array[String]) -> void:
	# Each request has a corresponding get, including cells that use the same scene.
	# The drain lives with the tree so releasing a world never waits on its I/O.
	while not paths.is_empty():
		for index in range(paths.size() - 1, -1, -1):
			var path := paths[index]
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				ResourceLoader.load_threaded_get(path)
			paths.remove_at(index)
		if not paths.is_empty():
			await tree.process_frame
