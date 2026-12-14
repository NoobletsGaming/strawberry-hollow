class_name ChibiAnimationPresenter
extends Node

## Turns resolved character motion into a small, presentation-only animation graph.
## Physics remains owned by ShCharacter3D; no clip moves the body root.

const CHARACTER_LIBRARY_NAME: StringName = &"chibi"
const WALK_SPEED := 1.8
const JOG_SPEED := 4.8
const WALK_CLIP_PLAYBACK_RATE := 0.375
const AIRBORNE_SPEED_EPSILON := 0.02
const LAND_BLEND_OUT_SECONDS := 0.46
const BLEND_TIME := 0.12
const REQUIRED_CLIP_NAMES: Array[StringName] = [
	&"Idle", &"Walk_Fwd", &"Jog_Fwd", &"Jump_Start", &"Jump", &"Jump_Land",
	&"Slide", &"LandRoll",
]
const MODEL_CLIPS: Dictionary = {
	&"Idle": &"Anim_Chibi_Idle",
	&"Walk_Fwd": &"Anim_Chibi_Run",
	&"Jog_Fwd": &"Anim_Chibi_Run",
	&"Jump_Start": &"Anim_Chibi_JumpStart",
	&"Jump": &"Anim_Chibi_FallLoop",
	&"Jump_Land": &"Anim_Chibi_LandSoft",
	&"Slide": &"Anim_Chibi_Slide",
	&"LandRoll": &"Anim_Chibi_LandRoll",
}
const LOOPING_CLIPS: Array[StringName] = [
	&"Idle", &"Walk_Fwd", &"Jog_Fwd", &"Jump", &"Slide",
]

@onready var character: ShCharacter3D = get_parent() as ShCharacter3D
@onready var animation_tree: AnimationTree = get_node("../AnimationTree") as AnimationTree
@onready var model: Node3D = get_node("../VisualPivot/ChibiModel") as Node3D

## Optional clips keyed by the stable local names listed in REQUIRED_CLIP_NAMES.
## Overrides keep their authored timing; only the built-in walk copy is retimed.
@export var clip_overrides: Dictionary[StringName, Animation] = {}

var animation_player: AnimationPlayer
var local_animation_library: AnimationLibrary
var _playback: AnimationNodeStateMachinePlayback
var _has_snapshot := false
var _was_grounded := false
var _resolved_speed := 0.0
var _land_elapsed := 0.0
var _requested_state: StringName = &"Locomotion"


func _ready() -> void:
	if character == null or animation_tree == null or model == null:
		push_error("ChibiAnimationPresenter requires a ShCharacter3D, AnimationTree, and ChibiModel.")
		return
	animation_player = _find_animation_player(model)
	if animation_player == null:
		push_error("ChibiAnimationPresenter could not find Chibi's AnimationPlayer.")
		return
	if animation_player.root_node != NodePath(".."):
		push_error("Chibi's AnimationPlayer root must remain the imported model root (..).")
		return
	if not _mount_character_animations():
		return
	animation_tree.anim_player = animation_tree.get_path_to(animation_player)
	animation_tree.tree_root = _build_animation_graph()
	animation_tree.process_priority = 10
	animation_tree.active = true
	_playback = animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _playback == null:
		push_error("ChibiAnimationPresenter could not access AnimationTree playback.")
		return
	_playback.start(&"Locomotion", true)
	character.motion_updated.connect(_on_motion_updated)


func _process(delta: float) -> void:
	if _current_state() != &"Land":
		_land_elapsed = 0.0
		return
	if _resolved_speed > AIRBORNE_SPEED_EPSILON:
		_request_state(&"Locomotion")
		return
	_land_elapsed += delta
	if _land_elapsed >= LAND_BLEND_OUT_SECONDS:
		_request_state(&"Locomotion")


