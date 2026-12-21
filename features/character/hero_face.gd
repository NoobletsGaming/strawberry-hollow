extends Node
## Per-character facial presentation. Manual expressions override reactions until
## released; individual controls and a timed speech track can layer over either.

const FaceDetails := preload("res://features/character/hero_face_details.gd")

const SHAPES := [
	"Blink", "Happy", "Worried", "Sad", "Surprise", "LookLeft", "LookRight",
	"BlinkL", "BlinkR", "BrowUpL", "BrowUpR", "BrowDownL", "BrowDownR",
	"AA", "EE", "OO", "FV", "MBP",
]
const VISEMES := ["AA", "EE", "OO", "FV", "MBP"]
const EYE_EXPRESSIONS := ["Happy", "Worried", "Sad", "Surprise", "LookLeft", "LookRight"]
const POSES := {
	"neutral": {},
	"blink": {"Blink": 1.0},
	"happy": {"Happy": 1.0},
	"excited": {"Happy": 0.78, "Surprise": 0.22, "BrowUpL": 0.32, "BrowUpR": 0.32},
	"worried": {"Worried": 1.0},
	"sad": {"Sad": 1.0},
	"surprise": {"Surprise": 1.0},
	"surprised": {"Surprise": 0.78, "BrowUpL": 0.28, "BrowUpR": 0.28},
	"scared": {"Worried": 0.45, "Surprise": 0.55, "BrowUpL": 0.32, "BrowUpR": 0.32},
	"frightened": {"Worried": 0.45, "Surprise": 0.55, "BrowUpL": 0.32, "BrowUpR": 0.32},
	"curious": {"LookLeft": 0.26, "BrowUpL": 0.55, "BrowDownR": 0.12},
	"confused": {"Worried": 0.30, "BrowUpL": 0.50, "BrowDownR": 0.35},
	"determined": {"BrowDownL": 0.62, "BrowDownR": 0.62},
	"sleepy": {"BlinkL": 0.48, "BlinkR": 0.48, "Sad": 0.16},
	"embarrassed": {"Happy": 0.22, "Worried": 0.38, "BlinkL": 0.18, "BlinkR": 0.18},
	"angry": {"BrowDownL": 0.84, "BrowDownR": 0.84, "Worried": 0.12},
	"mischievous": {"Happy": 0.55, "BrowUpL": 0.48, "BrowDownR": 0.26, "BlinkR": 0.10},
	"affectionate": {"Happy": 0.70, "BlinkL": 0.12, "BlinkR": 0.12, "BrowUpL": 0.16, "BrowUpR": 0.16},
	"disappointed": {"Sad": 0.72, "BrowDownL": 0.28, "BrowDownR": 0.28, "BlinkL": 0.12, "BlinkR": 0.12},
	"relieved": {"Happy": 0.46, "BlinkL": 0.25, "BlinkR": 0.25, "BrowUpL": 0.12, "BrowUpR": 0.12},
	"lookleft": {"LookLeft": 1.0},
	"lookright": {"LookRight": 1.0},
	# Keep the four previously approved review poses.
	"e": {"Worried": 0.70, "LookRight": 0.30},
	"f": {"Sad": 0.82, "Blink": 0.18},
	"g": {"Worried": 0.65, "Surprise": 0.35},
	"h": {"Happy": 1.0},
}

@export var automatic_blink := true
@export_range(0.0, 2.0, 0.01) var transition_seconds := 0.16
@export_range(0.2, 20.0, 0.1) var blink_interval_min := 3.0
@export_range(0.2, 20.0, 0.1) var blink_interval_max := 6.0
@export_range(0.05, 1.0, 0.01) var blink_duration := 0.18
## Time spent blending into the next timed mouth shape.
@export_range(0.0, 0.25, 0.01) var viseme_transition_seconds := 0.06

