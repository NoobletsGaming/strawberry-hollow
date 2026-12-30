extends RefCounted
## Pose the moving-day rig in metres. Call place once per scene sample,
## then apply carry, look and reach. Only place uses host coordinates.
const MODEL := "res://assets/characters/family/Mum.glb"
const SCENE := preload(MODEL)
const MATERIAL_FINISH := preload("res://features/act_opening/family/material_finish.gd")
const STRIDE := 0.74
const GRIP := Vector3(0, 0.047, 0)
const EYES := Vector3(0, 1.412697, 0.10489)
# Studio Carry in glTF space. Each quaternion rotates a rest bone in model axes.
const CARRY_ARM := Quaternion(-0.16070916, 0.04063905, -0.14847900, 0.97492308)
const CARRY_FORE := Quaternion(-0.58943187, 0.21647463, 0.42194806, 0.65396379)
const CARRY_HAND := Quaternion(-0.33114836, 0.42670815, 0.65167705, 0.53252036)
const DIGITS := ["index", "middle", "ring", "pinky"]
const SHAPES := ["blinkl", "blinkr", "browliftl", "browliftr", "softsmile"]

var actor: Node3D
var skeleton: Skeleton3D
var _ids := {}
var _rests := {}
var _shapes := {}
var _lean := 0.0
var _chest := Quaternion.IDENTITY
var _blink := 0.0
var _work := 0.0
var _warmth := 0.0


func mount(host: Node3D) -> Node3D:
	if is_instance_valid(actor):
		return actor
	actor = SCENE.instantiate() as Node3D
	if actor == null:
		push_error("Mum needs a 3D rig.")
		return null
	actor.name = "Mum"
	_ids.clear()
	_rests.clear()
	_shapes.clear()
	if not _bind():
		push_error("Mum needs the unmodified studio rig, cloth, face controls and vertex colours.")
		actor.free()
		actor = null
		skeleton = null
		return null
	host.add_child(actor)
	place(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0)
	return actor


# Importers may replace dots in bone or morph names. Bone order is irrelevant.
func _key(label: String) -> String:
	return label.to_lower().replace(".", "").replace("_", "").replace(" ", "")


func _bind() -> bool:
	var rigs := actor.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		return false
	skeleton = rigs[0] as Skeleton3D
	for i in skeleton.get_bone_count():
		var key := _key(str(skeleton.get_bone_name(i)))
		_ids[key] = i
		_rests[key] = skeleton.get_bone_global_rest(i).orthonormalized()
	if _ids.size() != 43:
		return false
	for id in ["root", "hips", "spine", "chest", "neck", "head", "workgripr"]:
		if not _ids.has(id):
			return false
	for side in ["l", "r"]:
		for bone in ["clavicle", "upperarm", "forearm", "hand", "cuff", "thigh", "shin", "foot"]:
			if not _ids.has(bone + side):
				return false
		for digit in ["thumb", "index", "middle", "ring", "pinky"]:
			if not _ids.has(digit + "01"+side) or not _ids.has(digit + "02"+side):
				return false
	var islands := actor.find_children("*", "MeshInstance3D", true, false)
	if islands.size() != 5:
		return false
	for part: MeshInstance3D in islands:
		var mesh := part.mesh as ArrayMesh
		if not mesh or not part.skin:
			return false
		for surface in mesh.get_surface_count():
			if (mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR) == 0:
				return false
			var material := part.get_active_material(surface) as BaseMaterial3D
			if not material:
				return false
			# Preserve the studio colours and cloth while softening skin and hair.
			var local := MATERIAL_FINISH.finish(material)
			if local != material:
				part.set_surface_override_material(surface, local)
		for index in mesh.get_blend_shape_count():
			var key := _key(str(mesh.get_blend_shape_name(index)))
			if not _shapes.has(key):
				_shapes[key] = []
			_shapes[key].append([part, index])
	for key in SHAPES:
		if not _shapes.has(key) or _shapes[key].size() != 1:
			return false
	return true


func _rest(key: String) -> Transform3D:
	return _rests[key]


