extends Node3D
## Optional, local performances after the family leaves. Movement always wins.

const REMOTE := Vector3(-3.18, 0, -4.72)
const REMOTE_REST := Vector3(-2.85, 0.782, -4.30)
const TELEVISION := Vector3(-4.27, 1.00, -3.365)
const REMOTE_MODEL := preload("res://features/houses/family_house/details/remote.glb")
const PLUG_MODEL := preload("res://features/houses/family_house/details/plug.glb")
const READING_LAMP := preload("res://features/act_opening/domestic_lamp.gd")
const BEDROOM := Vector3(3.05, 3.0, -1.55)
const SIT_SECONDS := 8.0
const REMOTE_SECONDS := 4.8
const SIT := preload("res://assets/characters/animations/clips/GroundSit_Idle.res")
const REACH := preload("res://features/act_opening/hand_reach.gd")
const UAL_PELVIS_LIFT := 0.064

## Skeleton modifiers run after animation and in child order. The ordinary
## character modifier finishes its IK before this local performance is applied.
class QuietPose extends SkeletonModifier3D:
	var source: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(source):
			source.call("apply_pose", get_skeleton())

var idle_time := 0.0
var seated_weight := 0.0
var remote_time := -1.0
var remote_stage: StringName = &"rest"
var _active := false
var _remote: Node3D
var _plug: Node3D
var _click: AudioStreamPlayer3D
var _opening: Node
var _reflection: Node3D
var _curtain: Node3D
var _curtain_rest := Transform3D.IDENTITY
var _south_curtain: Node3D
var _south_curtain_rest := Transform3D.IDENTITY
var _leaves: Array[Node3D] = []
var _leaf_rest: Array[Transform3D] = []
const LEAF_HINGES := [Vector3(5, 3.7, -1.4), Vector3(5, 3.7, -2.6)]
var _sun_patch: MeshInstance3D
var _sun_material: ShaderMaterial
var _room_time := 0.0
var _sitting_for_toy := false


func setup(opening: Node) -> void:
	_opening = opening
	var lamp := READING_LAMP.new()
	lamp.name = "LoungeReadingLamp"
	add_child(lamp)
	lamp.position = Vector3(-2.60, 0, -1.72)
	if opening.has_method("player_skeleton"):
		var rig: Skeleton3D = opening.player_skeleton()
		if rig:
			var pose := QuietPose.new()
			pose.name = "QuietPose"
			pose.source = self
			rig.add_child(pose)
	_remote = REMOTE_MODEL.instantiate() as Node3D
	_remote.name = "Remote"
	add_child(_remote)
	_plug = PLUG_MODEL.instantiate() as Node3D
	_plug.name = "DisconnectedTelevisionCord"
	add_child(_plug)
	_plug.position = Vector3(-4.55, 0.65, -3.25)
	_build_reflection()
	_curtain = opening.get_node_or_null("Survey/House/EastCurtain") as Node3D
	if _curtain:
		_curtain_rest = _curtain.transform
	_south_curtain = opening.get_node_or_null("Survey/House/SouthCurtain") as Node3D
	if _south_curtain:
		_south_curtain_rest = _south_curtain.transform
	_leaves.clear()
	_leaf_rest.clear()
	for path in ["Survey/House/EastCasement/LeafSouth", "Survey/House/EastCasement/LeafNorth"]:
		var leaf := opening.get_node_or_null(path) as Node3D
		_leaves.append(leaf)
		_leaf_rest.append(leaf.transform if leaf else Transform3D.IDENTITY)
	_build_sun_patch()
	_click = AudioStreamPlayer3D.new()
	_click.name = "RemoteClick"
	_click.volume_db = -17
	_click.unit_size = 2
	_click.max_distance = 12
	add_child(_click)
	if DisplayServer.get_name() != "headless":
		_click.stream = _make_click()
	reset()