var _details := FaceDetails.new()
var _visual_details_enabled := true
var _hair_finish_enabled := true
var _model: Node
var _curiosity := 0.0
var _visual_weights: Dictionary = {}
var _bindings: Array[Dictionary] = []
var _current: Dictionary = {}
var _target: Dictionary = {}
var _controls: Dictionary = {}
var _pose_name := "neutral"
var _automatic_pose := "neutral"
var _manual_pose := ""
var _reaction_pose := ""
var _reaction_remaining := 0.0
var _event_reaction_pose := ""
var _event_reaction_remaining := 0.0
var _had_gameplay_snapshot := false
var _gameplay_was_grounded := false
var _blink_wait := 4.0
var _blink_elapsed := -1.0
var _rng := RandomNumberGenerator.new()
var _speech_cues: Array[Dictionary] = []
var _speech_time := 0.0
var _speech_end := 0.0
var _speech_audio: Node
var _speech_audio_started := false


func _ready() -> void:
	var model := get_node_or_null("../VisualPivot/ChibiModel")
	if model != null:
		bind(model)
	_rng.randomize()
	_reset_blink_timer()


## Returns the number of meshes exposing supported shapes. Existing shared mesh
## resources are untouched; each actor owns its own MeshInstance3D weights.
func bind(model: Node) -> int:
	var same_model := is_instance_valid(_model) and _model == model
	if not same_model:
		_details.release()
	_curiosity = 0.0
	_visual_weights.clear()
	_model = model
	_bindings.clear()
	_current.clear()
	_target.clear()
	_controls.clear()
	_manual_pose = ""
	_automatic_pose = "neutral"
	_pose_name = "neutral"
	_reaction_remaining = 0.0
	_event_reaction_remaining = 0.0
	_had_gameplay_snapshot = false
	stop_visemes()
	_blink_elapsed = -1.0
	_reset_blink_timer()
	if model == null:
		return 0
	var candidates: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		candidates.push_front(model)
	for candidate in candidates:
		var instance := candidate as MeshInstance3D
		if instance.mesh == null:
			continue
		var indices: Dictionary = {}
		for i in instance.mesh.get_blend_shape_count():
			var key := str(instance.mesh.get_blend_shape_name(i))
			if key in SHAPES:
				indices[key] = i
		if not indices.is_empty():
			_bindings.append({"mesh": instance, "indices": indices})
			for index in indices.values():
				instance.set_blend_shape_value(index, 0.0)
	if _visual_details_enabled and not same_model:
		_details.bind(model, _hair_finish_enabled)
	return _bindings.size()


## Disable added geometry when a separate review renderer owns the face.
func set_visual_details_enabled(enabled: bool) -> void:
	if _visual_details_enabled == enabled:
		return
	_visual_details_enabled = enabled
	if enabled and is_instance_valid(_model):
		_details.bind(_model, _hair_finish_enabled)
	else:
		_details.release()


## Toggle the shared hair finish for matched comparisons.
func set_hair_finish_enabled(enabled: bool) -> void:
	if _hair_finish_enabled == enabled:
		return
	_hair_finish_enabled = enabled
	if _visual_details_enabled and is_instance_valid(_model):
		_details.release()
		_details.bind(_model, _hair_finish_enabled)


## Supply explicit expression detail weights for a staged performance.
func set_visual_expression_weights(curiosity: float, delight: float, surprise: float) -> void:
	if not is_finite(curiosity) or not is_finite(delight) or not is_finite(surprise):
		return
	_visual_weights = {"curiosity": clampf(curiosity, 0.0, 1.0),
		"delight": clampf(delight, 0.0, 1.0), "surprise": clampf(surprise, 0.0, 1.0)}


func clear_visual_expression_weights() -> void:
	_visual_weights.clear()


## Holds a named expression, review pose E-H, or a single shape until cleared.
## "Auto" is a convenient alias for clear_expression_override().
## Unknown names leave the current selection untouched.
func set_expression(name: String) -> bool:
	var key := _canonical_name(name)
	if key == "auto":
		clear_expression_override()
		return true
	if not POSES.has(key):
		var shape := _shape_name(name)
		if shape.is_empty():
			return false
	_manual_pose = key
	_refresh_effective_pose()
	return true