func _on_motion_updated(state: ShCharacterSnapshot) -> void:
	if state.was_reset:
		_resolved_speed = 0.0
		_land_elapsed = 0.0
		_has_snapshot = false
		_was_grounded = false
		_requested_state = &"Locomotion"
		animation_tree.set("parameters/Locomotion/blend_position", 0.0)
		_playback.start(&"Locomotion", true)
		return

	_resolved_speed = clampf(state.speed, 0.0, JOG_SPEED)
	animation_tree.set("parameters/Locomotion/blend_position", _resolved_speed)
	if not _has_snapshot:
		_has_snapshot = true
		_was_grounded = state.grounded
		if state.rolling:
			_request_state(&"LandRoll")
		elif state.sliding:
			_request_state(&"Slide")
		elif not state.grounded:
			_request_state(&"JumpStart" if state.vertical_speed > AIRBORNE_SPEED_EPSILON else &"Fall")
		return

	var was_grounded := _was_grounded
	var current_state := _current_state()
	var desired_state: StringName = &""
	if state.rolling:
		desired_state = &"LandRoll"
	elif state.sliding:
		desired_state = &"Slide"
	elif not state.grounded:
		if was_grounded:
			desired_state = &"JumpStart" if state.vertical_speed > AIRBORNE_SPEED_EPSILON else &"Fall"
		elif current_state == &"JumpStart" and state.vertical_speed <= 0.0:
			desired_state = &"Fall"
		elif current_state not in [&"JumpStart", &"Fall"]:
			desired_state = &"Fall"
	elif not was_grounded:
		desired_state = &"Land"
	elif current_state == &"Land" and _resolved_speed <= AIRBORNE_SPEED_EPSILON:
		desired_state = &"Land"
	else:
		desired_state = &"Locomotion"

	if not desired_state.is_empty():
		if desired_state == &"Land" and current_state != &"Land":
			_land_elapsed = 0.0
		_request_state(desired_state)
	_was_grounded = state.grounded


func _mount_character_animations() -> bool:
	local_animation_library = AnimationLibrary.new()
	for local_name in REQUIRED_CLIP_NAMES:
		var source_clip: Animation
		var is_override := clip_overrides.has(local_name)
		if is_override:
			source_clip = clip_overrides[local_name]
			if source_clip == null:
				push_error("Chibi's clip override for %s is empty." % local_name)
				return false
		else:
			var source_name: StringName = MODEL_CLIPS[local_name]
			if not animation_player.has_animation(source_name):
				push_error("Chibi's model is missing embedded clip %s for %s." % [source_name, local_name])
				return false
			source_clip = animation_player.get_animation(source_name)
		if not _copy_animation(
			local_name,
			source_clip,
			local_name == &"Walk_Fwd" and not is_override
		):
			return false
	if animation_player.has_animation_library(CHARACTER_LIBRARY_NAME):
		animation_player.remove_animation_library(CHARACTER_LIBRARY_NAME)
	var library_error := animation_player.add_animation_library(
		CHARACTER_LIBRARY_NAME,
		local_animation_library
	)
	if library_error != OK:
		push_error("Chibi could not mount local animation clips (error %d)." % library_error)
		return false
	return true


func _copy_animation(
	local_name: StringName,
	source_clip: Animation,
	retime_as_walk := false
) -> bool:
	if source_clip == null:
		push_error("Chibi could not find source animation for %s." % local_name)
		return false
	var clip := source_clip.duplicate(true) as Animation
	if clip == null:
		push_error("Chibi could not make a local copy of %s." % local_name)
		return false
	_strip_root_bone_tracks(clip)
	if retime_as_walk:
		_retime_clip(clip, WALK_CLIP_PLAYBACK_RATE)
	clip.loop_mode = (
		Animation.LOOP_LINEAR if local_name in LOOPING_CLIPS else Animation.LOOP_NONE
	)
	var result := local_animation_library.add_animation(local_name, clip)
	if result != OK:
		push_error("Chibi could not register local clip %s (error %d)." % [local_name, result])
		return false
	return true


func _retime_clip(clip: Animation, playback_rate: float) -> void:
	if playback_rate <= 0.0:
		push_error("Chibi animation playback rate must be greater than zero.")
		return
	var time_scale := 1.0 / playback_rate
	for track_index in range(clip.get_track_count()):
		for key_index in range(clip.track_get_key_count(track_index) - 1, -1, -1):
			clip.track_set_key_time(
				track_index,
				key_index,
				clip.track_get_key_time(track_index, key_index) * time_scale
			)
	clip.length *= time_scale