func reset() -> void:
	_active = false
	cancel_idle()
	remote_time = -1.0
	remote_stage = &"rest"
	if is_instance_valid(_remote):
		_remote.position = REMOTE_REST
		_remote.rotation = Vector3.ZERO
	if is_instance_valid(_click):
		_click.stop()
	if is_instance_valid(_reflection):
		_reflection.visible = false
	_room_time = 0.0
	if is_instance_valid(_curtain):
		_curtain.transform = _curtain_rest
	if is_instance_valid(_south_curtain):
		_south_curtain.transform = _south_curtain_rest
	for i in _leaves.size():
		if is_instance_valid(_leaves[i]):
			_leaves[i].transform = _leaf_rest[i]
	if is_instance_valid(_sun_patch):
		_sun_patch.position.x = 0.0


func can_use_remote(pos: Vector3) -> bool:
	return _active and remote_time < 0.0 and absf(pos.y - REMOTE.y) < 0.6 \
		and Vector2(pos.x - REMOTE.x, pos.z - REMOTE.z).length() < 1.05


func use_remote(pos: Vector3) -> bool:
	if not can_use_remote(pos):
		return false
	cancel_idle()
	remote_time = 0.0
	remote_stage = &"pick_up"
	if is_instance_valid(_reflection):
		_reflection.visible = true
	return true


func cancel_idle() -> void:
	idle_time = 0.0
	seated_weight = 0.0
	if _sitting_for_toy:
		_sitting_for_toy = false
		var home := _opening.get_node_or_null("Home") if is_instance_valid(_opening) else null
		if home and is_instance_valid(home.toy):
			home.toy.global_position = home.TOY_BED
			home.toy.global_rotation = Vector3.ZERO

func can_sit_with_toy(pos: Vector3) -> bool:
	return _active and not _sitting_for_toy and absf(pos.y - BEDROOM.y) < 0.65 \
		and Vector2(pos.x - BEDROOM.x, pos.z - BEDROOM.z).length() < 0.60

func sit_with_toy(pos: Vector3) -> bool:
	if not can_sit_with_toy(pos):
		return false
	_sitting_for_toy = true
	idle_time = 5.7
	return true


func advance(delta: float, active: bool, pos: Vector3, moving: bool) -> void:
	_room_time += maxf(delta, 0.0)
	var breeze := sin(_room_time * 1.3)
	if is_instance_valid(_curtain):
		_curtain.transform = _swing(_curtain_rest, Vector3(4.83, 5.29, -2), Vector3.BACK, breeze * 0.025)
	if is_instance_valid(_south_curtain):
		_south_curtain.transform = _swing(_south_curtain_rest, Vector3(3.5, 5.2, 0), Vector3.RIGHT, breeze * 0.025)
	for i in _leaves.size():
		if is_instance_valid(_leaves[i]):
			var direction := 1.0 if i == 0 else -1.0
			_leaves[i].transform = _swing(_leaf_rest[i], LEAF_HINGES[i], Vector3.UP, direction * breeze * 0.015)
	if is_instance_valid(_sun_patch):
		_sun_patch.position.x = breeze * 0.025
		_sun_material.set_shader_parameter("breeze", breeze)
	_active = active
	if not active or moving:
		cancel_idle()
		_return_remote()
		return
	if remote_time >= 0.0:
		var old := remote_time
		remote_time += maxf(delta, 0.0)
		if remote_time >= REMOTE_SECONDS or pos.distance_to(REMOTE) > 1.3:
			_return_remote()
			return
		if remote_time < 0.55:
			remote_stage = &"pick_up"
		elif remote_time < 1.65:
			remote_stage = &"aim"
		elif remote_time < 2.85:
			remote_stage = &"aim_again"
		elif remote_time < 4.15:
			remote_stage = &"shake"
		else:
			remote_stage = &"put_back"
		for cue in [0.95, 2.18]:
			if old < cue and remote_time >= cue and is_instance_valid(_click):
				_click.global_position = _remote.global_position
				if _click.stream:
					_click.play()
		return
	if absf(pos.y - BEDROOM.y) < 0.65 and Vector2(pos.x - BEDROOM.x, pos.z - BEDROOM.z).length() < 0.65:
		idle_time = minf(idle_time + maxf(delta, 0.0), SIT_SECONDS)
		seated_weight = smoothstep(5.7, SIT_SECONDS, idle_time)
		if _sitting_for_toy:
			var home := _opening.get_node_or_null("Home") if is_instance_valid(_opening) else null
			if home and is_instance_valid(home.toy):
				var runner: Node3D = _opening.runner
				var lap: Vector3 = runner.global_transform * Vector3(0, 0.42, -0.16)
				home.toy.global_position = home.TOY_BED.lerp(lap, seated_weight)
				home.toy.global_rotation.y = lerp_angle(0.0, runner.global_rotation.y, seated_weight)
	else:
		cancel_idle()


