extends Node3D
## Small articulated figures for the moving crew and the street walker.
## Each joint has one coloured mesh. Local +Z points toward the face.

const LEAD := 0
const BOX := 1
const BLANKET := 2
const WALKER := 3
const NAVY := Color("34435e")
const TROUSER := Color("36384f")
const APRICOT := Color("eda351")
const LEATHER := Color("a36c3e")
const SOLE := Color("574334")
const GOLD := Color("e9b95f")
const WHITE := Color("f3ddbe")
const ARM := 0.255
const FOREARM := 0.265
const THIGH := 0.43
const SHIN := 0.36

var role := LEAD
var torso: Node3D
var head: Node3D
var shoulders: Array[Node3D] = []
var elbows: Array[Node3D] = []
var hips: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
var skin := Color.WHITE
var hair := Color("49362d")
var shirt := NAVY
var width := 0.20

static var _paint: StandardMaterial3D

func configure(which: int) -> void:
	role = which
	match role:
		LEAD:
			skin = Color("a96845")
			hair = Color("493025")
			width = 0.205
		BOX:
			skin = Color("d09568")
			hair = Color("a54c2a")
			width = 0.28
		BLANKET:
			skin = Color("cf956b")
			hair = Color("45332b")
			width = 0.175
		WALKER:
			skin = Color("bb805d")
			hair = Color("5a3c2b")
			shirt = Color("a377af")
			width = 0.19
	_build()

