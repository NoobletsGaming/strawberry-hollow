extends Node

## Captures physics-tick movement and animation telemetry for gym_replay.gd.

var runner: ParkourController
var frames_dir := ""

var _case_name := ""
var _capture_frames := false
var _last_tick := -1
var _last_frame_tick := -1
var _case_start_tick := -1
var _ticks: Array[Dictionary] = []
var _cases: Array[Dictionary] = []
var _foot_events: Array[Dictionary] = []
var _frame_queue: Array[Dictionary] = []
var _frame_capture_active := false
var _frame_errors: Array[String] = []
var _frames_saved := 0


func _ready() -> void:
	process_priority = 100
	set_physics_process(true)


func begin_case(name: String, capture_frames: bool = false) -> void:
	end_case()
	_case_name = name
	_capture_frames = capture_frames and not frames_dir.is_empty()
	_ticks.clear()
	_foot_events.clear()
	_last_tick = -1
	_last_frame_tick = -1
	_case_start_tick = Engine.get_physics_frames()


func end_case() -> void:
	if _case_name.is_empty():
		return
	var transitions: Array[Dictionary] = []
	var clip_ranges: Dictionary = {}
	var previous_key := ""
	for row: Dictionary in _ticks:
		var key := "%s|%s|%s" % [row.state, row.animation, row.clip]
		if transitions.is_empty() or key != previous_key:
			transitions.append({
			"tick": row.relative_tick,
				"state": row.state,
				"animation": row.animation,
				"clip": row.clip,
			})
		previous_key = key
		if not str(row.clip).is_empty():
			var clip: String = row.clip
			if not clip_ranges.has(clip):
				clip_ranges[clip] = {
					"first_tick": row.relative_tick,
					"last_tick": row.relative_tick,
					"first_phase": row.clip_phase,
					"last_phase": row.clip_phase,
					"min_phase": row.clip_phase,
					"max_phase": row.clip_phase,
					"length_seconds": row.clip_length,
					"samples": 0,
				}
			var span: Dictionary = clip_ranges[clip]
			span.last_tick = row.relative_tick
			span.last_phase = row.clip_phase
			span.min_phase = minf(float(span.min_phase), float(row.clip_phase))
			span.max_phase = maxf(float(span.max_phase), float(row.clip_phase))
			if float(span.length_seconds) <= 0.0 and float(row.clip_length) > 0.0:
				span.length_seconds = row.clip_length
			span.samples = int(span.samples) + 1
		var contact_key := str(row.contact_phase)
		if row.contact_active:
			contact_key += ":%s>%s" % [row.contact_source, row.contact_destination]
		if row.contact_active and (transitions.is_empty() or str(transitions.back().get("contact", "")) != contact_key):
			row["contact_transition"] = contact_key
	var case_result := {
		"name": _case_name,
		"physics_ticks": _ticks.size(),
		"seconds_at_60_hz": _rounded(float(_ticks.size()) / 60.0, 0.001),
		"state_animation_sequence": transitions,
		"clip_ranges": clip_ranges,
		"foot_contacts": _foot_events.duplicate(true),
		"ticks": _ticks.duplicate(true),
	}
	if not _ticks.is_empty():
		case_result["start"] = _ticks.front()
		case_result["end"] = _ticks.back()
	_cases.append(case_result)
	_case_name = ""
	_capture_frames = false


func record_foot_contact(foot: StringName) -> void:
	if _case_name.is_empty():
		return
	_foot_events.append({
		"tick": Engine.get_physics_frames() - _case_start_tick,
		"foot": str(foot),
	})


func _physics_process(_delta: float) -> void:
	if _case_name.is_empty() or runner == null or not is_instance_valid(runner):
		return
	var physics_tick := Engine.get_physics_frames()
	if physics_tick == _last_tick:
		return
	_last_tick = physics_tick
	var row := _snapshot(physics_tick)
	_ticks.append(row)
	if _capture_frames and physics_tick % 2 == 0 and physics_tick != _last_frame_tick:
		_last_frame_tick = physics_tick
		_frame_queue.append({"tick": physics_tick, "case": _case_name})
		if not _frame_capture_active:
			_frame_capture_active = true
			_capture_next_frame()