func _pose(key: String) -> Transform3D:
	return skeleton.get_bone_global_pose(_ids[key])


func _point(key: String, rest_point: Vector3) -> Vector3:
	var local := _rest(key).affine_inverse() * rest_point
	return skeleton.to_global(_pose(key) * local)


func _rotate(key: String, delta: Quaternion, weight := 1.0) -> void:
	var idx: int = _ids[key]
	var parent := skeleton.get_bone_parent(idx)
	var parent_q := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var local := (parent_q.inverse() * delta * _rest(key).basis.get_rotation_quaternion()).normalized()
	if weight < 1.0:
		local = skeleton.get_bone_pose_rotation(idx).slerp(local, weight)
	skeleton.set_bone_pose_rotation(idx, local.normalized())


func _shape(key: String, value: float) -> void:
	for binding: Array in _shapes[key]:
		var part: MeshInstance3D = binding[0]
		part.set_blend_shape_value(binding[1], clampf(value, 0.0, 1.0))


func _expression() -> void:
	_shape("blinkl", _blink)
	_shape("blinkr", _blink)
	_shape("browliftl", 0.27 * _work)
	_shape("browliftr", 0.10 * _warmth)
	# Her portrait has a closed, gentle smile. Leave the lips a little more
	# open when she calls Chibi over, while keeping the teeth behind them.
	_shape("softsmile", lerpf(1.0, 0.78, _warmth))

## Keep both eyes open for the family photograph.
func photo_lids() -> void:
	_shape("blinkl", 0.0)
	_shape("blinkr", 0.0)


# Two rigid segments. The pole determines the plane without stretching a mesh.
# The end point may be inside a palm instead of the wrist joint.
func _solve(upper: String, lower: String, end: Vector3, goal: Vector3, pole: Vector3,
		amount: float, side := "") -> void:
	var start := _pose(upper).origin
	var first := _rest(lower).origin - _rest(upper).origin
	var last := end - _rest(lower).origin
	var a := first.length()
	var b := last.length()
	var ray := goal - start
	if ray.length_squared() < 0.0000001:
		return
	var direction := ray.normalized()
	var length := clampf(ray.length(), absf(a - b) + 0.0001, a + b - 0.00001)
	var along := (a * a - b * b + length * length) / (2.0 * length)
	var plane := pole.slide(direction)
	if plane.length_squared() < 0.000001:
		plane = Vector3.RIGHT.slide(direction)
	var joint := direction * along + plane.normalized() * sqrt(maxf(0.0, a * a - along * along))
	var upper_q := Quaternion(first.normalized(), joint.normalized())
	var lower_q := Quaternion(last.normalized(), (direction * length - joint).normalized())
	_rotate(upper, upper_q, amount)
	_rotate(lower, lower_q, amount)
	if not side.is_empty():
		_rotate("hand"+side, lower_q, amount)
		_rotate("cuff"+side, upper_q.slerp(lower_q, 0.63), amount)


func _leg(side: String, sign_x: float, phase: float, stride: float, seated: float, bend: float,
		seat_forward: float) -> void:
	# During stance the root covers the distance that the planted sole travels
	# backwards locally. Swing returns it in an arc with the toe clear.
	var swing := maxf(0.0, phase * 2.0 - 1.0)
	var ahead := 0.25 - phase if phase < 0.5 else -0.25 + 0.5 * smoothstep(0.0, 1.0, swing)
	var lift := sin(PI * swing) * stride
	var ankle := _rest("foot"+side).origin
	ankle.z += STRIDE * ahead * stride + seat_forward * seated
	ankle.y += 0.076 * lift
	ankle.x += sign_x * (0.026 * bend - 0.016 * seated)
	var pole := Vector3(sign_x * (0.14 + 0.19 * bend), 0.0, 1.0)
	_solve("thigh"+side, "shin"+side, _rest("foot"+side).origin, ankle, pole, 1.0)
	_rotate("foot"+side, Quaternion(Vector3.RIGHT, 0.18 * lift * cos(PI * swing)))