func _build() -> void:
	torso = _joint(self, Vector3(0, 0.89, 0))
	var body := _tool()
	_rings(body, [[0.00, width * 0.87, 0.135], [0.10, width * 0.89, 0.14],
		[0.34, width, 0.15], [0.44, width * 0.93, 0.13], [0.49, 0.105, 0.09]], shirt)
	_oval(body, Vector3(0, 0.51, 0), Vector3(0.075, 0.095, 0.075), skin)
	var pants := TROUSER if role != WALKER else Color("586776")
	_rings(body, [[-0.12, width * 0.74, 0.115], [-0.02, width * 0.88, 0.14],
		[0.04, width * 0.88, 0.14]], pants)
	_rings(body, [[0.015, width * 0.90, 0.147], [0.062, width * 0.90, 0.147]], LEATHER)
	_box(body, Vector3(0, 0.039, 0.151), Vector3(0.066, 0.050, 0.016), GOLD)
	if role != WALKER:
		# Polo placket, collar and the sunrise over an open carton.
		_box(body, Vector3(0, 0.419, 0.139), Vector3(0.028, 0.105, 0.012), Color("28364b"))
		for y in [0.397, 0.429]:
			_oval(body, Vector3(0, y, 0.148), Vector3(0.009, 0.009, 0.005), WHITE, 8, 4)
		for s in [-1.0, 1.0]:
			_box(body, Vector3(s * 0.070, 0.477, 0.084), Vector3(0.080, 0.035, 0.075), Color("465570"))
		_emblem(body, Vector3(0.125, 0.355, 0.142))
	else:
		# Open lavender hoodie, butter-yellow top, zipper and drawstrings.
		_oval(body, Vector3(0, 0.264, 0.115), Vector3(0.105, 0.224, 0.046), Color("e8b95c"))
		_oval(body, Vector3(0, 0.407, -0.108), Vector3(0.155, 0.120, 0.098), Color("93679e"))
		for s: float in [-1.0, 1.0]:
			_box(body, Vector3(s * 0.087, 0.264, 0.152), Vector3(0.012, 0.38, 0.015), Color("d4b6c3"))
			_box(body, Vector3(s * 0.122, 0.369, 0.151), Vector3(0.010, 0.20, 0.012), WHITE)
			_oval(body, Vector3(s * 0.122, 0.273, 0.157), Vector3(0.013, 0.022, 0.013), GOLD, 8, 4)
	_part(torso, body)
	head = _joint(torso, Vector3(0, 0.545, 0))
	var face := _tool()
	var broad := 1.10 if role == BOX else 1.0
	_oval(face, Vector3(0, 0.142, 0.006), Vector3(0.122 * broad, 0.151, 0.116), skin, 14, 9)
	for s in [-1.0, 1.0]:
		_oval(face, Vector3(s * 0.122 * broad, 0.138, 0), Vector3(0.030, 0.052, 0.025), skin)
		_oval(face, Vector3(s * 0.050, 0.163, 0.109), Vector3(0.036, 0.035, 0.019), WHITE)
		_oval(face, Vector3(s * 0.050, 0.165, 0.125), Vector3(0.019, 0.026, 0.009), Color("493021"))
		_oval(face, Vector3(s * 0.049 - 0.006, 0.176, 0.133), Vector3(0.006, 0.007, 0.004), WHITE, 8, 4)
		_oval(face, Vector3(s * 0.052, 0.206, 0.110), Vector3(0.041, 0.012, 0.013), hair)
	_oval(face, Vector3(0, 0.133, 0.122), Vector3(0.027, 0.034, 0.035), skin)
	_oval(face, Vector3(0, 0.093, 0.108), Vector3(0.035, 0.008, 0.012), Color("754333"))
	_oval(face, Vector3(0, 0.220, -0.027), Vector3(0.128 * broad, 0.089, 0.121), hair)
	_oval(face, Vector3(0, 0.160, -0.077), Vector3(0.112 * broad, 0.110, 0.074), hair)
	if role == LEAD:
		# Curly puff, blue visor and round frames.
		_oval(face, Vector3(0, 0.300, -0.053), Vector3(0.132, 0.120, 0.119), hair)
		for i in 12:
			var a := TAU * float(i) / 12.0
			_oval(face, Vector3(cos(a) * 0.095, 0.298 + 0.042 * sin(a * 2.0), -0.053 + sin(a) * 0.082),
				Vector3(0.048, 0.052, 0.048), hair, 8, 5)
		_oval(face, Vector3(0, 0.234, 0.105), Vector3(0.123, 0.018, 0.098), NAVY)
		for s in [-1.0, 1.0]:
			_glasses(face, Vector3(s * 0.052, 0.161, 0.136))
	elif role == BOX:
		# The beard has a broad silhouette and smaller curls along its edge.
		_oval(face, Vector3(0, 0.068, 0.070), Vector3(0.119, 0.079, 0.068), hair)
		for i in 7:
			var x := (float(i) - 3.0) * 0.030
			_oval(face, Vector3(x, 0.044 + absf(x) * 0.27, 0.100),
				Vector3(0.028, 0.043, 0.032), hair, 8, 5)
		_oval(face, Vector3(0, 0.105, 0.128), Vector3(0.079, 0.018, 0.023), hair)
	elif role == BLANKET:
		_oval(face, Vector3(0, 0.237, -0.022), Vector3(0.130, 0.083, 0.128), NAVY)
		_oval(face, Vector3(0, 0.227, -0.135), Vector3(0.108, 0.017, 0.076), NAVY)
		_oval(face, Vector3(0, 0.313, -0.023), Vector3(0.017, 0.012, 0.017), APRICOT)
	else:
		for i in 5:
			_oval(face, Vector3((i - 2) * 0.043, 0.222 - absf(i - 2) * 0.008, 0.077),
				Vector3(0.044, 0.048, 0.035), hair, 8, 5)
		if role == WALKER:
			_oval(face, Vector3(0, 0.278, -0.076), Vector3(0.090, 0.037, 0.089), APRICOT)
			_oval(face, Vector3(0, 0.340, -0.115), Vector3(0.147, 0.141, 0.137), hair)
			for i in 12:
				var a := TAU * float(i) / 12.0
				_oval(face, Vector3(cos(a) * 0.114, 0.340 + sin(a) * 0.100, -0.116),
					Vector3(0.052, 0.054, 0.055), hair, 8, 5)
			for s: float in [-1.0, 1.0]:
				for i in 3:
					_oval(face, Vector3(s * (0.116 + sin(i * 1.9) * 0.013), 0.190 - i * 0.038, 0.069),
						Vector3(0.025, 0.043, 0.029), hair, 8, 5)
	_part(head, face)
	for s: float in [-1.0, 1.0]:
		var shoulder := _joint(torso, Vector3(s * width * 0.90, 0.435, 0))
		shoulders.append(shoulder)
		var sleeve := _tool()
		_oval(sleeve, Vector3.ZERO, Vector3(0.095, 0.090, 0.104), shirt)
		_rings(sleeve, [[0, 0.086, 0.098], [-0.135, 0.076, 0.080]], shirt)
		_rings(sleeve, [[-0.130, 0.078, 0.082], [-0.153, 0.077, 0.081]], APRICOT if role != WALKER else shirt)
		_rings(sleeve, [[-0.153, 0.067, 0.072], [-ARM, 0.052, 0.055]], skin)
		_part(shoulder, sleeve)
		var elbow := _joint(shoulder, Vector3(0, -ARM, 0))
		elbows.append(elbow)
		var fore := _tool()
		_oval(fore, Vector3.ZERO, Vector3(0.055, 0.055, 0.056), skin)
		_rings(fore, [[0, 0.053, 0.055], [-0.12, 0.055, 0.059], [-0.22, 0.037, 0.040]], skin)
		_oval(fore, Vector3(0, -0.253, 0), Vector3(0.042, 0.063, 0.039), skin)
		for finger in 4:
			_oval(fore, Vector3((finger - 1.5) * 0.016, -0.293 + absf(finger - 1.5) * 0.004, 0.007),
				Vector3(0.010, 0.038, 0.013), skin, 8, 4)
		_oval(fore, Vector3(-s * 0.038, -0.258, 0.012), Vector3(0.018, 0.036, 0.020), skin, 8, 4)
		if role == LEAD and s > 0:
			_rings(fore, [[-0.205, 0.043, 0.045], [-0.225, 0.042, 0.045]], SOLE)
			_box(fore, Vector3(0.040, -0.215, 0), Vector3(0.018, 0.035, 0.037), GOLD)
		_part(elbow, fore)
		var hip := _joint(self, Vector3(s * 0.105, 0.89, 0))
		hips.append(hip)
		var leg := _tool()
		_rings(leg, [[0.02, 0.100, 0.115], [-0.20, 0.093, 0.103], [-THIGH, 0.076, 0.082]], pants)
		if role != WALKER:
			_box(leg, Vector3(s * 0.086, -0.22, 0), Vector3(0.035, 0.17, 0.15), Color("45485e"))
			_box(leg, Vector3(s * 0.101, -0.155, 0), Vector3(0.038, 0.040, 0.16), Color("505269"))
		_part(hip, leg)
		var knee := _joint(hip, Vector3(0, -THIGH, 0))
		knees.append(knee)
		var shin := _tool()
		_oval(shin, Vector3.ZERO, Vector3(0.075, 0.070, 0.080), pants)
		_rings(shin, [[0, 0.076, 0.082], [-0.18, 0.077, 0.080], [-SHIN, 0.064, 0.065]], pants)
		if role == WALKER:
			_rings(shin, [[-SHIN + 0.055, 0.071, 0.074], [-SHIN + 0.008, 0.069, 0.073]], Color("879ca9"))
		_part(knee, shin)
		var ankle := _joint(knee, Vector3(0, -SHIN, 0))
		ankles.append(ankle)
		var boot := _tool()
		_oval(boot, Vector3(0, -0.004, 0.045), Vector3(0.093, 0.086, 0.180), WHITE if role == WALKER else LEATHER)
		_oval(boot, Vector3(0, -0.062, 0.047), Vector3(0.100, 0.037, 0.190), Color("b49ac0") if role == WALKER else SOLE)
		for j in 3:
			_box(boot, Vector3(0, 0.065 - j * 0.014, 0.03 + j * 0.036),
				Vector3(0.096, 0.009, 0.012), Color("d6c3d8") if role == WALKER else WHITE)
		_part(ankle, boot)

