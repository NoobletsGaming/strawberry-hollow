extends RefCounted
## Chibi slides to the open rear door, takes Dad's hand and hops down. All
## positions are sampled from the arrival clock, including when seeking.

const DOOR := preload("res://features/act_opening/story_car_door.gd")
const SEATED := preload("res://features/act_opening/seated_chibi.gd")
const CHIBI_FIT := preload("res://features/act_opening/ride_chibi_fit.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const SEAT := Vector3(0.48, 0.59, 1.075)
const OUT := Vector3(1.40, -0.023, 0.76)
const PHOTO_APPROACH := Vector3(-5.0, 0.18, 7.5)

var door := DOOR.new()
var _seat := SEATED.new()
var _rig: Skeleton3D
var _veil: ColorRect
var _fit_pivot: Node3D

static func door_open(t: float) -> float:
	return smoothstep(0.12, 1.18, t) * (1.0 - smoothstep(2.55, 3.08, t))

## Push just clear of the cushion. Her knees fold over the sill while her
## shoulders pass under the low, curved rear edge of the open door.
static func push_off(t: float) -> float:
	return smoothstep(1.57, 1.87, t) * (1.0 - smoothstep(1.90, 2.26, t))

static func cover(t: float) -> float:
	return maxf(1.0 - smoothstep(0.0, 0.28, t),
		smoothstep(2.82, 3.08, t) * (1.0 - smoothstep(3.08, 3.36, t)))

static func _point_at(points: Array, u: float) -> Vector3:
	var total := 0.0
	for i in range(1, points.size()):
		total += Vector3(points[i - 1]).distance_to(points[i])
	var remaining := clampf(u, 0.0, 1.0) * total
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var length := a.distance_to(b)
		if remaining <= length and length > 0.0001:
			return a.lerp(b, remaining / length)
		remaining -= length
	return points[-1]

func sample(car: Node3D, t: float) -> Dictionary:
	var slide := smoothstep(0.58, 1.58, t)
	var hop := smoothstep(1.75, 2.30, t)
	# Keep her hips on the bench until she pushes up and over the sill.
	var local := SEAT.lerp(Vector3(0.76, 0.59, 1.00), slide)
	local.x = lerpf(local.x, OUT.x, hop)
	local.z = lerpf(local.z, OUT.z, hop)
	local.y = lerpf(0.59, OUT.y, smoothstep(1.93, 2.35, t)) + 0.060 * push_off(t)
	var pos := car.to_global(local)
	var seated := 1.0 - smoothstep(1.94, 2.32, t)
	# The runner faces -Z, while the native seated model faces +Z.
	var yaw := lerp_angle(car.global_rotation.y - 0.60, car.global_rotation.y - PI * 0.5,
		smoothstep(0.10, 0.90, t))
	if t > 2.22:
		var path := [car.to_global(OUT), car.to_global(Vector3(1.45, OUT.y, 2.50)),
			car.to_global(Vector3(-1.35, OUT.y, 2.65)), Vector3(-6.3, 0.18, 5.2), PHOTO_APPROACH]
		var u := smoothstep(2.35, 7.0, t)
		if t >= 2.35:
			pos = _point_at(path, u)
		var ahead := _point_at(path, minf(1.0, u + 0.012)) - _point_at(path, u)
		if ahead.length_squared() < 0.00001:
			ahead = Vector3(0, 0, 1)
		var walk_yaw := atan2(-ahead.x, -ahead.z)
		yaw = lerp_angle(yaw, walk_yaw, smoothstep(2.22, 2.72, t))
	var native := Basis(Vector3.UP, yaw + PI)
	# The hand target follows the seated visual around the cushion contact.
	var fit_weight := 1.0 - smoothstep(1.82, 2.35, t)
	var size := lerpf(1.0, CHIBI_FIT.SEATED_SCALE, fit_weight)
	var grip_offset := Vector3(0.13, 0.68, 0.15)
	var contact := Vector3.UP * CHIBI_FIT.CONTACT_ABOVE_ORIGIN
	var grip: Vector3 = pos + native * (contact + (grip_offset - contact) * size)
	var hand := smoothstep(1.18, 1.58, t) * (1.0 - smoothstep(2.32, 2.65, t))
	return {"position": pos, "yaw": yaw, "seated": seated, "grip": grip, "hand": hand}

func pose_dad(stage: Node3D, t: float) -> void:
	var car := stage.get("car") as Node3D
	var swing := smoothstep(0.12, 1.18, t)
	# Dad follows the outer edge of the leaf, then takes a small step as
	# Chibi hops. This keeps his working hand within reach throughout.
	var stand := Vector3(1.42, OUT.y, 0.94).lerp(Vector3(1.43, OUT.y, 1.04), swing)
	stand.x += 0.32 * smoothstep(1.70, 2.35, t)
	stand.z -= 0.20 * smoothstep(1.70, 2.35, t)
	stand = stand.lerp(Vector3(1.42, OUT.y, 0.94), smoothstep(2.55, 3.08, t))
	var pos := car.to_global(stand)
	var child: Dictionary = sample(car, t)
	var handle := door.handle(car)
	var aim: Vector3 = handle if t < 1.35 else child.position + Vector3.UP * 0.72
	var walking := 0.0
	if t > 3.10:
		var path := [car.to_global(Vector3(1.42, OUT.y, 0.94)),
			car.to_global(Vector3(1.62, OUT.y, 2.72)), car.to_global(Vector3(-1.5, OUT.y, 2.84)),
			Vector3(-5.5, 0.17, 8.4), Vector3(-3.2, 0.17, 7.0)]
		var u := smoothstep(3.10, 7.0, t)
		pos = _point_at(path, u)
		aim = _point_at(path, minf(1.0, u + 0.025))
		if u >= 0.999:
			aim = pos + Vector3(0, 0, -1)
		walking = t * 5.0 if u < 0.999 else 0.0
	stage.call("pose", stage.get("father"), stage.to_local(pos), stage.to_local(aim), walking)
	var rig = stage.get("father_rig")
	var grip_weight: float = child.hand
	var handle_weight := (1.0 - smoothstep(1.12, 1.45, t)) \
		+ smoothstep(2.45, 2.62, t) * (1.0 - smoothstep(3.02, 3.20, t))
	# Let the shoulder come forward with the helping hand. Solve the
	# handle last so its target stays fixed while the torso leans in.
	if grip_weight > 0:
		var lean := smoothstep(1.18, 1.62, t) * (1.0 - smoothstep(1.85, 2.18, t))
		rig.reach("r", child.grip, grip_weight, lean)
	if handle_weight > 0:
		rig.reach("l", handle, minf(handle_weight, 1.0))

func _ensure_veil(opening: Node) -> void:
	if is_instance_valid(_veil):
		return
	var layer := CanvasLayer.new()
	layer.name = "CarDoorCut"
	layer.layer = 5
	opening.add_child(layer)
	_veil = ColorRect.new()
	_veil.color = Color("#49372c")
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func hide_cover() -> void:
	if is_instance_valid(_veil):
		_veil.hide()
	CHIBI_FIT.apply(_fit_pivot, 0.0)

func place(opening: Node, stage: Node3D, t: float) -> void:
	var car := stage.get("car") as Node3D
	var runner := opening.get("runner") as Node3D
	_fit_pivot = runner.get_node_or_null("VisualPivot") as Node3D
	CHIBI_FIT.apply(_fit_pivot, 1.0 - smoothstep(1.82, 2.35, t))
	var child := sample(car, t)
	var pos: Vector3 = child.position
	var yaw: float = child.yaw
	var rig := opening.call("player_skeleton") as Skeleton3D
	if rig and (not is_instance_valid(_rig) or rig != _rig):
		_rig = rig
		_seat._cache_seated_pose(rig, true)
	if t < 0.01:
		opening.set("_previous_scripted_pos", pos)
	var target := pos + Vector3(-sin(yaw), 0, -cos(yaw))
	opening.call("_place_scripted_runner", pos, target, 0.05)
	runner.rotation.y = yaw
	if rig and float(child.seated) > 0:
		var duck := smoothstep(1.21, 1.67, t) * (1.0 - smoothstep(1.88, 2.14, t))
		_seat.pose(rig, child.seated, duck)
		var tuck := smoothstep(0.70, 1.42, t) * (1.0 - smoothstep(1.90, 2.14, t))
		_seat.lift_feet(rig, 0.16 * tuck + 0.089 * push_off(t))
		var gaze: Vector3 = (stage.get("father_rig")).eyes()
		if t < 0.55:
			gaze = car.to_global(Vector3(0.87, 1.32, 0.78))
		_seat.look_at(rig, gaze, float(child.seated))
	if rig and float(child.hand) > 0:
		_seat.reach(rig, "hand_l", child.grip, child.hand)
	var cam := opening.get_node("SequenceCamera") as Camera3D
	if t < 3.08:
		var move := smoothstep(0.0, 2.8, t)
		var drop := smoothstep(1.58, 2.35, t)
		# Stay on the car side of the cherry's planting pocket. Ease around
		# Dad's shoulder during the hop so the child's face and shoes read.
		var eye := Vector3(2.85, 1.48, 2.45).lerp(Vector3(2.45, 1.58, 2.50), move)
		eye += Vector3(-1.04, -0.05, 0.57) * smoothstep(1.13, 2.33, t)
		cam.global_position = car.to_global(eye)
		cam.fov = lerpf(58.0, 64.0, drop)
		cam.look_at(car.to_global(Vector3(0.98, 1.08, 0.72).lerp(Vector3(1.47, 0.76, 0.78), drop)))
	else:
		var move := smoothstep(3.08, 7.0, t)
		var focus := (runner.global_position + Vector3.UP * 0.88).lerp(Vector3(-3.8, 1.05, 7.5), 0.42)
		cam.global_position = ROUTE.PARK_EYE.lerp(Vector3(0.0, 1.52, 11.9), move)
		cam.fov = lerpf(ROUTE.PARK_FOV, 50.0, move)
		cam.look_at(ROUTE.PARK_FOCUS.lerp(focus, move))
	cam.make_current()
	_ensure_veil(opening)
	_veil.show()
	_veil.modulate.a = cover(t)
