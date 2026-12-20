extends SceneTree
## #270 playable preview: the New Chibi Gym with a 15° sloped lip and an 8 cm
## stepped lip placed beside the spawn, so ledge-hang hand grips can be tried
## by hand. Launch through tools/launch.gd (see README.md).
##
## F5 sloped lip, F6 stepped lip, F7 LedgeFlat_180: put Chibi 0.6 m in front
## of that lip, facing it. Then hold W and press Jump to catch.
## F8 toggles slow motion (quarter speed).

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const LEDGE_SIZE := Vector3(4.5, 1.65, 2.5)
const SLOPE_DEGREES := 15.0
const STEP_HEIGHT := 0.08
## Run-up from the lip face: close enough that a standing jump catches it.
const START_GAP := 0.6
## Clear, flat ground east of the spawn (Player is at 0, 0.1, 6); found with --scan.
const SLOPE_AT := Vector3(7.5, 0.0, 5.0)
const STEP_AT := Vector3(7.5, 0.0, 10.0)

var _gym: Node3D
var _player: ChibiPlayer
var _chibi: ShCharacter3D
var _layer := 1
var _slow := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = GYM.instantiate() as Node3D
	root.add_child(_gym)
	await process_frame
	_player = _gym.get_node_or_null("Player") as ChibiPlayer
	_chibi = _player.chibi if _player != null else null
	var flat := _gym.get_node_or_null("Zone2_WallRunAndLedges/LedgeFlat_180") as StaticBody3D
	if flat != null:
		_layer = flat.collision_layer
	var tc := _chibi.get_node("TraversalController") as ShTraversalController
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--drop="):
			tc.ledge_hang_feet_drop = float(arg.trim_prefix("--drop="))
		if arg.begins_with("--wall="):
			tc.ledge_hang_wall_distance = float(arg.trim_prefix("--wall="))
	if "--check" in OS.get_cmdline_user_args():
		await physics_frame
		quit(_check_site())
		return
	if "--clips" in OS.get_cmdline_user_args():
		var presenter := _chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
		var player := presenter.animation_player
		var hits := []
		for n in player.get_animation_list():
			if String(n).to_lower().contains("ledge") or String(n).to_lower().contains("shimmy") \
					or String(n).to_lower().contains("climb") or String(n).to_lower().contains("hang"):
				hits.append("%s (%.2fs)" % [n, player.get_animation(n).length])
		print("clips: %s" % [hits])
		var ual := ResourceLoader.load("res://assets/characters/animations/chibi_ual_library.tres") as AnimationLibrary
		var ual_hits := []
		if ual != null:
			for n in ual.get_animation_list():
				if String(n).to_lower().contains("climb") or String(n).to_lower().contains("hang") or String(n).to_lower().contains("ledge"):
					ual_hits.append("%s (%.2fs)" % [n, ual.get_animation(n).length])
		print("ual: %s" % [ual_hits])
		var sk := (_chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter).pose_modifier.get_skeleton()
		var bones := []
		for i in sk.get_bone_count():
			bones.append(sk.get_bone_name(i))
		print("bones: %s" % [bones])
		quit(0)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_build()
			await _capture(arg.trim_prefix("--capture="))
			quit(0)
			return
	if "--probe-shimmy" in OS.get_cmdline_user_args():
		_build()
		await _probe_shimmy()
		quit(0)
		return
	if "--probe" in OS.get_cmdline_user_args():
		await _probe_hang()
		quit(0)
		return
	if "--scan" in OS.get_cmdline_user_args():
		await physics_frame
		_scan()
		quit(0)
		return
	_build()
	var keys := _Keys.new()
	keys.preview = self
	keys.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(keys)
	print("#270 preview: F5 sloped lip, F6 stepped lip, F7 flat lip, F8 slow motion. Hold W + Jump to catch, A/D to shimmy.")
	_go(SLOPE_AT)


func _build() -> void:
	var group := Node3D.new()
	group.name = "Issue270PreviewLips"
	_gym.add_child(group)
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(SLOPE_DEGREES))
	var slope_y := LEDGE_SIZE.y - (LEDGE_SIZE.y * 0.5) * cos(deg_to_rad(SLOPE_DEGREES))
	_box(group, "Slope", LEDGE_SIZE, Transform3D(tilt, SLOPE_AT + Vector3(0.0, slope_y, 0.0)),
		Color(0.86, 0.72, 0.55))
	var half := Vector3(LEDGE_SIZE.x, LEDGE_SIZE.y, LEDGE_SIZE.z * 0.5)
	_box(group, "StepLow", half, Transform3D(Basis.IDENTITY,
		STEP_AT + Vector3(0.0, half.y * 0.5, half.z * 0.5)), Color(0.62, 0.78, 0.86))
	var high := half + Vector3(0.0, STEP_HEIGHT, 0.0)
	_box(group, "StepHigh", high, Transform3D(Basis.IDENTITY,
		STEP_AT + Vector3(0.0, high.y * 0.5, -half.z * 0.5)), Color(0.48, 0.64, 0.76))


