extends "res://features/world_streaming/world_chunk_streamer.gd"

## Deterministic request seam for the isolated streaming fixture. Unconfigured
## paths still use ResourceLoader's real threaded request implementation.

var request_counts: Dictionary = {}
var take_counts: Dictionary = {}
var status_poll_counts: Dictionary = {}

var _delays: Dictionary = {}
var _failures_before_success: Dictionary = {}
var _controlled_requests: Dictionary = {}


func set_path_delay(path: String, frames: int) -> void:
	_delays[path] = maxi(frames, 0)


func set_failures_before_success(path: String, count: int) -> void:
	_failures_before_success[path] = maxi(count, 0)


func request_count(path: String) -> int:
	return int(request_counts.get(path, 0))


func take_count(path: String) -> int:
	return int(take_counts.get(path, 0))


func status_poll_count(path: String) -> int:
	return int(status_poll_counts.get(path, 0))


func _begin_scene_request(path: String) -> Error:
	request_counts[path] = request_count(path) + 1
	if _delays.has(path) or _failures_before_success.has(path):
		var failures_left := int(_failures_before_success.get(path, 0))
		if failures_left > 0:
			_failures_before_success[path] = failures_left - 1
		_controlled_requests[path] = {
			"frames_left": int(_delays.get(path, 0)),
			"status": ResourceLoader.THREAD_LOAD_FAILED if failures_left > 0 else ResourceLoader.THREAD_LOAD_LOADED,
		}
		return OK
	return super._begin_scene_request(path)


func _scene_request_status(path: String) -> int:
	if not _controlled_requests.has(path):
		return super._scene_request_status(path)
	status_poll_counts[path] = status_poll_count(path) + 1
	var request: Dictionary = _controlled_requests[path]
	var frames_left := int(request.get("frames_left", 0))
	if frames_left > 0:
		request["frames_left"] = frames_left - 1
		_controlled_requests[path] = request
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	return int(request.get("status", ResourceLoader.THREAD_LOAD_INVALID_RESOURCE))


func _take_scene_request(path: String) -> Resource:
	take_counts[path] = take_count(path) + 1
	if not _controlled_requests.has(path):
		return super._take_scene_request(path)
	var request: Dictionary = _controlled_requests[path]
	_controlled_requests.erase(path)
	if int(request.get("status", ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)) != ResourceLoader.THREAD_LOAD_LOADED:
		return null
	return load(path)
