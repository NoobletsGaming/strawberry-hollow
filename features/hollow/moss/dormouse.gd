extends Node3D
## The route carries the whole animal from the stump to the moss. The feet
## stay on its local plane. Camera and visitors can use the live markers.
const SHAPES := preload("res://features/hollow/moss/mouse/shapes.gd")
const NAP := preload("res://features/hollow/moss/mouse/nap.gdshader")
const GLASS := preload("res://features/hollow/moss/mouse/eyes.gdshader")
const CONTACT := preload("res://features/hollow/contact.gdshader")
const TAIL := [
	Vector4(-0.08, 0.126, -0.152, 0.039), Vector4(0.131, 0.128, -0.215, 0.067),
	Vector4(0.277, 0.168, -0.151, 0.084), Vector4(0.336, 0.166, -0.037, 0.092),
	Vector4(0.331, 0.136, 0.064, 0.090), Vector4(0.290, 0.099, 0.147, 0.082),
	Vector4(0.211, 0.075, 0.202, 0.064), Vector4(0.151, 0.056, 0.22, 0.039),
	Vector4(0.112, 0.047, 0.216, 0.015), Vector4(0.099, 0.048, 0.215, 0.001),
]

var eyes: Marker3D
var sleeping_twitch := Callable()
var grip: Marker3D
var _root: Node3D
var _body: Node3D
var _head: Node3D
var _nose: Node3D
var _smile: Node3D
var _ears: Array[Node3D] = []
var _orbs: Array[Node3D] = []
var _lids: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _brushes: Array[Node3D] = []
var _tail: ShaderMaterial
var _iris: ShaderMaterial
var _round := SphereMesh.new()
var _time := 0.0
var _look := Vector2.ZERO