func place(at: Vector3, yaw: float, travel: float, motion: float, clock: float,
		seated := 0.0, bend := 0.0, seat_hip := -1.0) -> void:
	actor.position = at
	actor.rotation = Vector3(0, yaw, 0)
	skeleton.reset_bone_poses()
	var sitting := clampf(seated, 0.0, 1.0)
	var bow := clampf(bend, 0.0, 1.0)
	var squat := bow * (1.0 - sitting)
	var moving := clampf(motion, 0.0, 1.0) * (1.0 - sitting) * (1.0 - bow)
	var cycle := fposmod(travel / STRIDE, 1.0)
	var swing := cos(TAU * cycle) * moving
	var breath := sin(clock * 2.43) * 0.009
	var pelvis: int = _ids["hips"]
	var shift := Vector3(0.011 * sin(TAU * cycle) * moving,
		-0.326 * sitting - 0.454 * squat - 0.008 * moving - 0.018 * swing * swing, -0.118 * squat)
	# Fit the car's higher cushion while keeping both soles on its floor.
	if seat_hip >= 0.0:
		shift.y += (seat_hip - _rest("hips").origin.y + 0.326) * sitting
	skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_rest(pelvis).origin + shift)
	_lean = 1.23 * squat + sitting * (0.085 + 0.74 * bow) + 0.075 * moving + breath
	_chest = Quaternion(Vector3.UP, -0.065 * swing) * Quaternion(Vector3.RIGHT, _lean)
	_rotate("hips", Quaternion(Vector3.RIGHT, 0.82 * squat + 0.04 * sitting))
	_rotate("spine", Quaternion(Vector3.RIGHT, 1.18 * squat + sitting * (0.07 + 0.61 * bow) + 0.05 * moving))
	_rotate("chest", _chest)
	_rotate("neck", Quaternion(Vector3.RIGHT, 0.76 * _lean))
	_rotate("head", Quaternion(Vector3.RIGHT, 0.55 * _lean))
	var seat_forward := 0.23 if seat_hip >= 0.0 else 0.345
	_leg("l", 1.0, cycle, moving, sitting, squat, seat_forward)
	_leg("r", -1.0, fposmod(cycle + 0.5, 1.0), moving, sitting, squat, seat_forward)
	for side: String in ["l", "r"]:
		var s := 1.0 if side == "l" else -1.0
		var arm := Quaternion(Vector3.RIGHT, s * 0.38 * swing - 0.055 - 0.23 * squat)
		_rotate("upperarm"+side, Quaternion(Vector3.BACK, s * (0.06 * squat + breath)) * arm)
		if sitting > 0.0:
			reach(side, skeleton.to_global(Vector3(s * 0.145, 0.64, 0.27)), sitting)
	var blink_phase := fposmod(clock, 4.91)
	_blink = smoothstep(2.46, 2.53, blink_phase) * (1.0 - smoothstep(2.56, 2.68, blink_phase))
	_work = 0.0
	_warmth = 0.42
	_expression()


# Keep her right grip on the folder as she stands and walks to the door.
func carry(amount: float) -> void:
	_work = clampf(amount, 0.0, 1.0)
	if _work > 0.0:
		var load_q := _chest * Quaternion(Vector3.BACK, deg_to_rad(2.0))
		_rotate("chest", load_q, _work)
		_rotate("upperarmr", load_q * CARRY_ARM, _work)
		_rotate("forearmr", load_q * CARRY_FORE, _work)
		_rotate("cuffr", load_q * CARRY_ARM.slerp(CARRY_FORE, 0.72), _work)
		_rotate("handr", load_q * CARRY_HAND, _work)
		for i in DIGITS.size():
			_rotate(DIGITS[i] + "01r", load_q * Quaternion(Vector3.UP, deg_to_rad(12.0 + 2.0 * i)) * CARRY_HAND, _work)
			_rotate(DIGITS[i] + "02r", load_q * Quaternion(Vector3.UP, deg_to_rad(28.0 + i)) * CARRY_HAND, _work)
		_rotate("thumb01r", load_q * Quaternion(Vector3.BACK, deg_to_rad(28.0)) * CARRY_HAND, _work)
		_rotate("thumb02r", load_q * Quaternion(Vector3.BACK, deg_to_rad(23.0)) * CARRY_HAND, _work)
	_expression()


