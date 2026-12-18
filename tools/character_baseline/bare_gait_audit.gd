extends SceneTree
## Raw source clip audit. Start through tools/launch.gd with --out=/absolute/path.

const PRESENTER := preload("res://features/character/chibi_animation_presenter.gd")
const SkinClearance := preload("res://tools/character_baseline/bare_skin_clearance.gd")
const MODEL := preload("res://assets/characters/chibi_runner.glb")
const UAL := preload("res://assets/characters/animations/chibi_ual_library.tres")
const SAMPLES := 120
const DIRECTIONS := ["Fwd", "Back", "Left", "Right", "FL", "FR", "BL", "BR"]
const VECTORS := [Vector2(0, 1), Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0),
	Vector2(-0.70710678, 0.70710678), Vector2(0.70710678, 0.70710678),
	Vector2(-0.70710678, -0.70710678), Vector2(0.70710678, -0.70710678)]
const SPEEDS := {"Walk": 1.8, "Jog": 3.2, "Run": 4.8}
const SIDES := ["l", "r"]

var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var out_path := ""
var profile: ShPoseRigProfile
var skin_probe: SkinClearance

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
	call_deferred("_run")

func _run() -> void:
	if not out_path.is_absolute_path():
		printerr("Expected --out=/absolute/path.json")
		quit(2)
		return
	model = MODEL.instantiate() as Node3D
	root.add_child(model)
	skeleton = model.get_node("Armature/Skeleton3D") as Skeleton3D
	player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skeleton == null or player == null:
		printerr("Missing skeleton or animation player")
		quit(2)
		return
	profile = ChibiPosePreset.build_rig_profile(skeleton)
	skin_probe = SkinClearance.new()
	skin_probe.bind(skeleton)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var lib := AnimationLibrary.new()
	player.add_animation_library(&"audit", lib)
	var clips: Array = []
	for gait: String in SPEEDS:
		for i in DIRECTIONS.size():
			var name: String = gait + "_" + DIRECTIONS[i]
			var clip: Animation
			var source := ""
			if PRESENTER.PRACTICE_CLIPS.has(StringName(name)):
				source = String(PRESENTER.PRACTICE_CLIPS[StringName(name)])
				clip = load(source) as Animation
			elif PRESENTER.UAL_CLIPS.has(StringName(name)):
				var key: StringName = PRESENTER.UAL_CLIPS[StringName(name)]
				source = "UAL:" + String(key)
				if UAL.has_animation(key):
					clip = UAL.get_animation(key)
			if clip != null:
				clips.append(_measure(name, clip, source, float(SPEEDS[gait]), VECTORS[i], lib))
			else:
				clips.append({"name": name, "missing": true})
	for name: String in ["Pivot_Left", "Pivot_Right"]:
		var key: StringName = PRESENTER.UAL_CLIPS[StringName(name)]
		clips.append(_measure(name, UAL.get_animation(key), "UAL:" + String(key), 0.0, Vector2.ZERO, lib))
	# Exercise the presenter's existing preparation on copies for comparison.
	var presenter := PRESENTER.new()
	presenter.local_animation_library = AnimationLibrary.new()
	presenter.local_animation_library.add_animation(&"Walk_Fwd", load(String(PRESENTER.PRACTICE_CLIPS[&"Walk_Fwd"])) as Animation)
	presenter._clip_sources[&"Walk_Fwd"] = &"practice"
	presenter._clip_contact_phase[&"Jog_Fwd"] = PRESENTER.CONTACT_PHASE[&"Jog_Fwd"]
	var prepared := UAL.get_animation(&"Jog_Fwd").duplicate(true) as Animation
	presenter._lift_ual_pelvis(prepared)
	presenter._fit_jog_arms(prepared, &"Jog_Fwd")
	var prepared_jog := _measure("Jog_Fwd", prepared, "prepared:UAL:Jog_Fwd", 3.2, Vector2(0, 1), lib)
	presenter.free()
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write ", out_path)
		quit(2)
		return
	file.store_string(JSON.stringify({"metadata": {
		"godot": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(),
		"samples_per_clip": SAMPLES, "space": "skeleton local, raw source, metres",
		"stance_estimate": "Rig sole contact within 4cm of that foot's clip minimum and foot moving opposite travel relative to pelvis; diagnostic, not authored contact",
		"sole": "ChibiPosePreset rig profile contact offset transformed by the raw posed foot bone, world Y in metres with model at origin",
		"arm_proxy": "minimum distance of elbow/hand joint to pelvis-to-neck segment; joint distance, not mesh clearance",
		"skin_proxy": "Forward clips only. Minimum unsigned separation between sampled skinned forearm/hand and torso vertices. Sparse samples can miss contact and cannot establish penetration.",
		"cadence": "cycles/s = requested speed / presenter cycle distance; steps/s = twice cycles/s",
		"note": "Source clips are raw before pelvis lift, arm fitting, IK, or blending. Prepared jog uses the presenter's existing pelvis lift and arm fitting. Turn clips are non-cyclic; no travel cadence."
	}, "clips": clips, "prepared_jog": prepared_jog}, "\t"))
	print("Bare gait audit: ", clips.size(), " clips -> ", out_path)
	model.queue_free()
	player = null
	skeleton = null
	model = null
	await process_frame
	quit()

