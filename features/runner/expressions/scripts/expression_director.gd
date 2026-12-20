extends Node
## Actor-local expression arbitration for the shared HeroFace and expression cloud.
signal requests_cleared

const FALL_PRIORITY := 50
const IDS = [&"neutral", &"gentle_neutral", &"open_smile", &"bright_smile", &"delighted",
	&"playful_wink", &"soft_determination", &"focused_determination", &"tiny_pout", &"brave_little_smile",
	&"surprised", &"little_gasp", &"wide_eyed_gasp", &"startled_squeal", &"free_fall_squeal",
	&"sleepy", &"scared", &"angry", &"sad", &"crying"]
const FACE_POSES := ["neutral", "neutral", "happy", "happy", "excited",
	"mischievous", "determined", "determined", "disappointed", "relieved",
	"surprised", "surprised", "surprise", "scared", "scared",
	"sleepy", "scared", "angry", "sad", "sad"]
const NAMES = ["Neutral", "Gentle neutral", "Open smile", "Bright smile", "Delighted",
	"Playful wink", "Soft determination", "Focused determination", "Tiny pout", "Brave little smile",
	"Surprised", "Little gasp", "Wide-eyed gasp", "Startled squeal", "Free-fall squeal",
	"Sleepy", "Scared", "Angry", "Sad", "Crying"]

var _requests: Dictionary = {}
var _automatic_face := -1
var _next_handle := 1
var _face_manual := false
var _face_index := -1
var _cloud_index := -1
var _face: Node = null
var _cloud = null
var _face_setup_attempted := false


func _ready() -> void:
	set_process(false)
	var actor := get_parent()
	if actor != null and actor.has_signal("motion_updated"):
		actor.connect("motion_updated", _on_motion_updated)


func _on_motion_updated(state: ShCharacterSnapshot) -> void:
	if state != null and state.was_reset:
		clear_requests()


func request_expression(id: StringName, duration: float = 0.0, priority: int = 0, output: StringName = &"both") -> int:
	var index := IDS.find(id)
	if index < 0 or output not in [&"face", &"cloud", &"both"] or duration < 0.0 or not is_finite(duration):
		return -1
	var handle := _next_handle
	_next_handle += 1
	_requests[handle] = {"index": index, "remaining": duration, "timed": duration > 0.0, "priority": priority, "output": output}
	_refresh()
	return handle


func has_request(handle: int) -> bool:
	return _requests.has(handle)


func release_expression(handle: int) -> void:
	if _requests.erase(handle):
		_refresh()


## The actor's HeroFace owns transitions and automatic gameplay reactions.
func _ensure_face() -> bool:
	if not is_instance_valid(_face):
		_face = get_parent().get_node_or_null("HeroFace")
	return is_instance_valid(_face)


func _apply_face(index: int) -> void:
	if not _ensure_face():
		return
	if index < 0:
		_face.call("clear_expression_override")
	else:
		_face.call("set_expression", FACE_POSES[index])


func set_automatic(face_index: int) -> void:
	if face_index == _automatic_face:
		return
	_automatic_face = face_index
	_refresh()


func clear_requests() -> void:
	_requests.clear()
	_face_manual = false
	_automatic_face = -1
	_face_index = -1
	_cloud_index = -1
	if _face != null:
		_face.call("clear_expression_override")
	if _cloud != null:
		_cloud.clear_pose()
	set_process(false)
	requests_cleared.emit()


func _process(delta: float) -> void:
	var expired := false
	for handle in _requests.keys():
		var entry: Dictionary = _requests[handle]
		if entry.timed:
			entry.remaining -= delta
			if entry.remaining <= 0.0:
				_requests.erase(handle)
				expired = true
	if expired:
		_refresh()


func _winner(channel: StringName) -> int:
	var best := -1
	for handle: int in _requests:
		var entry: Dictionary = _requests[handle]
		if entry.output != channel and entry.output != &"both":
			continue
		if best < 0 or entry.priority > _requests[best].priority or (entry.priority == _requests[best].priority and handle > best):
			best = handle
	# A held picker override has priority 100. Ordinary authored cues yield to a flail.
	if channel == &"face" and best >= 0 and _automatic_face in [11, 14] and _requests[best].priority < FALL_PRIORITY:
		return -1
	return best


func _refresh() -> void:
	var timed := false
	for entry: Dictionary in _requests.values():
		if entry.timed:
			timed = true
			break
	set_process(timed)
	var face_handle := _winner(&"face")
	var face_index := _automatic_face if face_handle < 0 else int(_requests[face_handle].index)
	if face_index != _face_index or (face_handle >= 0 and not _face_manual):
		_apply_face(face_index if face_handle >= 0 else -1)
		_face_index = face_index
	_face_manual = face_handle >= 0
	var cloud_handle := _winner(&"cloud")
	var cloud_index := -1 if cloud_handle < 0 else int(_requests[cloud_handle].index)
	if cloud_index != _cloud_index:
		if _cloud == null:
			_cloud = preload("res://features/runner/expressions/scripts/expression_cloud.gd").new()
			_cloud.name = "ExpressionCloud"
			get_parent().add_child(_cloud)
		if cloud_handle >= 0:
			_cloud.show_pose(cloud_index)
		else:
			_cloud.clear_pose()
		_cloud_index = cloud_index