func _box(parent: Node3D, box_name: String, size: Vector3, xform: Transform3D, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.collision_layer = _layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	box_mesh.material = material
	mesh.mesh = box_mesh
	body.add_child(mesh)
	parent.add_child(body)
	body.global_transform = xform


## Headless site check: lips must not overlap the Gym and starts need floor.
func _check_site() -> int:
	var space := _chibi.get_world_3d().direct_space_state
	var bad := 0
	for at: Vector3 in [SLOPE_AT, STEP_AT]:
		var query := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = LEDGE_SIZE + Vector3(0.6, -0.2, 0.6)
		query.shape = box
		query.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, LEDGE_SIZE.y * 0.5 + 0.15, 0.0))
		query.collision_mask = 0xFFFFFFFF
		query.exclude = [_chibi.get_rid()]
		var hits := space.intersect_shape(query, 8)
		for hit in hits:
			print("overlap at %s: %s" % [at, (hit["collider"] as Node).get_path()])
			bad += 1
		for x: float in [at.x - 2.0, at.x, at.x + LEDGE_SIZE.x * 0.5 + 2.25]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 2.0, at.z), Vector3(x, -1.0, at.z))
			var floor_hit := space.intersect_ray(ray)
			if floor_hit.is_empty() or absf(float(floor_hit["position"].y)) > 0.12:
				print("no flat floor at x=%.2f z=%.2f: %s" % [x, at.z, floor_hit.get("position")])
				bad += 1
	print("site check: %d problems" % bad)
	return 1 if bad > 0 else 0