func _snapshot(physics_tick: int) -> Dictionary:
	var animation_label := runner.current_anim_label
	var anim := runner.anim_ctrl
	var clip_name := str(anim.STATE_TO_ANIM.get(animation_label, "")) if anim != null else ""
	var clip_phase := -1.0
	var clip_length := 0.0
	var animation_node := ""
	if anim != null and anim.anim_tree != null:
		var playback := anim.anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
		if playback != null:
			animation_node = str(playback.get_current_node())
		if not clip_name.is_empty():
			var clip_path := "parameters/%s/Clip/" % animation_label
			clip_length = float(anim.anim_tree.get(clip_path + "current_length"))
			var clip_position := float(anim.anim_tree.get(clip_path + "current_position"))
			if clip_length > 0.0:
				clip_phase = _rounded(clip_position / clip_length, 0.001)
	var contact := runner.get_contact_snapshot()
	var active_water := runner.get_active_water()
	var planted := [false, false]
	if runner.pose_mod != null:
		planted[0] = runner.pose_mod.is_ground_foot_planted(0)
		planted[1] = runner.pose_mod.is_ground_foot_planted(1)
	return {
		"tick": physics_tick,
		"relative_tick": _ticks.size(),
		"state": runner.current_state,
		"animation": animation_label,
		"animation_tree_node": animation_node,
		"clip": clip_name,
		"clip_phase": clip_phase,
		"clip_length": _rounded(clip_length, 0.001),
		"position": _vector3(runner.global_position),
		"velocity": _vector3(runner.velocity),
		"resolved_planar_speed": _rounded(runner.resolved_planar_speed, 0.001),
		"on_floor": runner.is_on_floor(),
		"active_water": active_water.name if is_instance_valid(active_water) else "",
		"wind_velocity": _vector3(runner.wind_velocity),
		"wind_brace_weight": _rounded(runner.wind_brace_weight, 0.001),
		"wind_recoil_weight": _rounded(runner.wind_recoil_weight, 0.001),
		"feet_planted": planted,
		"contact_active": contact.active,
		"contact_phase": str(contact.phase),
		"contact_progress": _rounded(contact.progress, 0.001),
		"contact_committed": contact.committed,
		"contact_source": contact.source_support.name if is_instance_valid(contact.source_support) else "",
		"contact_destination": contact.destination_support.name if is_instance_valid(contact.destination_support) else "",
		"contact_anchor": _vector3(contact.destination_world_anchor),
	}


func _capture_next_frame() -> void:
	if _frame_queue.is_empty():
		_frame_capture_active = false
		return
	var queued: Dictionary = _frame_queue.pop_front()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var label := str(queued.case)
	var path := frames_dir.path_join("%s-%06d.jpg" % [label, int(queued.tick)])
	var error := image.save_jpg(path, 0.88)
	if error != OK:
		_frame_errors.append("%s (%s)" % [path, error_string(error)])
	else:
		_frames_saved += 1
	_capture_next_frame()


func finish_capture_queue() -> void:
	while _frame_capture_active or not _frame_queue.is_empty():
		await get_tree().process_frame


func get_report_cases() -> Array[Dictionary]:
	end_case()
	return _cases.duplicate(true)


func get_frame_summary() -> Dictionary:
	return {
		"directory": frames_dir,
		"frames_saved": _frames_saved,
		"errors": _frame_errors.duplicate(),
		"capture_interval_physics_ticks": 2,
		"source_physics_hz": 60,
	}


func _vector3(value: Vector3) -> Array[float]:
	return [
		_rounded(value.x, 0.001),
		_rounded(value.y, 0.001),
		_rounded(value.z, 0.001),
	]


func _rounded(value: float, step: float) -> float:
	return snappedf(value, step)