## Position and aim the figure. A bend of one places both feet on the ground
## while lowering the shoulders for a careful set-down.
func pose_at(at: Vector3, target: Vector3, walk: float, bend := 0.0) -> void:
	position = at
	var d := target - at
	if Vector2(d.x, d.z).length_squared() > 0.0001:
		rotation.y = atan2(d.x, d.z)
	var b := clampf(bend, 0.0, 1.0)
	var angle := 1.10 * b
	var hip_y := 0.10 + (THIGH + SHIN) * cos(angle)
	var offset := -(THIGH - SHIN) * sin(angle)
	torso.position = Vector3(0, hip_y, offset)
	torso.rotation = Vector3(0.06 + 1.08 * b, 0, 0)
	var local := to_local(target) - Vector3(0, 1.58, 0)
	head.rotation = Vector3(clampf(-atan2(local.y, maxf(Vector2(local.x, local.z).length(), 0.1)), -0.22, 0.32),
		clampf(atan2(local.x, local.z), -0.70, 0.70), 0)
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		var step := sin(walk) * sign_x * (1.0 - b)
		hips[i].position = Vector3(sign_x * 0.105, hip_y, offset)
		hips[i].rotation.x = -angle + step * 0.40
		knees[i].rotation.x = 2.0 * angle + maxf(0.0, -step) * 0.25
		ankles[i].rotation.x = -angle - step * 0.22
		shoulders[i].rotation = Vector3(-step * 0.31, 0, sign_x * -0.10)
		elbows[i].rotation = Vector3(-0.10, 0, 0)

func grip(world_center: Vector3, half_width: float, weight := 1.0) -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var point := world_center + global_basis.x * side * half_width
		_reach(i, point, weight)