## Turn from the lap first. _rotate accepts rest-relative directions in
## skeleton space, so each target includes the rotation of the preceding bone.
func back_seat(turn: float, point: Vector3, clock: float) -> void:
	var u := clampf(turn, 0.0, 1.0)
	if u < 0.0001:
		look(skeleton.to_global(Vector3(0, 1.20, 1.0)), 0.0)
		return
	var twist := 1.15 * u
	_rotate("spine", Quaternion(Vector3.BACK, -0.21 * u) * Quaternion(Vector3.UP, 0.46 * twist) * Quaternion(Vector3.RIGHT, 0.07 + 0.11 * u))
	_chest = Quaternion(Vector3.BACK, -0.17 * u) * Quaternion(Vector3.UP, twist) * Quaternion(Vector3.RIGHT, _lean + 0.15 * u)
	_rotate("chest", _chest)
	# Unweight one hand as the other stays on her lap.
	reach("r", skeleton.to_global(Vector3(-0.143, 0.63, 0.26)), 1.0)
	# Start on exactly the seated lap pose. As the shoulders turn, bring
	# her elbow forward so the sleeve clears the back of the passenger seat.
	var palm := _rest("handl") * GRIP
	var beside_lap := Vector3(0.145 + 0.135 * u, 0.64 + 0.055 * u, 0.27 - 0.20 * u)
	var elbow := Vector3(0.64 - 0.84 * u, -0.80, -0.45 + 1.08 * u)
	_solve("upperarml", "forearml", palm, beside_lap, elbow, 1.0, "l")
	var d := skeleton.to_local(point) - _pose("head").origin
	var yaw := twist + clampf(fposmod(atan2(d.x, d.z), TAU) - twist, 0.0, 1.38) * u
	var pitch := clampf(atan2(eyes().y - point.y, Vector2(d.x, d.z).length()), -0.29, 0.33) * u
	_rotate("neck", Quaternion(Vector3.UP, lerpf(twist, yaw, 0.46)) * Quaternion(Vector3.RIGHT, lerpf(_lean, pitch, 0.48)))
	_rotate("head", Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch + 0.025 * sin(clock * 4.5) * u) * Quaternion(Vector3.BACK, 0.06 * u))
	_warmth = u
	_expression()


func look(point: Vector3, warmth: float, tilt := 0.0, nod := 0.0) -> void:
	var d := skeleton.to_local(point) - _pose("head").origin
	# The pivot sits below both eyes. Aim from the eyes even at child height.
	var yaw := clampf(atan2(d.x, d.z), -1.09, 1.09)
	var eye_height := EYES.y - _rest("head").origin.y
	var pitch := atan2(-d.y, Vector2(d.x, d.z).length()) + asin(clampf(eye_height / maxf(d.length(), 0.2), 0.0, 0.70))
	pitch = clampf(pitch + nod, _lean * 0.65 - 0.48, _lean + 0.91)
	var roll := clampf(tilt, -0.28, 0.28)
	var neck := Quaternion(Vector3.UP, yaw * 0.32) * Quaternion(Vector3.RIGHT, lerpf(_lean, pitch, 0.38))
	_rotate("neck", neck * Quaternion(Vector3.BACK, roll * 0.3))
	_rotate("head", Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch) * Quaternion(Vector3.BACK, roll))
	_warmth = clampf(warmth, 0.0, 1.0)
	_expression()