## Headless: catch LedgeFlat_180 and log hand orientation for 12 s of hanging.
func _probe_hang() -> void:
	_player.set_controls_enabled(false)
	var presenter := _chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var modifier := presenter.pose_modifier
	var receiver := presenter.pose_receiver
	modifier.use_physics_interpolation = false
	var traversal := _chibi.get_node("TraversalController") as ShTraversalController
	var flat := _gym.get_node("Zone2_WallRunAndLedges/LedgeFlat_180") as Node3D
	_chibi.reset_to(Transform3D(Basis.IDENTITY, Vector3(flat.global_position.x + 2.25, 0.0, flat.global_position.z)))
	for _i in 8:
		await physics_frame
	for frame in 70:
		_chibi.set_intent(Vector3.LEFT, frame >= 3 and frame <= 10, false)
		await physics_frame
		if traversal.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY:
			break
	_chibi.clear_intent()
	print("probe: hanging=%s" % (traversal.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY))
	var skeleton := modifier.get_skeleton()
	var head := skeleton.find_bone("head")
	for _i in 60:
		await physics_frame
	await process_frame
	var lip_y := flat.global_position.y + 0.825
	var post := {}
	var grab := func() -> void:
		var skx := skeleton.global_transform
		for bone in ["pelvis", "head", "upperarm_l", "lowerarm_l", "hand_l"]:
			var bi := skeleton.find_bone(bone)
			post[bone] = skx * skeleton.get_bone_global_pose(bi).origin
	modifier.modification_processed.connect(grab, CONNECT_ONE_SHOT)
	await physics_frame
	await process_frame
	await process_frame
	var face_x := flat.global_position.x + 2.25
	for bone in post:
		var q: Vector3 = post[bone]
		print("post-ik: %s y%+.3f out%+.3f" % [bone, q.y - lip_y, q.x - face_x])
	var sk := skeleton.global_transform
	var parts := []
	for bone in ["pelvis", "spine_03", "neck_01", "head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "hand_r"]:
		var i := skeleton.find_bone(bone)
		if i >= 0:
			var p := sk * skeleton.get_bone_global_pose(i).origin
			parts.append("%s y%+.3f x%+.3f" % [bone, p.y - lip_y, p.x - (flat.global_position.x + 2.25)])
	var ua := skeleton.find_bone("upperarm_l")
	var la := skeleton.find_bone("lowerarm_l")
	var hd := skeleton.find_bone("hand_l")
	var rest_len := skeleton.get_bone_global_rest(ua).origin.distance_to(skeleton.get_bone_global_rest(la).origin) \
		+ skeleton.get_bone_global_rest(la).origin.distance_to(skeleton.get_bone_global_rest(hd).origin)
	print("measure: lip_y %.3f actor_y %.3f arm_len %.3f skel_scale %s" % [lip_y, _chibi.global_position.y, rest_len, sk.basis.get_scale()])
	print("measure: rest head top approx y %.3f above feet" % (skeleton.get_bone_global_rest(head).origin.y * sk.basis.get_scale().y))
	for line in parts:
		print("measure: " + line)
	var last := {}
	var start_ms := 0
	for i in 720:
		await physics_frame
		await process_frame
		var line := "t=%.2f" % (i / 60.0)
		var jump := false
		for hand in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
			var sample := modifier.measure_slot_contact_world(hand)
			var target := receiver.slot_target(hand)
			if not sample.get("valid", false) or target == null:
				line += " %s:-" % hand
				continue
			var palm: Basis = (sample["transform"] as Transform3D).basis.orthonormalized()
			var want := target.resolve_world_transform(false).basis.orthonormalized()
			var err := rad_to_deg(palm.get_rotation_quaternion().angle_to(want.get_rotation_quaternion()))
			var step := 0.0
			if last.has(hand):
				step = rad_to_deg(palm.get_rotation_quaternion().angle_to((last[hand] as Basis).get_rotation_quaternion()))
			last[hand] = palm
			if step > 20.0:
				jump = true
			line += " %s: err %.0f step %.1f up(%.2f,%.2f,%.2f)" % [hand.substr(0, 1), err, step, palm.y.x, palm.y.y, palm.y.z]
		var head_up := (skeleton.global_transform.basis * skeleton.get_bone_global_pose(head).basis).y.normalized()
		line += " head_up.y %.2f" % head_up.y
		if jump or i % 30 == 0:
			print(("JUMP " if jump else "") + line)


## Windowed: hang on the sloped lip and save stills to `out_dir`.
func _capture(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	_player.set_controls_enabled(false)
	var traversal := _chibi.get_node("TraversalController") as ShTraversalController
	var camera := Camera3D.new()
	camera.fov = 40.0
	root.add_child(camera)
	var lip := Vector3(SLOPE_AT.x + LEDGE_SIZE.x * 0.5, 1.65, SLOPE_AT.z)
	_go(SLOPE_AT)
	for _i in 10:
		await physics_frame
	for frame in 70:
		_chibi.set_intent(Vector3.LEFT, frame >= 3 and frame <= 10, false)
		await physics_frame
		if traversal.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY:
			break
	_chibi.clear_intent()
	print("capture: state %s pos %s" % [traversal.get_state_key(), _chibi.global_position])
	var hang_t := 0.0
	var shots := {0.25: "catch", 1.5: "hold", 4.6: "fidget", 5.2: "fidget2"}
	# [offset from focus, look offset, orthographic size (0 = perspective)]
	var views := {
		"side": [Vector3(0.15, -0.35, 3.0), Vector3(0.15, -0.35, 0.0), 1.7],
		"front": [Vector3(3.0, -0.35, 0.0), Vector3(0.0, -0.35, 0.0), 1.7],
		"hands": [Vector3(-0.75, 0.55, 0.0), Vector3(0.05, 0.0, 0.0), 0.0],
	}
	var times := shots.keys()
	times.sort()
	for t: float in times:
		while hang_t < t:
			await physics_frame
			hang_t += 1.0 / Engine.physics_ticks_per_second
		print("capture %s: drop %.2f wall %.2f actor %s rel lip (%.3f, %.3f)" % [shots[t], traversal.ledge_hang_feet_drop,
			traversal.ledge_hang_wall_distance, _chibi.global_position, _chibi.global_position.x - lip.x, _chibi.global_position.y - 1.65])
		await _shoot(camera, lip, views, out_dir, shots[t])
	for i in 40:
		_chibi.set_intent(Vector3.BACK, false, false)
		await physics_frame
		if i in [12, 24, 36]:
			var follow := Vector3(lip.x, 1.65, _chibi.global_position.z)
			await _shoot(camera, follow, views, out_dir, "shimmy%d" % i)
	_chibi.clear_intent()


func _shoot(camera: Camera3D, focus: Vector3, views: Dictionary, out_dir: String, label: String) -> void:
	var was := get_root().get_tree().paused
	get_root().get_tree().paused = true
	for view: String in views:
		var pair: Array = views[view]
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL if float(pair[2]) > 0.0 else Camera3D.PROJECTION_PERSPECTIVE
		if float(pair[2]) > 0.0:
			camera.size = float(pair[2])
		camera.global_position = focus + pair[0]
		camera.look_at(focus + pair[1], Vector3.UP)
		camera.current = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, label, view])
	get_root().get_tree().paused = was