func clear_expression_override() -> void:
	_manual_pose = ""
	_refresh_effective_pose()


## A transient event reaction sits above gameplay but below a manual choice.
func react(name: String, seconds: float) -> bool:
	var key := _canonical_name(name)
	if not POSES.has(key) or not is_finite(seconds) or seconds <= 0.0:
		return false
	_event_reaction_pose = key
	_event_reaction_remaining = seconds
	_refresh_effective_pose()
	return true


## The effective target, before smoothing; useful for matching other acting.
func get_expression() -> String:
	return _pose_name


## Set an individual blend-shape channel. Values are independent of other
## channels; a subsequent clear_control() restores the selected expression.
func set_control(name: String, value: float) -> bool:
	var shape := _shape_name(name)
	if shape.is_empty() or not is_finite(value):
		return false
	_controls[shape] = clampf(value, 0.0, 1.0)
	return true


## An empty name clears all individual controls.
func clear_control(name: String = "") -> void:
	if name.is_empty():
		_controls.clear()
	else:
		_controls.erase(_shape_name(name))


## Observe resolved motor facts, never request motion. Context keys are
## balancing, traversal, hang_mode, swinging and flipping. Reactions stay
## current beneath a held manual choice, so Auto immediately returns to them.
func set_gameplay_state(state: ShCharacterSnapshot, delta: float, context: Dictionary = {}) -> void:
	if state == null:
		return
	if state.was_reset:
		_automatic_pose = "neutral"
		_manual_pose = ""
		_controls.clear()
		_reaction_pose = ""
		_reaction_remaining = 0.0
		_event_reaction_pose = ""
		_event_reaction_remaining = 0.0
		_had_gameplay_snapshot = false
		stop_visemes()
		_curiosity = 0.0
		_visual_weights.clear()
		_blink_elapsed = -1.0
		_reset_blink_timer()
		_set_effective_pose("neutral", POSES["neutral"])
		return
	_reaction_remaining = maxf(0.0, _reaction_remaining - maxf(delta, 0.0))
	var intentional_air := not str(context.get("hang_mode", "")).is_empty() \
			or bool(context.get("swinging", false)) or bool(context.get("flipping", false)) \
			or not str(context.get("traversal", "")).is_empty()
	if state.just_jumped:
		_reaction_pose = "excited"
		_reaction_remaining = 0.45
	elif state.grounded and _had_gameplay_snapshot and not _gameplay_was_grounded and not intentional_air:
		_reaction_pose = "happy"
		_reaction_remaining = 0.55
	var choice := "neutral"
	if not state.grounded and not intentional_air and state.vertical_speed < -4.0:
		choice = "scared"
	elif not state.grounded and not intentional_air and state.vertical_speed < -0.8:
		choice = "surprised"
	elif _reaction_remaining > 0.0:
		choice = _reaction_pose
	elif bool(context.get("balancing", false)) or not str(context.get("traversal", "")).is_empty() \
			or state.jump_anticipation > 0.0 or state.rolling or state.sliding:
		choice = "determined"
	elif intentional_air or (state.grounded and state.speed >= 3.2):
		choice = "happy"
	_automatic_pose = choice
	_had_gameplay_snapshot = true
	_gameplay_was_grounded = state.grounded
	_refresh_effective_pose()


