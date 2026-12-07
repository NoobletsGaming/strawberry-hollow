class_name GroveCastActor
extends Node3D

## Wraps an exported CAST01-CAST06 skeletal GLB with typed clip playback,
## safe movement + timeout snap, and ground contact alignment.

const RUNTIME_LIB: StringName = &"grove_cast_runtime"

@export var actor_slug := ""
@export var model_path := ""

var _visual: Node3D
var _animation_player: AnimationPlayer
var _skeleton: Skeleton3D
var _current_clip: StringName = &""
var _clip_lookup: Dictionary[String, StringName] = {}

var _moving := false
var _move_target := Vector3.ZERO
var _move_speed := 1.2
var _move_timeout := 8.0
var _move_elapsed := 0.0
var _move_arrival_clip: StringName = &"Idle"
var _move_face_after := Vector3.INF


func setup(slug: String, glb_path: String, initial_clip: StringName = &"Idle") -> bool:
	actor_slug = slug
	model_path = glb_path
	var ps := load(glb_path) as PackedScene
	if ps == null:
		push_error("GroveCastActor: missing GLB at %s" % glb_path)
		return false
	_visual = ps.instantiate() as Node3D
	if _visual == null:
		return false
	_visual.name = "Visual"
	add_child(_visual)

	_animation_player = _find_animation_player(_visual)
	_skeleton = _find_skeleton(_visual)
	_build_runtime_library()
	play_clip(initial_clip, true)
	return true


func _build_runtime_library() -> void:
	if _animation_player == null:
		return
	var runtime_lib := AnimationLibrary.new()
	for lib_name: StringName in _animation_player.get_animation_library_list():
		var lib := _animation_player.get_animation_library(lib_name)
		if lib == null:
			continue
		for raw_name: StringName in lib.get_animation_list():
			var src := lib.get_animation(raw_name)
			if src == null:
				continue
			var clean := String(raw_name).get_file().split("/")[-1]
			var dup := src.duplicate(true) as Animation
			if not runtime_lib.has_animation(StringName(clean)):
				runtime_lib.add_animation(StringName(clean), dup)
				_clip_lookup[clean.to_lower()] = StringName("%s/%s" % [RUNTIME_LIB, clean])
	if _animation_player.has_animation_library(RUNTIME_LIB):
		_animation_player.remove_animation_library(RUNTIME_LIB)
	_animation_player.add_animation_library(RUNTIME_LIB, runtime_lib)


func play_clip(clip_name: StringName, loop: bool = true) -> StringName:
	if _animation_player == null:
		return &""
	var key := String(clip_name).to_lower()
	var full_name: StringName = _clip_lookup.get(key, &"")
	if full_name.is_empty():
		# Fallback cleanly to Idle/Hover if clip not in lookup
		full_name = _clip_lookup.get("idle", _clip_lookup.get("hover", &""))
	if full_name.is_empty():
		return &""
	var short_name := StringName(String(full_name).split("/")[-1])
	var runtime_lib := _animation_player.get_animation_library(RUNTIME_LIB)
	if runtime_lib != null and runtime_lib.has_animation(short_name):
		var anim := runtime_lib.get_animation(short_name)
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	_animation_player.play(full_name, 0.14)
	_current_clip = short_name
	return _current_clip


func move_to(target_pos: Vector3, speed: float = 1.2, walk_clip: StringName = &"Walk",
		arrival_clip: StringName = &"Idle", timeout_s: float = 8.0,
		face_after: Vector3 = Vector3.INF) -> void:
	_move_target = target_pos
	_move_speed = maxf(0.2, speed)
	_move_arrival_clip = arrival_clip
	_move_timeout = maxf(0.5, timeout_s)
	_move_elapsed = 0.0
	_move_face_after = face_after
	_moving = true
	play_clip(walk_clip, true)


func snap_to_station(station_pos: Vector3, yaw: float, clip_name: StringName = &"Idle", loop: bool = true) -> void:
	_moving = false
	global_position = station_pos
	rotation.y = yaw
	play_clip(clip_name, loop)


func face_toward(world_pos: Vector3, turn_rate: float = 8.0, delta: float = 1.0) -> void:
	var dir := world_pos - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0004:
		return
	var target_yaw := atan2(dir.x, dir.z)
	if delta >= 0.99:
		rotation.y = target_yaw
	else:
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * turn_rate, 0.0, 1.0))


func _process(delta: float) -> void:
	if not _moving:
		return
	_move_elapsed += delta
	var to_target := _move_target - global_position
	var flat := Vector3(to_target.x, 0.0, to_target.z)
	var dist := flat.length()
	var step := _move_speed * delta
	if dist <= maxf(0.05, step) or _move_elapsed >= _move_timeout:
		global_position = _move_target
		_moving = false
		if _move_face_after.is_finite():
			face_toward(_move_face_after, 8.0, 1.0)
		play_clip(_move_arrival_clip, true)
		return
	face_toward(_move_target, 10.0, delta)
	var next_pos := global_position + to_target.normalized() * step
	global_position = next_pos


func is_moving() -> bool:
	return _moving


func get_current_clip() -> StringName:
	return _current_clip


func get_animation_player() -> AnimationPlayer:
	return _animation_player


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_clip_names() -> PackedStringArray:
	var out := PackedStringArray()
	var runtime_lib := _animation_player.get_animation_library(RUNTIME_LIB) if _animation_player != null else null
	if runtime_lib != null:
		for raw_name: StringName in runtime_lib.get_animation_list():
			out.append(String(raw_name))
	return out


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