# The studio farewell starts a reach even before a particular child hand
# target exists. If the hands meet, use reach("l", ...) afterwards.
func goodbye(amount: float) -> void:
	var weight := clampf(amount, 0.0, 1.0)
	var upper := Quaternion(Vector3.BACK, deg_to_rad(16.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(11.0))
	var lower := Quaternion(Vector3.BACK, deg_to_rad(34.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(24.0))
	var palm := Quaternion(Vector3.BACK, deg_to_rad(39.0)) * Quaternion(Vector3.UP, deg_to_rad(35.0))
	_rotate("upperarml", upper, weight)
	_rotate("forearml", lower, weight)
	_rotate("cuffl", upper.slerp(lower, 0.63), weight)
	_rotate("handl", palm * Quaternion(Vector3.RIGHT, deg_to_rad(30.0)), weight)


func reach(side: String, point: Vector3, amount: float, elbow_pole := Vector3.ZERO) -> void:
	if amount <= 0.0:
		return
	var s := 1.0 if side == "l" else -1.0
	var palm := _rest("hand"+side) * GRIP
	if elbow_pole == Vector3.ZERO:
		elbow_pole = Vector3(s * 0.64, -0.80, -0.45)
	_solve("upperarm"+side, "forearm"+side, palm, skeleton.to_local(point),
		elbow_pole, clampf(amount, 0.0, 1.0), side)

## The first request gets one raised finger. The second gets a gentle pat
## when Chibi is within reach, or a hand to her heart while Chibi is farther away.
func answer_tug(number: int, child_head: Vector3, age: float) -> void:
	if age < 0.0 or age >= 1.6 or number < 1 or number > 2:
		return
	var weight := smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(1.10, 1.6, age))
	if weight <= 0.0:
		return
	var head := _pose("head")
	var resting_gaze := skeleton.to_global(head.origin + head.basis.orthonormalized() * Vector3.BACK * 1.5)
	look(resting_gaze.lerp(child_head, weight), lerpf(0.55, 0.92, weight),
		(-0.07 if number == 1 else 0.10) * weight, (-0.07 if number == 2 else 0.0) * weight)
	if number == 1:
		# Keep the finger beside the face, clear of the eyes.
		reach("l", actor.to_global(Vector3(0.27, 1.25, 0.31)), weight)
		_raise_index(weight)
		return
	var shoulder := skeleton.to_global(_pose("upperarml").origin)
	var arm_length := _rest("upperarml").origin.distance_to(_rest("forearml").origin) \
		+ _rest("forearml").origin.distance_to(_rest("handl").origin)
	var target := actor.to_global(Vector3(0.14, 1.10, 0.18))
	if shoulder.distance_to(child_head) < arm_length * 0.96:
		# Lift and settle the palm on the crown with a small, soft stroke.
		target = child_head + Vector3.UP * (0.025 * sin(PI * clampf(age / 0.8, 0.0, 1.0)))
	reach("l", target, weight)

func _raise_index(weight: float) -> void:
	if weight <= 0.0:
		return
	var direction := (_pose("index02l").origin - _pose("index01l").origin).normalized()
	if direction.length_squared() < 0.5:
		return
	var hand_q := (_pose("handl").basis.get_rotation_quaternion() \
		* _rest("handl").basis.get_rotation_quaternion().inverse()).normalized()
	_rotate("handl", Quaternion(direction, Vector3.UP) * hand_q, weight)
	# The other three fingers and thumb fold in the hand's current frame.
	hand_q = (_pose("handl").basis.get_rotation_quaternion() \
		* _rest("handl").basis.get_rotation_quaternion().inverse()).normalized()
	for i in range(1, DIGITS.size()):
		_rotate(DIGITS[i] + "01l", hand_q * INK_FINGERS[2 * i], weight)
		_rotate(DIGITS[i] + "02l", hand_q * INK_FINGERS[2 * i + 1], weight)
	for i in 2:
		_rotate("thumb0%dl" % (i + 1), hand_q * INK_THUMB[i], weight)


# The left hand is fitted to the studio pen in two poses. The barrel
# rests on the table first, then rolls into the crook of the thumb.
# Rotations are rest-relative, in the pen frame for the wrist and the
# wrist frame for each finger. Both sets use the same four curled fingers.
const PICK_HAND := Quaternion(-0.34053413, -0.75958839, 0.20857768, 0.51337836)
const INK_HAND := Quaternion(-0.74665649, -0.45209574, -0.01450047, 0.48775328)
const PICK_THUMB := [
	Quaternion(0.16746352, -0.06557094, -0.04186264, 0.98280412),
	Quaternion(0.22435393, 0.20539505, -0.17157924, 0.93703722)]
const INK_THUMB := [
	Quaternion(0.18493673, -0.09454571, -0.06527429, 0.97601167),
	Quaternion(0.25005493, 0.11456952, -0.20451469, 0.93942541)]
const INK_FINGERS := [
	Quaternion(0.02886114, 0.00028044, -0.09899572, 0.99466919),
	Quaternion(0.19776172, -0.00131344, -0.62573821, 0.75454640),
	Quaternion(0.10622891, 0.00914529, -0.39731670, 0.91146652),
	Quaternion(0.22301481, -0.00161611, -0.76863653, 0.59954955),
	Quaternion(0.11482633, 0.01819379, -0.46533236, 0.87746777),
	Quaternion(0.21842810, 0.00090890, -0.80464085, 0.55212449),
	Quaternion(0.12638359, 0.01597522, -0.48377397, 0.86587224),
	Quaternion(0.21538953, 0.00379796, -0.77547444, 0.59349164)]


# Follow the existing pen, never the other way round. Its drawn tip
# stays on the paper while the elbow opens out clear of the table edge.
func write(pen: Transform3D, amount: float) -> void:
	var weight := clampf(amount, 0.0, 1.0)
	if weight <= 0.0:
		return
	var local := skeleton.global_transform.affine_inverse() * pen
	var tilt := clampf(-local.basis.z.y / sin(0.7), 0.0, 1.0)
	var turn := PICK_HAND.slerp(INK_HAND, tilt)
	var palm := (local.basis.orthonormalized().get_rotation_quaternion() * turn).normalized()
	# Calibrated nib-to-wrist offsets in the hand frame. Interpolate there
	# so the fingers travel in an arc when the pen is lifted and put down.
	var span := Vector3(-0.00647, 0.14505, 0.00196).lerp(Vector3(0.00214, 0.13940, 0.01430), tilt)
	var wrist := local * Vector3(0, 0.007, 0.072) + palm * span
	wrist.y += 0.065 * sin(PI * weight)
	_solve("upperarml", "forearml", _rest("handl").origin, wrist,
		Vector3(1.0, 0.22, -0.45), weight, "l")
	_rotate("handl", palm, weight)
	# As the shaft rolls, the pads travel around its surface. A straight
	# blend of the two grips would cut across the middle of the barrel.
	var roll := sin(PI * tilt)
	var thumb := palm * Quaternion.IDENTITY.slerp(Quaternion(0.11610874, -0.02843717, -0.01793447, 0.99266734), roll)
	var index := palm * Quaternion.IDENTITY.slerp(Quaternion(0.01589585, 0.02233550, -0.06319730, 0.99762445), roll * (1.0 - tilt))
	for i in DIGITS.size():
		var base := index if i == 0 else palm
		_rotate(DIGITS[i] + "01l", base * INK_FINGERS[2 * i], weight)
		_rotate(DIGITS[i] + "02l", base * INK_FINGERS[2 * i + 1], weight)
	for i in 2:
		var finger: Quaternion = PICK_THUMB[i].slerp(INK_THUMB[i], tilt)
		_rotate("thumb0%dl"%(i + 1), thumb * finger, weight)


func socket(side: String) -> Transform3D:
	return skeleton.global_transform * _pose("hand"+side).translated_local(GRIP)


func hand(side: String) -> Vector3:
	return socket(side).origin


func eyes() -> Vector3:
	return _point("head", EYES)


func work_socket() -> Transform3D:
	return skeleton.global_transform * _pose("workgripr")


# Existing lunch props lie flat on their bottom face at rest. Convert their
# pivots to the measured work grip. The scene owns and hides these props.
func binder() -> Transform3D:
	var q := Quaternion(0.08268483, -0.70211763, -0.22389893, -0.67086759)
	return work_socket() * Transform3D(Basis(q.normalized()), Vector3(0.02244970, -0.11201561, 0.03852126))


func phone() -> Transform3D:
	var q := Quaternion(0.05478210, -0.61512595, -0.23230677, -0.75143366)
	return work_socket() * Transform3D(Basis(q.normalized()), Vector3(-0.00180192, -0.07530035, -0.00297367))
