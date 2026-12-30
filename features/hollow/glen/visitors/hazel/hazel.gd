extends Node3D
## Hazel is a visitor in route-local space. +Z is forward, the origin is the ground.
## Movement and story state belong to the caller. All poses can be sampled directly.

const FORMS = preload("res://features/hollow/glen/visitors/hazel/forms.gd")
const KEEPSAKES = preload("res://features/hollow/glen/visitors/hazel/keepsakes.gd")
const COAT = preload("res://features/hollow/glen/visitors/hazel/coat.gdshader")
const PARCEL_GRIP := 0.087
const ACORN_GRIP := 0.050
const FRONT_LENGTHS := Vector2(0.165, 0.165)
const HIND_LENGTHS := Vector2(0.195, 0.170)

var _f := FORMS.new()
var _items := KEEPSAKES.new()
var _animal: Node3D
var _body: Node3D
var _head: Node3D
var _tail: Node3D
var _face_mat: ShaderMaterial
var _body_shadow: MeshInstance3D
var _paw_shadows: Array[MeshInstance3D] = []
var _shadow_mat: StandardMaterial3D
var _mouth_sides: Array[Node3D] = []
var _ears: Array[Node3D] = []
var _limbs: Array[Dictionary] = []
var _paws: Array[Vector3] = []
var _parcel: Node3D
var _acorn: Node3D
var _cache: Node3D
var _flap: Node3D
var _parcel_rest := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.040, 0.36))
var _acorn_rest := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.038, 0.36))
var _watch := Vector3.INF
var _target := Vector3.INF
var _cache_frame := Transform3D.IDENTITY
var _action := "idle"
var _progress := 0.0
var _clock := 0.0
var _stride := 0.0
var _speed := 0.0
var _built := false
var _cover := 0.0
var _parcel_show := false
var _acorn_show := false
var _cache_show := false
var _guest_show := true