func _swing(rest: Transform3D, pivot: Vector3, axis: Vector3, angle: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pivot) * Transform3D(Basis(axis, angle), Vector3.ZERO) \
		* Transform3D(Basis.IDENTITY, -pivot) * rest


func _return_remote() -> void:
	remote_time = -1.0
	remote_stage = &"rest"
	if is_instance_valid(_remote):
		_remote.position = REMOTE_REST
		_remote.rotation = Vector3.ZERO
	if is_instance_valid(_reflection):
		_reflection.visible = false


## Called from QuietPose after the regular character modifier. The runner's
## body remains in place and owns all movement.
func apply_pose(rig: Skeleton3D) -> void:
	if not is_instance_valid(rig):
		return
	if remote_time >= 0.0:
		_apply_remote_pose(rig)
		return
	if idle_time <= 0.0:
		return
	# Face the window before lowering into the patch of light.
	var gaze := Vector3(4.75, 3.8, -2.0)
	if _sitting_for_toy and is_instance_valid(_opening):
		gaze = _opening.runner.global_transform * Vector3(0, 0.46, -0.24)
	_turn_body(rig, gaze, smoothstep(3.5, 5.5, idle_time))
	var glance := smoothstep(3.5, 4.5, idle_time) * (1.0 - seated_weight)
	var relax := smoothstep(1.5, 2.6, idle_time)
	var breath := sin(idle_time * 2.2) * 0.025 * seated_weight
	for track in SIT.get_track_count():
		var path := SIT.track_get_path(track)
		if path.get_subname_count() == 0:
			continue
		var bone_name := String(path.get_subname(0))
		# Root motion belongs to the runner.
		if bone_name == "root":
			continue
		var bone := rig.find_bone(bone_name)
		if bone < 0:
			continue
		var kind := SIT.track_get_type(track)
		if kind == Animation.TYPE_ROTATION_3D:
			var from := rig.get_bone_pose_rotation(bone)
			var to := SIT.rotation_track_interpolate(track, fposmod(idle_time, maxf(SIT.length, 0.001)))
			var rot := from.slerp(to, seated_weight)
			if bone_name == "head" or bone_name == "spine_02":
				var axis := rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion().inverse() * Vector3.UP
				rot *= Quaternion(axis.normalized(), 0.20 * glance)
			if bone_name == "spine_01":
				var axis := rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion().inverse() * Vector3.RIGHT
				rot *= Quaternion(axis.normalized(), -0.06 * relax + breath)
			rig.set_bone_pose_rotation(bone, rot)
		elif kind == Animation.TYPE_POSITION_3D and bone_name == "pelvis":
			var from := rig.get_bone_pose_position(bone)
			var to := SIT.position_track_interpolate(track, fposmod(idle_time, maxf(SIT.length, 0.001)))
			# Match the lift used when the character presenter imports UAL clips.
			to.y += UAL_PELVIS_LIFT
			rig.set_bone_pose_position(bone, from.lerp(to, seated_weight))
	_ground_seat(rig)
	if _sitting_for_toy and seated_weight > 0.0:
		var home := _opening.get_node_or_null("Home")
		if home and is_instance_valid(home.toy):
			var left := rig.find_bone("upperarm_l")
			var right := rig.find_bone("upperarm_r")
			if left < 0 or right < 0:
				return
			# Place the toy from the posed shoulders. The seated animation
			# shifts the torso away from the movement body's origin.
			var shoulders := (rig.get_bone_global_pose(left).origin + rig.get_bone_global_pose(right).origin) * 0.5
			var middle: Vector3 = rig.global_transform * shoulders
			var runner: Node3D = _opening.runner
			var forward := -runner.global_basis.z
			forward.y = 0.0
			forward = forward.normalized()
			var basis := Basis(Vector3.UP, runner.global_rotation.y)
			var lap := middle + forward * 0.105 + Vector3.DOWN * 0.045 - basis * Vector3(0, 0.075, -0.025)
			home.toy.global_transform = Transform3D(basis, Vector3(home.TOY_BED).lerp(lap, seated_weight))
			# The palms cup the sides of the toy rather than pointing at the
			# empty space between its face and the child's hands.
			for side: String in ["_l", "_r"]:
				var x := -0.105 if side == "_l" else 0.105
				var grip: Vector3 = home.toy.global_transform * Vector3(x, 0.075, -0.025)
				REACH.solve(rig, side, grip, seated_weight)