func setup() -> void:
	if _root:
		reset()
	_round.radial_segments = 24
	_round.rings = 13
	var forms := SHAPES.new()
	_root = _pivot(self, Vector3.ZERO)
	_shadow()
	_body = _piece(_root, forms.body(), _fur("a9582b", "f4d49b", 2))
	_head = _pivot(_root, Vector3.ZERO)
	_piece(_head, forms.head(), _fur("b86430", "f5d6a1", 1))
	_tail = _fur("a45229", "d88b43", 4)
	_piece(_root, forms.curl(TAIL, 24, 5), _tail)
	_face(forms)
	_paws(forms)
	advance(0.0, &"perch", 0.0, to_global(Vector3(0, 0.43, 1.0)))

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func _piece(parent: Node3D, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = surface
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

func _bean(parent: Node3D, at: Vector3, size: Vector3, surface: Material) -> Node3D:
	var item := _piece(parent, _round, surface)
	item.position = at
	item.scale = size * 2.0
	return item

func _fur(shade: String, trim := "ffe5ad", panel := 0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = NAP
	mat.set_shader_parameter(&"coat", Color(shade))
	mat.set_shader_parameter(&"lining", Color(trim))
	mat.set_shader_parameter(&"panel", panel)
	return mat

func _plain(tint: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

func _shadow() -> void:
	var floor_patch := PlaneMesh.new()
	floor_patch.size = Vector2(0.91, 0.66)
	var shade := ShaderMaterial.new()
	shade.shader = CONTACT
	shade.set_shader_parameter(&"strength", 0.68)
	_piece(_root, floor_patch, shade).position = Vector3(0.041, 0.004, 0.006)

func _face(forms: SHAPES) -> void:
	eyes = Marker3D.new()
	eyes.name = "Eyes"
	_head.add_child(eyes)
	eyes.position = Vector3(0, 0.013, 0.151)
	_nose = _piece(_head, forms.nose(), _fur("bb582e"))
	_bean(_nose, Vector3(-0.006, 0.006, 0.013), Vector3(0.004, 0.002, 0.002), _plain("ffcd98"))
	_smile = _pivot(_head, Vector3(0, -0.05, 0))
	_iris = ShaderMaterial.new()
	_iris.shader = GLASS
	var ear := forms.ear()
	var inner := _fur("c66d31", "f3aa74", 3)
	var lash := _plain("402016")
	var lip := _plain("723419")
	var thread := _plain("ffe0aa")
	for side: float in [-1.0, 1.0]:
		var hinge := _pivot(_head, Vector3(side * 0.129, 0.084, -0.021))
		_ears.append(hinge)
		_piece(hinge, ear, inner).position = Vector3(side * 0.045, 0.042, 0.0)
		var centre := forms.cheek(side * 0.086, 0.013)
		var eye := _pivot(_head, centre - Vector3.BACK * 0.004)
		eye.rotation.y = side * 0.37
		_orbs.append(eye)
		_bean(eye, Vector3.ZERO, Vector3(0.034, 0.037, 0.025), _iris)
		# A complete eye changes to one uninterrupted, relaxed arc.
		var line: Array[Vector4] = []
		for j in 7:
			var t := j / 6.0
			var v := forms.cheek(side * lerpf(0.055, 0.121, t), 0.015 + 0.003 * t - 0.011 * sin(PI * t))
			line.append(Vector4(v.x, v.y, v.z + 0.003, 0.001 + 0.0049 * sin(PI * t)))
		_lids.append(_piece(_head, forms.curl(line), lash))
		var grin: Array[Vector4] = []
		for j in 7:
			var t := j / 6.0
			var v := forms.cheek(side * 0.043 * t, -0.050 - 0.011 * sin(PI * t) + 0.004 * t)
			grin.append(Vector4(v.x, v.y + 0.05, v.z + 0.003, 0.0034 - 0.0026 * t * t * t * t))
		_piece(_smile, forms.curl(grin), lip)
		_whiskers(forms, side, thread)

func _whiskers(forms: SHAPES, side: float, thread: Material) -> void:
	var brush := _pivot(_head, forms.cheek(0.078 * side, -0.048))
	_brushes.append(brush)
	for i in 3:
		var base := i * 0.009
		var length_x := 0.239 - 0.014 * absf(i - 1.0)
		var tip := (1.0 - i) * 0.055
		var strand := [
			Vector4(0, -base, 0, 0.0012),
			Vector4(0.053 * side, -base + tip * 0.32, 0.003, 0.0015),
			Vector4(0.133 * side, 0.02 - base + tip * 0.76, -0.006, 0.0011),
			Vector4(length_x * side, tip - 0.007, -0.061, 0.0002),
		]
		_piece(brush, forms.curl(strand, 5, 4), thread)

func _paws(forms: SHAPES) -> void:
	grip = Marker3D.new()
	grip.name = "Grip"
	_root.add_child(grip)
	_piece(grip, forms.seed(), _fur("efae36"))
	_bean(grip, Vector3(-0.005, 0.011, 0.014), Vector3(0.0028, 0.009, 0.002), _plain("ffed9a"))
	var beans := _fur("c47a42")
	var cuffs := _fur("f1b66f")
	var arm := _fur("bd642b")
	for side: float in [-1.0, 1.0]:
		var foot := _bean(_root, Vector3(side * 0.079, 0.03, 0.124), Vector3(0.044, 0.032, 0.061), beans)
		foot.rotation.y = side * 0.17
		_arms.append(_piece(_root, _round, arm))
		var paw := _bean(grip, Vector3(side * 0.049, -0.014, 0),
			Vector3(0.053, 0.039, 0.044), cuffs)
		paw.rotation.z = -side * 0.57

func _reach() -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var shoulder := _body.transform * Vector3(0.166 * side, 0.197, 0.060)
		var tip := grip.transform * Vector3(side * 0.066, -0.018, -0.014)
		var span := tip - shoulder
		var y := span.normalized()
		var x := y.cross(Vector3.UP).normalized()
		var basis_at_paw := Basis(x * 0.096, y * (span.length() + 0.041), x.cross(y) * 0.092)
		_arms[i].transform = Transform3D(basis_at_paw, (tip + shoulder) * 0.5)

func _pulse(t: float, a: float, b: float, c: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(b, c, t))

func advance(delta: float, beat: StringName, elapsed: float, focus_global: Vector3) -> void:
	if not _root:
		return
	_time += delta
	var t := elapsed if beat == &"settle" else (3.45 if beat in [&"asleep", &"visit"] else 0.0)
	var drowsy := smoothstep(0.12, 2.29, t)
	var asleep := smoothstep(1.37, 2.83, t)
	var slip := _pulse(t, 0.29, 0.94, 1.37)
	var bounce := 0.0
	if beat == &"arrive":
		bounce = _pulse(elapsed, 0.0, 0.14, 0.34) + _pulse(elapsed, 0.82, 1.03, 1.3)
	var focus := to_local(focus_global) - Vector3.UP * 0.34
	var yaw := clampf(atan2(focus.x, focus.z), -0.38, 0.38)
	var pitch := clampf(-atan2(focus.y, Vector2(focus.x, focus.z).length()), -0.27, 0.17)
	_look = _look.lerp(Vector2(pitch, yaw), 1.0 - exp(-5.3 * delta))
	var sniff_time := fposmod(_time, 3.67)
	var sniff := (_pulse(sniff_time, 0.16, 0.28, 0.40) + _pulse(sniff_time, 0.44, 0.57, 0.73)) * (1.0 - drowsy)
	var ear_twitch := 0.0
	if beat == &"visit":
		ear_twitch = _pulse(elapsed, 0.74, 0.88, 1.13) + 0.56 * _pulse(elapsed, 1.22, 1.36, 1.58)
	elif beat == &"asleep" and sleeping_twitch.is_valid():
		ear_twitch = sleeping_twitch.call()
	var breath := lerpf(sin(_time * 4.36), sin(_time * 2.58), asleep)
	_body.scale = Vector3(1.0 + 0.051 * asleep + 0.052 * bounce + 0.007 * breath,
		1.0 - 0.175 * asleep - 0.15 * bounce + 0.025 * breath,
		1.0 + 0.012 * breath)
	_head.position = Vector3(-0.034 * asleep, 0.348 - 0.053 * asleep - 0.019 * slip - 0.042 * bounce
		+ 0.0055 * breath + 0.003 * sniff, 0.065 + 0.016 * asleep + 0.004 * sniff)
	_head.rotation = Vector3(lerpf(_look.x, 0.071, drowsy) + 0.14 * slip - 0.022 * sniff + 0.016 * breath,
		lerpf(_look.y, -0.079, drowsy), lerpf(0.126 + 0.047 * sin(_time * 1.41), 0.273, asleep))
	_grasp(breath, sniff, slip, asleep, bounce)
	_expression(t, drowsy, asleep, slip, sniff, bounce, ear_twitch)
	if beat == &"asleep" and ear_twitch > 0.0:
		# From the walking path the far ear sits under the leaf. Let the
		# visible ear share the same arc, without changing the close-up.
		_ears[0].rotation.z += 0.31 * ear_twitch
	_tail.set_shader_parameter(&"tuck", smoothstep(1.78, 3.21, t))
	_tail.set_shader_parameter(&"swish", (1.0 - asleep) * (0.017 * sin(_time * 3.31) + 0.015 * bounce))

func _grasp(breath: float, sniff: float, slip: float, asleep: float, bounce: float) -> void:
	grip.position = Vector3(-0.021 * asleep, 0.192 + breath * 0.004 + 0.004 * sniff
		- 0.017 * slip - 0.057 * asleep - 0.031 * bounce, 0.221 - 0.006 * asleep)
	grip.rotation = Vector3(0.09 * sniff, 0.09 + asleep * 0.18, 0.13 * asleep - 0.093)
	_reach()

func _expression(t: float, drowsy: float, asleep: float, slip: float, sniff: float, bounce: float,
		ear_twitch: float) -> void:
	var blink := _pulse(fposmod(_time, 3.34), 2.01, 2.109, 2.222) if t <= 0.0 else 0.0
	var close := maxf(blink, maxf(0.94 * slip, smoothstep(1.45, 1.98, t)))
	# The upper lid catches the sky reflections first. Match the remaining
	# sliver of dark iris to the thickness of the sleeping arc.
	var shut := close >= 0.58
	_iris.set_shader_parameter(&"sky_light", 1.0 - smoothstep(0.07, 0.47, close))
	_nose.position = Vector3(0, -0.032 + 0.002 * sniff, 0.211 + 0.003 * sniff)
	_smile.scale.y = 0.62 + 0.68 * smoothstep(1.92, 2.61, t)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_orbs[i].visible = not shut
		_orbs[i].scale = Vector3(1.0, maxf(0.18, 1.0 - 1.42 * close), 1.0 - 0.66 * close)
		_lids[i].visible = shut
		var listen := _pulse(fposmod(_time + 0.38 * i, 4.73), 0.77, 0.84, 1.08)
		_ears[i].rotation = Vector3(-0.11 - 0.13 * bounce + 0.15 * asleep,
			side * (0.30 + 0.33 * asleep), -side * (0.06 + 0.27 * asleep + 0.25 * bounce
			+ (1.0 - drowsy) * (0.052 * sin(5.81 * _time + i) + 0.19 * listen)))
		_ears[i].rotation.z -= side * (1.0 if i == 1 else 0.41) * 0.52 * ear_twitch
		_brushes[i].rotation.z = side * (0.07 * sniff - 0.12 * asleep)

func reset() -> void:
	if _root:
		_root.free()
	_root = null
	eyes = null
	grip = null
	_body = null
	_head = null
	_nose = null
	_smile = null
	_tail = null
	_iris = null
	_orbs.clear()
	_lids.clear()
	_ears.clear()
	_brushes.clear()
	_arms.clear()
	_time = 0.0
	_look = Vector2.ZERO