func _strip_root_bone_tracks(clip: Animation) -> void:
	for track_index in range(clip.get_track_count() - 1, -1, -1):
		var path := clip.track_get_path(track_index)
		if path.get_name_count() < 2 or path.get_subname_count() == 0:
			continue
		var parent_name := path.get_name(path.get_name_count() - 1)
		if parent_name == "Skeleton3D" and path.get_subname(0) == "root":
			clip.remove_track(track_index)


func _request_state(state_name: StringName) -> void:
	if _playback == null or _current_state() == state_name:
		return
	_playback.travel(state_name)
	_requested_state = state_name


func _current_state() -> StringName:
	if _playback == null:
		return _requested_state
	var current := _playback.get_current_node()
	return current if not current.is_empty() else _requested_state


func _build_animation_graph() -> AnimationNodeStateMachine:
	var graph := AnimationNodeStateMachine.new()
	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.min_space = 0.0
	locomotion.max_space = JOG_SPEED
	locomotion.snap = 0.05
	locomotion.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	locomotion.add_blend_point(_animation(&"chibi/Idle"), 0.0, -1, &"Idle")
	locomotion.add_blend_point(_animation(&"chibi/Walk_Fwd"), WALK_SPEED, -1, &"Walk")
	locomotion.add_blend_point(_animation(&"chibi/Jog_Fwd"), JOG_SPEED, -1, &"Jog")
	graph.add_node(&"Locomotion", locomotion, Vector2(0.0, 0.0))
	graph.add_node(&"JumpStart", _animation(&"chibi/Jump_Start"), Vector2(240.0, -180.0))
	graph.add_node(&"Fall", _animation(&"chibi/Jump"), Vector2(480.0, -60.0))
	graph.add_node(&"Land", _animation(&"chibi/Jump_Land"), Vector2(720.0, 60.0))
	graph.add_node(&"Slide", _animation(&"chibi/Slide"), Vector2(240.0, 180.0))
	graph.add_node(&"LandRoll", _animation(&"chibi/LandRoll"), Vector2(480.0, 180.0))
	_add_transition(graph, &"Locomotion", &"JumpStart")
	_add_transition(graph, &"Locomotion", &"Fall")
	_add_transition(graph, &"Locomotion", &"Slide")
	_add_transition(graph, &"Locomotion", &"LandRoll")
	_add_transition(graph, &"JumpStart", &"Fall")
	_add_transition(graph, &"JumpStart", &"Land")
	_add_transition(graph, &"JumpStart", &"Locomotion")
	_add_transition(graph, &"JumpStart", &"LandRoll")
	_add_transition(graph, &"Fall", &"Land")
	_add_transition(graph, &"Fall", &"Locomotion")
	_add_transition(graph, &"Fall", &"LandRoll")
	_add_transition(graph, &"Land", &"Locomotion")
	_add_transition(graph, &"Land", &"JumpStart")
	_add_transition(graph, &"Land", &"Fall")
	_add_transition(graph, &"Land", &"Slide")
	_add_transition(graph, &"Land", &"LandRoll")
	_add_transition(graph, &"Slide", &"Locomotion")
	_add_transition(graph, &"Slide", &"JumpStart")
	_add_transition(graph, &"Slide", &"Fall")
	_add_transition(graph, &"Slide", &"LandRoll")
	_add_transition(graph, &"LandRoll", &"Locomotion")
	_add_transition(graph, &"LandRoll", &"Slide")
	_add_transition(graph, &"LandRoll", &"JumpStart")
	_add_transition(graph, &"LandRoll", &"Fall")
	return graph


func _animation(animation_name: StringName) -> AnimationNodeAnimation:
	var animation_node := AnimationNodeAnimation.new()
	animation_node.animation = animation_name
	return animation_node


func _add_transition(
	graph: AnimationNodeStateMachine,
	from: StringName,
	to: StringName
) -> void:
	var transition := AnimationNodeStateMachineTransition.new()
	transition.xfade_time = BLEND_TIME
	transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	graph.add_transition(from, to, transition)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null