func reach_hand(world_point: Vector3) -> void:
	_reach(0, world_point)

func hand_socket(i := 0) -> Vector3:
	return elbows[i].to_global(Vector3(0, -0.275, 0))

func _reach(i: int, world_point: Vector3, weight := 1.0) -> void:
	var shoulder := shoulders[i]
	var elbow := elbows[i]
	var goal := torso.to_local(world_point)
	var ray := goal - shoulder.position
	var raw := ray.length()
	if raw < 0.0001:
		return
	var dir := ray / raw
	var length := clampf(raw, absf(ARM - FOREARM) + 0.001, ARM + FOREARM - 0.001)
	var along := (length * length + ARM * ARM - FOREARM * FOREARM) / (2.0 * length)
	var side := -1.0 if i == 0 else 1.0
	var pole := Vector3(side * 0.8, -0.3, -0.5)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var joint := dir * along + pole * sqrt(maxf(0.0, ARM * ARM - along * along))
	var upper := Quaternion(Vector3.DOWN, joint.normalized())
	var lower := Quaternion(Vector3.DOWN, (dir * length - joint).normalized())
	shoulder.quaternion = shoulder.quaternion.slerp(upper, clampf(weight, 0, 1))
	elbow.quaternion = elbow.quaternion.slerp(upper.inverse() * lower, clampf(weight, 0, 1))

static func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	parent.add_child(joint)
	joint.position = at
	return joint

static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func _part(parent: Node3D, tool: SurfaceTool) -> void:
	if not _paint:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.84
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(_paint)
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	parent.add_child(part)

static func _vertex(tool: SurfaceTool, p: Vector3, normal: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.set_normal(normal)
	tool.add_vertex(p)

static func _oval(tool: SurfaceTool, center: Vector3, radii: Vector3, color: Color, n := 10, rows := 6) -> void:
	for j in rows:
		for i in n:
			for uv: Vector2i in [Vector2i(i,j), Vector2i(i+1,j), Vector2i(i+1,j+1),
					Vector2i(i,j), Vector2i(i+1,j+1), Vector2i(i,j+1)]:
				var a := TAU * float(uv.x) / n
				var b := PI * float(uv.y) / rows
				var d := Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
				var norm := Vector3(d.x / radii.x, d.y / radii.y, d.z / radii.z).normalized()
				_vertex(tool, center + d * radii, norm, color)

static func _rings(tool: SurfaceTool, profile: Array, color: Color) -> void:
	const N := 12
	for j in range(profile.size() - 1):
		for i in N:
			for uv: Vector2i in [Vector2i(i,j), Vector2i(i+1,j), Vector2i(i+1,j+1),
					Vector2i(i,j), Vector2i(i+1,j+1), Vector2i(i,j+1)]:
				var a := TAU * float(uv.x) / N
				var p: Array = profile[uv.y]
				var n := Vector3(cos(a), 0, sin(a))
				_vertex(tool, Vector3(cos(a) * float(p[1]), float(p[0]), sin(a) * float(p[2])), n, color)

static func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	for axis in 3:
		for sign_: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			var a := Vector3.ZERO
			var b := Vector3.ZERO
			n[axis] = sign_
			a[(axis + 1) % 3] = 1
			b[(axis + 2) % 3] = 1
			var c := center + n * h
			a *= h
			b *= h
			for p: Vector3 in [c-a-b, c+a-b, c+a+b, c-a-b, c+a+b, c-a+b]:
				_vertex(tool, p, n, color)

static func _glasses(tool: SurfaceTool, center: Vector3) -> void:
	const N := 16
	for i in N:
		var a := TAU * float(i) / N
		var b := TAU * float(i + 1) / N
		var v := Vector3(cos(a), sin(a), 0)
		var w := Vector3(cos(b), sin(b), 0)
		for p: Vector3 in [v * 0.043, w * 0.043, w * 0.037, v * 0.043, w * 0.037, v * 0.037]:
			_vertex(tool, center + p, Vector3.BACK, Color("704f35"))

static func _emblem(tool: SurfaceTool, p: Vector3) -> void:
	_box(tool, p + Vector3(0, -0.013, 0.005), Vector3(0.047, 0.023, 0.009), GOLD)
	_oval(tool, p + Vector3(0, 0.009, 0.006), Vector3(0.018, 0.014, 0.009), APRICOT, 8, 4)
	for i in 3:
		_box(tool, p + Vector3((i - 1) * 0.016, 0.027 - absf(i - 1) * 0.005, 0.006),
			Vector3(0.006, 0.013, 0.008), GOLD)