## Play ordered {time, viseme, weight?, duration?} cues in seconds. Visemes are
## AA, EE, OO, FV, MBP or REST. The final cue defaults to 0.14 seconds. A supplied
## AudioStreamPlayer, AudioStreamPlayer2D or AudioStreamPlayer3D supplies the
## clock; the caller starts/pauses the audio. Without audio, advance_face owns it.
## Invalid cues or players are rejected without interrupting the current track.
func play_visemes(cues: Array, audio_player: Node = null) -> bool:
	if audio_player != null and (not audio_player.has_method("get_playback_position") \
			or not audio_player.has_method("is_playing")):
		return false
	var prepared: Array[Dictionary] = []
	var previous_time := -1.0
	for cue in cues:
		if not cue is Dictionary or not cue.has("time") or not cue.has("viseme"):
			return false
		var at := float(cue["time"])
		var viseme := str(cue["viseme"]).strip_edges().to_upper()
		var weight := float(cue.get("weight", 1.0))
		var duration := float(cue.get("duration", 0.14))
		if not is_finite(at) or not is_finite(weight) or not is_finite(duration) \
				or at < 0.0 or at <= previous_time or duration <= 0.0 \
				or (viseme not in VISEMES and viseme != "REST"):
			return false
		prepared.append({"time": at, "viseme": viseme, "weight": clampf(weight, 0.0, 1.0), "duration": duration})
		previous_time = at
	if prepared.is_empty():
		stop_visemes()
		return true
	_speech_cues = prepared
	_speech_time = 0.0
	var last: Dictionary = prepared.back()
	_speech_end = float(last.time) + float(last.duration)
	_speech_audio = audio_player
	_speech_audio_started = false
	return true


func stop_visemes() -> void:
	_speech_cues.clear()
	_speech_time = 0.0
	_speech_end = 0.0
	_speech_audio = null
	_speech_audio_started = false


func _process(delta: float) -> void:
	advance_face(delta)