func _apply_remote_pose(rig: Skeleton3D) -> void:
	var hand := rig.find_bone("hand_r")
	if hand < 0:
		return
	var reach := smoothstep(0.0, 0.55, remote_time) * (1.0 - smoothstep(4.15, REMOTE_SECONDS, remote_time))
	var aim := smoothstep(0.35, 0.95, remote_time) * (1.0 - smoothstep(2.75, 3.2, remote_time))
	var shake := smoothstep(2.85, 3.15, remote_time) * (1.0 - smoothstep(3.85, 4.15, remote_time))
	var turn := smoothstep(0.0, 0.65, remote_time) * (1.0 - smoothstep(4.15, REMOTE_SECONDS, remote_time))
	_turn_body(rig, TELEVISION, turn)
	# The button points at the dark screen twice, then turns back to her face.
	var shoulder := rig.find_bone("upperarm_r")
	var aim_target := TELEVISION
	if shoulder >= 0:
		var origin: Vector3 = rig.global_transform * rig.get_bone_global_pose(shoulder).origin
		aim_target = origin + origin.direction_to(TELEVISION) * 0.42
	var target := REMOTE_REST.lerp(aim_target, aim)
	if shake > 0.0:
		var head := rig.find_bone("head")
		if head >= 0:
			var face: Vector3 = rig.global_transform * rig.get_bone_global_pose(head).origin
			target = target.lerp(face + Vector3(0.22 + sin(remote_time * 28) * 0.07, -0.12, 0), shake)
	_aim(rig, hand, target, reach)
	var hand_world := rig.global_transform * rig.get_bone_global_pose(hand)
	var palm := ChibiPosePreset._palm_offset_for_bone(rig, &"hand_r")
	var to_tv := REMOTE_REST.direction_to(TELEVISION)
	var grip := hand_world * palm.origin + to_tv * 0.025
	_remote.global_position = REMOTE_REST.lerp(grip, reach)
	_remote.rotation.y = lerp_angle(0.0, atan2(-to_tv.x, -to_tv.z), reach * aim)
	_remote.rotation.z = shake * sin(remote_time * 28) * 0.5


## Rotate the visual root around world up. The motor and camera keep their
## current transforms, so a movement input can release the pose immediately.
func _turn_body(rig: Skeleton3D, target: Vector3, weight: float) -> void:
	if weight <= 0.0 or not is_instance_valid(_opening):
		return
	var runner := _opening.get("runner") as Node3D
	var root_bone := rig.find_bone("root")
	if not runner or root_bone < 0:
		return
	var forward := -runner.global_basis.z
	forward.y = 0.0
	var direction := target - runner.global_position
	direction.y = 0.0
	if forward.length_squared() < 0.001 or direction.length_squared() < 0.001:
		return
	var yaw := forward.normalized().signed_angle_to(direction.normalized(), Vector3.UP)
	var axis := rig.get_bone_global_pose(root_bone).basis.orthonormalized().inverse() \
		* rig.global_basis.orthonormalized().inverse() * Vector3.UP
	rig.set_bone_pose_rotation(root_bone, rig.get_bone_pose_rotation(root_bone) \
		* Quaternion(axis.normalized(), yaw * weight))