func _coat(dye: Color, tip: Color, bib: float, swept := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = COAT
	mat.set_shader_parameter("dye", dye)
	mat.set_shader_parameter("tip", tip)
	mat.set_shader_parameter("cream", Color("dbba8c"))
	mat.set_shader_parameter("bib", bib)
	mat.set_shader_parameter("swept", swept)
	return mat

func setup() -> void:
	if _built:
		return
	_built = true
	var russet := _coat(Color("694330"), Color("a76540"), 0.92)
	var head_coat := _coat(Color("754934"), Color("b47b50"), 0.28)
	_face_mat = _coat(Color("754934"), Color("b47b50"), 0.28)
	_face_mat.set_shader_parameter("face", true)
	_face_mat.set_shader_parameter("socket_tint", Color("76503b"))
	_face_mat.set_shader_parameter("lid_tint", Color("694732"))
	_face_mat.set_shader_parameter("iris_dark", Color("48301f"))
	_face_mat.set_shader_parameter("iris_light", Color("705333"))
	_face_mat.set_shader_parameter("pupil_tint", Color("241b16"))
	var plume := _coat(Color("69402e"), Color("a9633c"), 0.0, true)
	var limb_coat := _coat(Color("694330"), Color("a76540"), 0.16)
	var dark := _f.material(Color("704632"), 0.82)
	var nose_mat := _f.material(Color("88503c"), 0.47)
	var inner := _f.material(Color("a36450"), 0.79)
	var whisker := _f.material(Color("a47c59"), 0.82)
	var pad := _f.material(Color("8e5944"), 0.78)
	_animal = _f.pivot(self, Vector3.ZERO)
	_animal.visible = _guest_show
	_body = _f.pivot(_animal, Vector3.ZERO)
	# The breast is painted into this surface, without a second intersecting ball.
	_f.oval(_body, Vector3.ZERO, Vector3(0.178, 0.200, 0.250), russet)
	_tail = _f.pivot(_body, Vector3(0.0, 0.012, -0.185))
	_f.tail(_tail, [Vector3.ZERO, Vector3(0.0, 0.045, -0.120), Vector3(0.0, 0.180, -0.235), Vector3(0.0, 0.340, -0.235), Vector3(0.0, 0.460, -0.145), Vector3(0.0, 0.490, -0.030), Vector3(0.0, 0.430, 0.040)], [0.042, 0.095, 0.132, 0.142, 0.129, 0.080, 0.003], [0.035, 0.085, 0.138, 0.159, 0.147, 0.088, 0.003], plume)
	_head = _f.pivot(_body, Vector3(0.0, 0.151, 0.205))
	_sculpt_head()
	for side: float in [-1.0, 1.0]:
		# The eyes are painted on the curved skull by the face material.
		var mouth := _f.pivot(_head, Vector3(0.0, -0.057, 0.200))
		_mouth_sides.append(mouth)
		_f.tube(mouth, [Vector3.ZERO, Vector3(side * 0.009, -0.001, 0.001), Vector3(side * 0.020, -0.001, -0.001)], [0.0025, 0.0020, 0.0006], dark, 5, 3)
		var ear := _f.pivot(_head, Vector3(side * 0.092, 0.092, -0.020))
		ear.rotation.z = -side * 0.14
		_ears.append(ear)
		_f.tail(ear, [Vector3.ZERO, Vector3(0.0, 0.048, 0.0), Vector3(side * 0.008, 0.098, -0.008), Vector3(side * 0.018, 0.136, -0.016)], [0.031, 0.041, 0.022, 0.001], [0.022, 0.025, 0.015, 0.001], head_coat)
		var lining := _f.oval(ear, Vector3(side * 0.001, 0.055, 0.017), Vector3(0.026, 0.048, 0.010), inner)
		lining.rotation.z = -side * 0.11
		for j in range(3):
			var y := -0.047 + float(j) * 0.014
			var fan := float(j)-1.0
			var hair := _f.tube(_head, [Vector3(side*0.052,y,0.185),
				Vector3(side*0.115,y+0.012+fan*0.006,0.186),
				Vector3(side*(0.211+0.010*j),y+fan*0.025+0.006,0.148)],
				[0.00155,0.0011,0.00042],whisker,8,8)
			hair.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var nose_mesh := _f.oval(_head,Vector3(0.0,-0.023,0.198),Vector3(0.025,0.017,0.016),nose_mat)
	nose_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var philtrum := _f.tube(_head,[Vector3(0.0,-0.036,0.207),Vector3(0.0,-0.049,0.204),
		Vector3(0.0,-0.057,0.200)],[0.0018,0.0015,0.0010],dark,7,5)
	philtrum.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in range(4):
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var upper := _f.oval(_animal, Vector3.ZERO, Vector3.ONE * 0.05, limb_coat)
		var lower := _f.oval(_animal, Vector3.ZERO, Vector3.ONE * 0.04, limb_coat)
		var paw := _f.pivot(_animal, Vector3.ZERO)
		var size := Vector3(0.029, 0.025, 0.043) if front else Vector3(0.050, 0.036, 0.078)
		if front:
			_f.forepaw(paw,size,limb_coat)
		else:
			_f.oval(paw,Vector3.ZERO,size,limb_coat)
		_f.oval(paw, Vector3(0.0, -size.y * 0.70, 0.0), Vector3(size.x * 0.55, 0.006, size.z * 0.39), pad)
		_limbs.append({"upper": upper, "lower": lower, "paw": paw, "side": side, "front": front})
	_make_shadows()
	_parcel = _items.make_parcel(self)
	_acorn = _items.make_acorn(self)
	var cache_nodes := _items.make_cache(self)
	_cache = cache_nodes.root
	_flap = cache_nodes.flap
	_cache.transform = _cache_frame
	_parcel.visible = _parcel_show
	_acorn.visible = _acorn_show
	_cache.visible = _cache_show
	_pose()

func _skull_point(phi: float, a: float) -> Vector3:
	var p := Vector3(sin(phi)*cos(a),cos(phi),sin(phi)*sin(a))
	var cheek := exp(-pow((p.y+0.31)/0.46,2.0))
	var crown := smoothstep(0.32,0.97,p.y)
	p.x *= 0.96+0.10*cheek-0.07*crown
	# A broad muzzle grows out of the skull and falls gently into the cheeks.
	var muzzle := exp(-pow(absf(p.x)/0.68,4.0)-pow((p.y+0.37)/0.40,2.0))
	p.z += 0.24*muzzle*smoothstep(0.10,0.65,p.z)
	return p

func _sculpt_head() -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(_face_mat)
	const ROWS := 40
	const SIDES := 56
	for i in range(ROWS+1):
		var phi := PI*float(i)/ROWS
		for j in range(SIDES+1):
			# Put the seam at the back of the head.
			var a := -PI*0.5+TAU*float(j)/SIDES
			var da := _skull_point(phi,a+0.001)-_skull_point(phi,a-0.001)
			var dp := _skull_point(minf(PI,phi+0.001),a)-_skull_point(maxf(0.0,phi-0.001),a)
			var n := da.cross(dp).normalized()
			if i == 0:
				n=Vector3.UP
			elif i == ROWS:
				n=Vector3.DOWN
			s.set_normal(n)
			s.set_uv(Vector2(float(j)/SIDES,float(i)/ROWS))
			s.add_vertex(_skull_point(phi,a))
		if i:
			for j in range(SIDES):
				var k := (i-1)*(SIDES+1)+j
				# Godot's front faces use clockwise winding. The finite-
				# difference normals above point outward.
				for index: int in [k,k+SIDES+1,k+1,k+1,k+SIDES+1,k+SIDES+2]:
					s.add_index(index)
	var sculpt := MeshInstance3D.new()
	sculpt.mesh=s.commit()
	# A tiny skull can shadow itself at the shadow-map texel scale, leaving
	# hard triangles across the muzzle. The body and ears still cast shadows.
	sculpt.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head.add_child(sculpt)
	sculpt.scale=Vector3(0.172,0.151,0.170)

func _make_shadows() -> void:
	# Soft contact only. The leaf litter and scene lights still supply cast shadows.
	var gradient := Gradient.new()
	gradient.offsets=PackedFloat32Array([0.0,0.42,0.76,1.0])
	gradient.colors=PackedColorArray([
		Color(0.075,0.040,0.022,0.30),Color(0.075,0.040,0.022,0.21),
		Color(0.075,0.040,0.022,0.065),Color(0.075,0.040,0.022,0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient=gradient
	tex.width=64
	tex.height=64
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(0.5,0.5)
	tex.fill_to=Vector2(1.0,0.5)
	_shadow_mat=StandardMaterial3D.new()
	_shadow_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture=tex
	_shadow_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	var plane := PlaneMesh.new()
	plane.size=Vector2(2.0,2.0)
	_body_shadow=_shadow_plane(plane)
	for i in range(4):
		_paw_shadows.append(_shadow_plane(plane))

func _shadow_plane(plane: PlaneMesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh=plane
	node.material_override=_shadow_mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_animal.add_child(node)
	return node

func watch(local_target: Vector3) -> void:
	_watch = local_target

func act(action: String, progress: float, target: Vector3 = Vector3.INF) -> void:
	_action = action
	_progress = clampf(progress, 0.0, 1.0)
	_target = target
	if _built:
		_pose()

func advance(delta: float, _hour: float, speed: float = 0.0) -> void:
	if not _built:
		return
	_clock += maxf(delta, 0.0)
	_speed = clampf(speed, 0.0, 1.0)
	_stride = fposmod(_stride + maxf(delta, 0.0) * _speed * 2.65, 1.0)
	_pose()

func cache(at: Vector3) -> void:
	cache_at(Transform3D(Basis.IDENTITY, at))

func cache_at(frame: Transform3D) -> void:
	_cache_frame = frame
	_acorn_rest = frame * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.038, 0.0))
	if _built:
		_cache.transform = frame
		_pose_items()

func parcel_at(frame: Transform3D) -> void:
	_parcel_rest = frame
	if _built:
		_pose_items()

func acorn_at(frame: Transform3D) -> void:
	_acorn_rest = frame
	if _built:
		_pose_items()

func cache_cover(value: float) -> void:
	_cover = clampf(value, 0.0, 1.0)
	if _built:
		_flap.rotation.x = -1.72 * _cover

func ribbon(tint: Color) -> void:
	_items.ribbon(tint)

func show_parcel(value: bool) -> void:
	_parcel_show = value
	if _built:
		_parcel.visible = value

func show_acorn(value: bool) -> void:
	_acorn_show = value
	if _built:
		_acorn.visible = value

func show_cache(value: bool) -> void:
	_cache_show = value
	if _built:
		_cache.visible = value

func show_guest(value: bool) -> void:
	_guest_show = value
	if _built:
		_animal.visible = value

func parcel_frame() -> Transform3D:
	return _parcel.transform if _built else _parcel_rest

func acorn_frame() -> Transform3D:
	return _acorn.transform if _built else _acorn_rest

func head() -> Vector3:
	return _body.transform * _head.transform * Vector3.ZERO if _built else Vector3(0.0, 0.40, 0.16)

func nose() -> Vector3:
	return _body.transform * _head.transform * Vector3(0.0, -0.023, 0.201) if _built else head()

func tail_tip() -> Vector3:
	return _body.transform * _tail.transform * Vector3(0.0, 0.430, 0.040) if _built else Vector3.ZERO

func paws() -> Array[Vector3]:
	return _paws.duplicate()

func can_reach(point: Vector3, side: float) -> bool:
	# Front paw reach, before IK clamping. Side is negative for left.
	if not _built:
		return false
	var shoulder: Vector3 = _body.transform * Vector3(-0.110 if side < 0.0 else 0.110, 0.015, 0.141)
	return shoulder.distance_to(point) <= FRONT_LENGTHS.x + FRONT_LENGTHS.y - 0.0001

func _pose() -> void:
	var p := _progress
	var pulse := sin(PI * p)
	var crouch := 0.0
	if _action == "crouch" or _action == "dig" and p < 0.22:
		crouch = smoothstep(0.0, 1.0 if _action == "crouch" else 0.22, p)
	elif _action == "dig":
		crouch = 1.0
	elif _action == "find" or _action == "recover":
		crouch = 1.0 - smoothstep(0.30 if _action == "find" else 0.0, 1.0, p)
	elif _action == "lift":
		crouch = 1.0 - smoothstep(0.30, 0.95, p)
	elif _action == "set":
		crouch = smoothstep(0.10, 0.85, p)
	var gait := TAU * _stride
	var beat := gait - TAU * 0.195
	var hop := (0.5 - 0.5 * cos(beat * 2.0)) * 0.038 * _speed
	_body.position = Vector3(0.0, 0.248 - 0.058 * crouch + hop + 0.004 * sin(_clock * 3.2), -0.045 + 0.015 * crouch)
	var gaze := _target if _target.is_finite() else _watch
	var lead_side := 1.0 if not gaze.is_finite() or gaze.x >= 0.0 else -1.0
	_body.rotation = Vector3(0.56 * crouch + 0.15 * sin(beat) * _speed, 0.035 * cos(gait) * _speed + (lead_side * 0.24 * pulse if _action == "lead" else 0.0), 0.035 * sin(gait) * _speed)
	_body_shadow.position=Vector3(_body.position.x,0.005,_body.position.z+0.012)
	_body_shadow.rotation.y=_body.rotation.y
	_body_shadow.scale=Vector3(0.202,1.0,0.304)
	var yaw := 0.0
	var pitch := 0.0
	if gaze.is_finite():
		var local: Vector3 = _body.transform.affine_inverse() * gaze - _head.position
		var limit := 1.18 if _action == "lead" else 0.93
		yaw = clampf(atan2(local.x, local.z), -limit, limit)
		pitch = clampf(-atan2(local.y, maxf(Vector2(local.x, local.z).length(), 0.05)), -0.42, 0.42)
	if _action == "lead" and not gaze.is_finite():
		yaw = 1.05 * pulse
	if _action == "sniff" or _action == "dig" or _action == "find":
		pitch += 0.13 * pulse * sin(_clock * 14.0)
	if _action == "greet":
		pitch -= 0.10 * pulse
	_head.rotation = Vector3(pitch, yaw, 0.16 * pulse if _action == "greet" else 0.025 * sin(_clock * 2.2))
	var blink_phase := fposmod(_clock + 0.74, 4.65)
	var blink := smoothstep(0.0, 0.095, blink_phase) * (1.0 - smoothstep(0.095, 0.20, blink_phase))
	# Keep a watching eye on the acorn while the paws close around it.
	if _action=="find" or _action=="lift":
		blink *= 1.0-0.92*smoothstep(0.12,0.35,p)*(1.0-smoothstep(0.78,1.0,p))
	_face_mat.set_shader_parameter("eye_open", 1.0 - 0.96 * blink)
	_face_mat.set_shader_parameter("eye_look", Vector2(clampf(yaw * 0.12,-0.12,0.12),clampf(-pitch * 0.10,-0.08,0.08)))
	var smile := 0.0
	if _action == "lift":
		smile = smoothstep(0.24,0.72,p)
	elif _action == "carry":
		smile = 1.0
	elif _action == "set":
		smile = 1.0 - smoothstep(0.62,0.98,p)
	elif _action == "greet":
		smile = 0.65 * pulse
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		_mouth_sides[i].rotation.z = side * 0.30 * smile
		var twitch := pow(maxf(0.0, sin(_clock * (2.1 + 0.21 * i) + i * 2.4)), 20.0)
		_ears[i].rotation.x = -0.13 * twitch + 0.06 * sin(_clock * 2.0 + i)
	_tail.rotation = Vector3(0.055 * sin(_clock * 2.3) + 0.11 * sin(gait * 2.0) * _speed, 0.14 * sin(_clock * 1.7) + (0.36 * pulse if _action == "greet" else 0.0), 0.06 * sin(_clock * 1.9))
	_pose_items()
	_paws.clear()
	for i in range(4):
		var limb: Dictionary = _limbs[i]
		var side: float = limb.side
		var front: bool = limb.front
		var shoulder: Vector3 = _body.transform * Vector3(side * (0.110 if front else 0.121), 0.015 if front else -0.012, 0.141 if front else -0.146)
		var foot := _gait_foot(i, side, front)
		if front:
			foot = _hand_target(i, side, foot, pulse)
		var lengths := FRONT_LENGTHS if front else HIND_LENGTHS
		var pole := Vector3(side * 0.45, 0.0, -1.0 if front else 1.0)
		var reached := _solve(limb, shoulder, foot, lengths, pole)
		var paw: Node3D = limb.paw
		var phase := fposmod(_stride + [0.0, 0.085, 0.49, 0.575][i], 1.0)
		var tuck := sin(PI * (phase - 0.39) / 0.61) * _speed if phase >= 0.39 else 0.0
		var hold := _hand_weight() if front else 0.0
		var grip_turn := 0.42 if _action=="find" or _action=="carry_acorn" else 0.90
		paw.rotation = Vector3(0.28 * tuck * (1.0 - hold) - 0.12 * hold, -side * grip_turn * hold, 0.0)
		if _action == "greet" and i == 1:
			paw.rotation = Vector3(-0.38 * pulse, 0.0, 0.24 * sin(p * TAU * 2.0) * pulse)
		_paws.append(reached)
		var contact := 1.0-smoothstep(0.042,0.145,reached.y)
		var shade: MeshInstance3D = _paw_shadows[i]
		shade.visible=contact>0.02
		shade.position=Vector3(reached.x,0.007,reached.z)
		shade.rotation.y=paw.rotation.y
		var radius := sqrt(maxf(0.0,contact))
		shade.scale=Vector3((0.041 if front else 0.055)*maxf(radius,0.001),1.0,
			(0.063 if front else 0.085)*maxf(radius,0.001))

func _gait_foot(i: int, side: float, front: bool) -> Vector3:
	var phase := fposmod(_stride + [0.0, 0.085, 0.49, 0.575][i], 1.0)
	var z := 0.158 if front else -0.197
	var y := 0.029 if front else 0.036
	var offset := 0.0
	if phase < 0.39:
		offset = lerpf(0.082, -0.082, phase / 0.39)
	else:
		var swing := (phase - 0.39) / 0.61
		offset = lerpf(-0.082, 0.082, smoothstep(0.0, 1.0, swing))
		y += 0.103 * sin(PI * swing) * _speed
	return Vector3(side * (0.112 if front else 0.126), y, z + offset * _speed)

func _pose_items() -> void:
	_flap.rotation.x = -1.72 * _cover
	var p := smoothstep(0.0, 1.0, _progress)
	var held: Transform3D = _body.transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.045, 0.328))
	var parcel_mix := 0.0
	var acorn_mix := 0.0
	if _action == "lift":
		parcel_mix = p
	elif _action == "set":
		parcel_mix = 1.0 - p
	elif _action == "carry":
		parcel_mix = 1.0
	elif _action == "find":
		acorn_mix = smoothstep(0.28, 1.0, _progress)
	elif _action == "carry_acorn":
		acorn_mix = 1.0
	_parcel.transform = _parcel_rest.interpolate_with(held, parcel_mix)
	var held_acorn := held
	held_acorn.basis = held.basis * Basis(Vector3.RIGHT, 0.45)
	_acorn.transform = _acorn_rest.interpolate_with(held_acorn, acorn_mix)
	if _action == "dig":
		cache_cover(smoothstep(0.05, 0.90, _progress))
	elif _action == "find" or _action == "carry_acorn":
		cache_cover(1.0)

func _hand_target(i: int, side: float, foot: Vector3, pulse: float) -> Vector3:
	if _action == "lift" or _action == "set" or _action == "carry":
		var contact := _parcel.transform * Vector3(side * PARCEL_GRIP, 0.0, 0.0)
		return foot.lerp(contact, _hand_weight())
	if _action == "find" or _action == "carry_acorn":
		var contact := _acorn.transform * Vector3(side * ACORN_GRIP, 0.0, 0.0)
		return foot.lerp(contact, _hand_weight())
	if _action == "dig":
		var scratch := 0.5 + 0.5 * sin(_progress * TAU * 4.0 + float(i) * PI)
		var spot: Vector3 = _cache_frame * Vector3(side * 0.037, 0.030, 0.030 + 0.075 * scratch)
		return foot.lerp(spot, pulse)
	if _action == "greet" and i == 1:
		var cheek: Vector3 = _body.transform * Vector3(0.115, 0.055, 0.155)
		cheek.x += 0.012 * sin(_progress * TAU * 2.0) * pulse
		return foot.lerp(cheek, pulse)
	return foot

func _hand_weight() -> float:
	if _action == "carry" or _action == "carry_acorn":
		return 1.0
	if _action == "lift":
		return smoothstep(0.0, 0.22, _progress)
	if _action == "set":
		return 1.0 - smoothstep(0.78, 1.0, _progress)
	if _action == "find":
		return smoothstep(0.0, 0.28, _progress)
	return 0.0

func _solve(limb: Dictionary, a: Vector3, goal: Vector3, lengths: Vector2, pole: Vector3) -> Vector3:
	var dir := goal - a
	var raw := dir.length()
	dir = dir / raw if raw > 0.0001 else Vector3.DOWN
	var d := clampf(raw, absf(lengths.x - lengths.y) + 0.0001, lengths.x + lengths.y - 0.0001)
	var along := (lengths.x * lengths.x - lengths.y * lengths.y + d * d) / (2.0 * d)
	var bend := sqrt(maxf(0.0, lengths.x * lengths.x - along * along))
	var normal := pole.slide(dir).normalized()
	if normal.length_squared() < 0.1:
		normal = Vector3.RIGHT.slide(dir).normalized()
	var knee := a + dir * along + normal * bend
	var end := a + dir * d
	var front: bool = limb.front
	# Broad proximal forms overlap the torso and narrow gradually to the paw.
	_segment(limb.upper, a, knee, 0.055 if front else 0.082)
	_segment(limb.lower, knee, end, 0.038 if front else 0.048)
	var paw: Node3D = limb.paw
	paw.position = end
	return end

func _segment(node: MeshInstance3D, a: Vector3, b: Vector3, radius: float) -> void:
	var axis := b - a
	node.position = (a + b) * 0.5
	node.quaternion = Quaternion(Vector3.UP, axis.normalized())
	node.scale = Vector3(radius, axis.length() * 0.5 + radius * 0.65, radius)