## Exposed for deterministic playback and tests.
func advance_face(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	if _event_reaction_remaining > 0.0:
		_event_reaction_remaining = maxf(0.0, _event_reaction_remaining - dt)
		_refresh_effective_pose()
	var blend := 1.0 if transition_seconds <= 0.0 else 1.0 - exp(-dt / transition_seconds)
	_curiosity = lerpf(_curiosity, 1.0 if _pose_name == "curious" else 0.0, blend)
	for key in SHAPES:
		var v := lerpf(float(_current.get(key, 0.0)), float(_target.get(key, 0.0)), blend)
		_current[key] = clampf(v, 0.0, 1.0)
	var auto_weight := 0.0
	if automatic_blink and _pose_name != "blink":
		if _blink_elapsed < 0.0:
			_blink_wait -= dt
			if _blink_wait <= 0.0:
				_blink_elapsed = -_blink_wait
		else:
			_blink_elapsed += dt
		if _blink_elapsed >= 0.0:
			var progress := _blink_elapsed / maxf(blink_duration, 0.05)
			if progress >= 1.0:
				_blink_elapsed = -1.0
				_reset_blink_timer()
			else:
				auto_weight = sin(PI * progress)
	elif not automatic_blink:
		_blink_elapsed = -1.0
	var speech := _advance_speech(dt)
	_apply_weights(auto_weight, speech)


func _canonical_name(name: String) -> String:
	return name.strip_edges().to_lower().replace("_", "").replace(" ", "")


func _shape_name(name: String) -> String:
	var key := _canonical_name(name)
	for shape in SHAPES:
		if _canonical_name(shape) == key:
			return shape
	return ""


func _set_effective_pose(name: String, pose: Dictionary) -> void:
	if _pose_name == name and _target == pose:
		return
	_pose_name = name
	_target = pose.duplicate()


func _refresh_effective_pose() -> void:
	if not _manual_pose.is_empty():
		if POSES.has(_manual_pose):
			_set_effective_pose(_manual_pose, POSES[_manual_pose])
		else:
			_set_effective_pose(_manual_pose, {_shape_name(_manual_pose): 1.0})
	elif _event_reaction_remaining > 0.0:
		_set_effective_pose(_event_reaction_pose, POSES[_event_reaction_pose])
	else:
		_set_effective_pose(_automatic_pose, POSES[_automatic_pose])


func _reset_blink_timer() -> void:
	var minimum := maxf(0.2, blink_interval_min)
	_blink_wait = _rng.randf_range(minimum, maxf(minimum, blink_interval_max))


func _advance_speech(delta: float) -> Dictionary:
	if _speech_cues.is_empty():
		return {}
	if _speech_audio != null:
		if not is_instance_valid(_speech_audio):
			stop_visemes()
			return {}
		var paused := bool(_speech_audio.get("stream_paused"))
		var playing := bool(_speech_audio.call("is_playing"))
		if playing or paused:
			_speech_audio_started = true
			if not paused:
				_speech_time = maxf(0.0, float(_speech_audio.call("get_playback_position")))
		elif _speech_audio_started:
			stop_visemes()
			return {}
		else:
			# Wait for the caller to start the supplied stream.
			return {"active": true, "weights": {}}
	else:
		_speech_time += delta
	if _speech_time >= _speech_end:
		stop_visemes()
		return {}
	var index := -1
	for i in _speech_cues.size():
		if float(_speech_cues[i].time) > _speech_time:
			break
		index = i
	var weights: Dictionary = {}
	if index >= 0:
		var current: Dictionary = _speech_cues[index]
		var mix := 0.0
		if index + 1 < _speech_cues.size():
			var next: Dictionary = _speech_cues[index + 1]
			var end := float(next.time)
			var start := maxf(float(current.time), end - viseme_transition_seconds)
			if end > start and _speech_time >= start:
				mix = smoothstep(start, end, _speech_time)
			if next.viseme != "REST" and mix > 0.0:
				weights[next.viseme] = float(next.weight) * mix
		if current.viseme != "REST":
			weights[current.viseme] = float(weights.get(current.viseme, 0.0)) + float(current.weight) * (1.0 - mix)
	return {"active": true, "weights": weights}


func _apply_weights(auto_blink: float, speech: Dictionary) -> void:
	var raw: Dictionary = _current.duplicate()
	if bool(speech.get("active", false)):
		var mouth: Dictionary = speech.get("weights", {})
		for key in VISEMES:
			raw[key] = float(mouth.get(key, 0.0))
	for key in _controls:
		raw[key] = _controls[key]
	var shared_blink := maxf(float(raw.get("Blink", 0.0)), auto_blink)
	var left_blink := float(raw.get("BlinkL", 0.0))
	var right_blink := float(raw.get("BlinkR", 0.0))
	for binding in _bindings:
		var instance: MeshInstance3D = binding["mesh"]
		if not is_instance_valid(instance) or instance.mesh == null:
			continue
		var indices: Dictionary = binding["indices"]
		var independent := indices.has("BlinkL") and indices.has("BlinkR")
		var is_eyes := str(instance.name) == "ExpressionEyes"
		var is_mouth := str(instance.name) == "ExpressionMouth"
		var eye_closure := maxf(shared_blink, maxf(left_blink, right_blink))
		for key in indices:
			var value := float(raw.get(key, 0.0))
			if key == "Blink":
				value = shared_blink if independent else maxf(shared_blink, maxf(left_blink, right_blink))
			elif key == "BlinkL":
				value = maxf(shared_blink, left_blink) - (shared_blink if indices.has("Blink") else 0.0)
			elif key == "BlinkR":
				value = maxf(shared_blink, right_blink) - (shared_blink if indices.has("Blink") else 0.0)
			if is_mouth and bool(speech.get("active", false)) and key not in VISEMES:
				# Mouth shapes replace the mouth portion of the emotion; otherwise
				# both deformations can push the small patch into the face.
				value = 0.0
			elif is_eyes and key in EYE_EXPRESSIONS:
				# Shared emotional eye targets also move the lids. Fade them as
				# either lid closes so a blink or wink cannot over-close the mesh.
				value *= 1.0 - eye_closure
			# The imported targets represent independent deformations. Dividing all
			# weights by their sum would suppress blinks, brows and speech together.
			instance.set_blend_shape_value(int(indices[key]), clampf(value, 0.0, 1.0))

	# Additional skin and hair deformation follows the same effective controls.
	# Speech retains sole ownership of the mouth while its track is active.
	if _visual_details_enabled:
		var curiosity := float(_visual_weights.get("curiosity", _curiosity))
		var delight := float(_visual_weights.get("delight", raw.get("Happy", 0.0)))
		var surprise := float(_visual_weights.get("surprise", raw.get("Surprise", 0.0)))
		_details.apply(curiosity, delight, surprise, bool(speech.get("active", false)))