## Settle the pelvis onto the floor while keeping both soles above it.
func _ground_seat(rig: Skeleton3D) -> void:
	var weight := smoothstep(0.7, 1.0, seated_weight)
	var pelvis := rig.find_bone("pelvis")
	if weight <= 0.0 or pelvis < 0:
		return
	var hip: Vector3 = rig.global_transform * rig.get_bone_global_pose(pelvis).origin
	var lift := BEDROOM.y + 0.10 - hip.y
	for side in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		if foot < 0:
			continue
		var sole := ChibiPosePreset._sole_offset_for_bone(rig, StringName("foot" + side))
		var contact: Vector3 = rig.global_transform * rig.get_bone_global_pose(foot) * sole.origin
		lift = maxf(lift, BEDROOM.y - contact.y)
	var local_shift := rig.global_basis.inverse() * (Vector3.UP * clampf(lift, -0.25, 0.25) * weight)
	var parent := rig.get_bone_parent(pelvis)
	if parent >= 0:
		local_shift = rig.get_bone_global_pose(parent).basis.inverse() * local_shift
	rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + local_shift)


func _aim(rig: Skeleton3D, end: int, target: Vector3, weight: float) -> void:
	if weight <= 0.0:
		return
	var local_target := rig.global_transform.affine_inverse() * target
	for bone_name in ["upperarm_r", "lowerarm_r"]:
		var bone := rig.find_bone(bone_name)
		if bone < 0:
			continue
		var pose := rig.get_bone_global_pose(bone)
		var from := (rig.get_bone_global_pose(end).origin - pose.origin).normalized()
		var to := (local_target - pose.origin).normalized()
		if from.length_squared() < 0.01 or to.length_squared() < 0.01:
			continue
		var basis := pose.basis.orthonormalized().get_rotation_quaternion()
		var correction := basis.inverse() * Quaternion(from, to) * basis
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion.IDENTITY.slerp(correction, weight * 0.85))


func _build_reflection() -> void:
	_reflection = Node3D.new()
	_reflection.name = "ScreenReflection"
	add_child(_reflection)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.32, 0.37, 0.31, 0.16)
	for shape in [[Vector3(-4.271, 1.09, -3.365), Vector3(0.002, 0.22, 0.18)],
		[Vector3(-4.271, 0.95, -3.365), Vector3(0.002, 0.18, 0.36)]]:
		var item := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1
		item.mesh = mesh
		item.material_override = mat
		_reflection.add_child(item)
		item.position = shape[0]
		item.scale = shape[1]


func _build_sun_patch() -> void:
	# A soft pool of light stays in the room even if the player never sits.
	var surface := ImmediateMesh.new()
	surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(3.0, 3.008, -1.15), Vector3(4.80, 3.008, -1.48),
		Vector3(4.80, 3.008, -2.48), Vector3(3.0, 3.008, -2.15)]
	for index in [0, 1, 2, 0, 2, 3]:
		surface.surface_add_vertex(corners[index])
	surface.surface_end()
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
varying vec3 floor_point;
uniform float breeze;
float hash(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float wash(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}
void vertex() { floor_point = VERTEX; }
void fragment() {
	float u = (floor_point.x - 3.0) / 1.8;
	float v = (floor_point.z + 1.65 + 0.33 * u) / 0.5;
	float border = (1.0 - smoothstep(0.72, 1.0, abs(v)))
		* (1.0 - smoothstep(0.82, 1.0, abs(u * 2.0 - 1.0)));
	vec2 leaf = floor_point.xz * vec2(7.0, 9.0) + vec2(breeze * 0.13, 0.0);
	float cover = wash(leaf) * 0.68 + wash(leaf * 2.3) * 0.32;
	float pane = smoothstep(0.012, 0.048, abs(u - 0.5));
	ALBEDO = vec3(1.0, 0.82, 0.50);
	ALPHA = border * (0.025 + 0.11 * smoothstep(0.32, 0.72, cover)) * mix(0.35, 1.0, pane);
}"""
	_sun_material = ShaderMaterial.new()
	_sun_material.shader = shader
	_sun_patch = MeshInstance3D.new()
	_sun_patch.name = "BedroomSunlight"
	_sun_patch.mesh = surface
	_sun_patch.material_override = _sun_material
	_sun_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sun_patch)


func _make_click() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.045)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 322
	for i in count:
		var t := float(i) / rate
		var value := (rng.randf_range(-1, 1) * 0.5 + sin(TAU * 1400 * t) * 0.15) * exp(-t * 120)
		data.encode_s16(i * 2, int(value * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