## Headless: hang on the sloped lip, shimmy toward +Z and log the hand steps.
func _probe_shimmy() -> void:
	_player.set_controls_enabled(false)
	var tc := _chibi.get_node("TraversalController") as ShTraversalController
	_go(SLOPE_AT)
	for _i in 10:
		await physics_frame
	for frame in 70:
		_chibi.set_intent(Vector3.LEFT, frame >= 3 and frame <= 10, false)
		await physics_frame
		if tc.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY:
			break
	_chibi.clear_intent()
	for _i in 30:
		await physics_frame
	var support := (tc.get("_active_offer") as ShTraversalOffer).get_support_node()
	for i in 90:
		_chibi.set_intent(Vector3.BACK, false, false)
		await physics_frame
		var xf := support.global_transform
		print("shimmy %02d z %.3f y %.3f step %s lagL %+.3f lagR %+.3f vel %.2f" % [i, _chibi.global_position.z,
			_chibi.global_position.y, tc.get_stepping_hand(),
			tc.call("_hand_lag", ShSupportTarget.SLOT_LEFT_HAND, xf, Vector3.ZERO),
			tc.call("_hand_lag", ShSupportTarget.SLOT_RIGHT_HAND, xf, Vector3.ZERO), tc.get_shimmy_velocity()])
	_chibi.clear_intent()


func _site_clear(at: Vector3) -> bool:
	var space := _chibi.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(LEDGE_SIZE.x + 5.5, LEDGE_SIZE.y, LEDGE_SIZE.z + 1.0)
	query.shape = box
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3(1.5, LEDGE_SIZE.y * 0.5 + 0.15, 0.0))
	query.collision_mask = 0xFFFFFFFF
	query.exclude = [_chibi.get_rid()]
	if not space.intersect_shape(query, 1).is_empty():
		return false
	for x: float in [at.x - 2.0, at.x, at.x + LEDGE_SIZE.x * 0.5 + 2.25, at.x + LEDGE_SIZE.x * 0.5 + 4.0]:
		for dz: float in [-1.3, 0.0, 1.3]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 2.0, at.z + dz), Vector3(x, -1.0, at.z + dz))
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or absf(float(hit["position"].y)) > 0.12:
				return false
	return true


func _scan() -> void:
	var found := []
	for xi in range(-12, 13):
		for zi in range(-12, 13):
			var at := Vector3(xi * 2.5, 0.0, zi * 2.5)
			if _site_clear(at) and _site_clear(at + Vector3(0.0, 0.0, 5.0)):
				found.append(at)
	found.sort_custom(func(a, b): return a.distance_to(Vector3(0, 0, 6)) < b.distance_to(Vector3(0, 0, 6)))
	print("clear pairs nearest spawn: %s" % [found.slice(0, 8)])


## Stand START_GAP east of the lip's front face, on its centre line, facing west.
func _go(lip_at: Vector3) -> void:
	if _chibi == null:
		return
	var traversal := _chibi.get_node_or_null("TraversalController") as ShTraversalController
	if traversal != null:
		traversal.cancel_traversal(&"reset", true)
	var start := Vector3(lip_at.x + LEDGE_SIZE.x * 0.5 + START_GAP, 0.05, lip_at.z)
	_chibi.reset_to(Transform3D(Basis(Vector3.UP, PI * 0.5), start))


func _toggle_slow() -> void:
	_slow = not _slow
	Engine.time_scale = 0.25 if _slow else 1.0
	print("#270 preview: slow motion %s" % ("on (0.25x)" if _slow else "off"))


func _on_key(keycode: Key) -> void:
	match keycode:
		KEY_F5:
			_go(SLOPE_AT)
		KEY_F6:
			_go(STEP_AT)
		KEY_F7:
			var flat := _gym.get_node_or_null("Zone2_WallRunAndLedges/LedgeFlat_180") as Node3D
			if flat != null:
				_go(flat.global_position)
		KEY_F8:
			_toggle_slow()


class _Keys:
	extends Node
	var preview

	func _input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed and not key.echo:
			preview._on_key(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