func _point(bone: String) -> Vector3:
	var idx := skeleton.find_bone(bone)
	if idx < 0:
		return Vector3(INF, INF, INF)
	return skeleton.get_bone_global_pose(idx).origin

func _segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _measure(name: String, clip: Animation, source: String, speed: float, direction: Vector2, lib: AnimationLibrary) -> Dictionary:
	if clip == null or clip.length <= 0:
		return {"name": name, "missing": true}
	if lib.has_animation(&"sample"):
		lib.remove_animation(&"sample")
	lib.add_animation(&"sample", clip)
	player.play(&"audit/sample")
	var feet: Dictionary = {"l": [], "r": []}
	var arm_min := {"l": INF, "r": INF}
	var skin_min := {"l": INF, "r": INF}
	var sample_skin := name in ["Walk_Fwd", "Jog_Fwd", "Run_Fwd"]
	var pelvis_heights: Array[float] = []
	var pelvis_positions: Array[Vector3] = []
	var pelvis_yaws: Array[float] = []
	var skeleton_yaws: Array[float] = []
	for i in SAMPLES:
		skeleton.reset_bone_poses()
		player.seek(float(i) / SAMPLES * clip.length, true)
		skeleton.force_update_all_bone_transforms()
		var pelvis := _point("pelvis")
		var neck := _point("neck_01")
		if not pelvis.is_finite() or not neck.is_finite():
			printerr("Missing pelvis or neck")
			quit(2)
			return {}
		if sample_skin:
			var clearance := skin_probe.measure()
			for side: String in SIDES:
				if clearance[side] != null:
					skin_min[side] = minf(float(skin_min[side]), float(clearance[side]))
		pelvis_heights.append(pelvis.y)
		pelvis_positions.append(pelvis)
		var pelvis_index := skeleton.find_bone("pelvis")
		var pelvis_basis := skeleton.get_bone_global_pose(pelvis_index).basis
		pelvis_yaws.append(atan2(pelvis_basis.z.x, pelvis_basis.z.z))
		skeleton_yaws.append(atan2(skeleton.global_basis.z.x, skeleton.global_basis.z.z))
		for side: String in SIDES:
			var foot := _point("foot_" + side)
			var ball := _point("ball_" + side)
			var elbow := _point("lowerarm_" + side)
			var hand := _point("hand_" + side)
			if not foot.is_finite() or not ball.is_finite() or not elbow.is_finite() or not hand.is_finite():
				printerr("Missing limb bones")
				quit(2)
				return {}
			var slot: StringName = ShSupportTarget.SLOT_LEFT_FOOT if side == "l" else ShSupportTarget.SLOT_RIGHT_FOOT
			var bone_index := skeleton.find_bone("foot_" + side)
			var sole := skeleton.global_transform * (skeleton.get_bone_global_pose(bone_index) * profile.contact_offset_for_slot(slot))
			feet[side].append({"height": sole.origin.y, "foot_y": foot.y, "ball_y": ball.y,
				"relative": foot - pelvis})
			arm_min[side] = minf(float(arm_min[side]), minf(_segment_distance(elbow, pelvis, neck), _segment_distance(hand, pelvis, neck)))
	player.stop()
	var result := {"name": name, "source": source, "duration_s": clip.length,
		"requested_speed_m_s": speed, "feet": {}, "arm_joint_torso_min_m": arm_min,
		"pelvis_y_range_m": _range(pelvis_heights),
		"pelvis_yaw_change_deg": _unwrapped_change(pelvis_yaws),
		"skeleton_yaw_change_deg": _unwrapped_change(skeleton_yaws)}
	if sample_skin:
		result["sampled_arm_torso_vertex_separation_m"] = skin_min
	if speed > 0:
		var parts := name.split("_")
		var gait: StringName = StringName(parts[0])
		var suffix: StringName = StringName(parts[1])
		var distance := float(PRESENTER.CYCLE_DISTANCE[gait][suffix])
		if name == "Run_Fwd":
			distance = PRESENTER.PRACTICE_RUN_CYCLE_METRES
		if source.contains("UAL:"):
			distance = maxf(distance, speed * clip.length / PRESENTER.UAL_MAX_RATE)
		result["presenter_cycle_distance_m"] = distance
		result["cycles_s"] = speed / distance
		result["steps_s"] = 2.0 * speed / distance
		result["source_cycles_s"] = 1.0 / clip.length
	for side: String in SIDES:
		var rows: Array = feet[side]
		var heights: Array[float] = []
		var foot_y: Array[float] = []
		var ball_y: Array[float] = []
		for row: Dictionary in rows:
			heights.append(row.height)
			foot_y.append(row.foot_y)
			ball_y.append(row.ball_y)
		var low := heights.min() as float
		var stance := 0
		var low_count := 0
		var backwards_count := 0
		var forward_positions: Array[float] = []
		var lateral_positions: Array[float] = []
		var relative_heights: Array[float] = []
		for row: Dictionary in rows:
			var rel: Vector3 = row.relative
			forward_positions.append(Vector2(rel.x, rel.z).dot(direction))
			lateral_positions.append(Vector2(rel.x, rel.z).dot(Vector2(direction.y, -direction.x)))
			relative_heights.append(float(row.height) - low)
		var phases: Array[int] = []
		for i in SAMPLES:
			var next := (i + 1) % SAMPLES
			var delta: Vector3 = rows[next].relative - rows[i].relative
			var backwards := Vector2(delta.x, delta.z).dot(direction) < 0.0
			if heights[i] <= low + 0.04:
				low_count += 1
			if backwards:
				backwards_count += 1
			if heights[i] <= low + 0.04 and (backwards or direction == Vector2.ZERO):
				stance += 1
				phases.append(i)
		result.feet[side] = {"sole_height_world_range_m": _range(heights), "foot_y_range_m": _range(foot_y),
			"ball_y_range_m": _range(ball_y), "estimated_stance_fraction": float(stance) / SAMPLES,
			"estimated_swing_fraction": 1.0 - float(stance) / SAMPLES, "stance_sample_indices": phases,
			"low_height_fraction": float(low_count) / SAMPLES,
			"backwards_relative_fraction": float(backwards_count) / SAMPLES,
			"relative_forward_range_m": _range(forward_positions),
			"relative_lateral_range_m": _range(lateral_positions),
			"height_above_clip_min_range_m": _range(relative_heights)}
	return result

func _range(values: Array[float]) -> Array:
	return [values.min(), values.max()]

func _unwrapped_change(values: Array[float]) -> float:
	var total := 0.0
	for i in range(1, values.size()):
		total += wrapf(values[i] - values[i - 1], -PI, PI)
	return rad_to_deg(total)
