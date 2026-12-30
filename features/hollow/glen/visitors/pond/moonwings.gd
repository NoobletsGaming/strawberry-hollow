extends Node3D
## Two pearl moths at the bank. Coordinates are local to this node.
## The route owns choices and discoveries. This scene only presents them.

const TAU_F := 6.28318530718
# The roost passed to setup is the midpoint marker on the moonfern. These
# offsets land on two separate upper leaflets in bank_water.gd. The body sits
# one foot-length above the blade; the folded wings extend out over the edge.
const ROOST_OFFSETS := [Vector3(-0.0384, 0.0437, 0.1304), Vector3(0.3397, 0.0983, 0.1150)]
const ROOST_ROTATIONS := [Vector3(-0.10, 1.25, 0.0), Vector3(0.10, -1.35, 0.0)]

var _built := false
var _ready_to_fly := false
var _main := Vector3.ZERO
var _still := Vector3.ZERO
var _lamp := Vector3.ZERO
var _roost := Vector3.ZERO
var _clock := 0.0
var _splash_time := 0.0
var _startle := 0.0
var _first_frame := true
var _pair_goal := false
var _paired_now := false
var _agents: Array[Dictionary] = []
var _ball: SphereMesh
var _skin: Array[StandardMaterial3D] = []
var _cream: Array[StandardMaterial3D] = []
var _dark: StandardMaterial3D
var _glint: StandardMaterial3D


func setup(main_water: Vector3, still_water: Vector3, lamp: Vector3, roost: Vector3) -> void:
	if not _built:
		_build()
	_main = main_water
	_still = still_water
	_lamp = lamp
	_roost = roost
	_clock = 0.0
	_splash_time = 0.0
	_startle = 0.0
	_first_frame = true
	_pair_goal = false
	_paired_now = false
	_ready_to_fly = true
	for i in range(_agents.size()):
		var moth: Node3D = _agents[i]["root"]
		moth.position = _lamp + Vector3(0.46, 0.04, 0.0) if i == 0 else _main + Vector3(0.38, 0.32, 0.20)
		moth.rotation = Vector3.ZERO
		moth.visible = true
		moth.scale = Vector3.ONE


func splash() -> void:
	## The frog's splash is a visual interruption. A separate pool remains calm.
	_splash_time = 1.65


func point(index: int) -> Vector3:
	if index < 0 or index >= _agents.size():
		return Vector3.INF
	var moth: Node3D = _agents[index]["root"]
	return moth.position if moth.visible else Vector3.INF


func paired() -> bool:
	return _paired_now

func roost_frame(index: int) -> Transform3D:
	## Local body frame on the first or second leaflet. The marker supplied to
	## setup remains the common reference for both leaflets.
	if index < 0 or index >= ROOST_OFFSETS.size():
		return Transform3D.IDENTITY
	return Transform3D(Basis.from_euler(ROOST_ROTATIONS[index]), _roost + ROOST_OFFSETS[index])


func visible_count() -> int:
	var count := 0
	for agent: Dictionary in _agents:
		if (agent["root"] as Node3D).visible:
			count += 1
	return count


func advance(delta: float, hour: float, shaded: bool, diverted: bool, has_bloom: bool, has_roost: bool) -> void:
	if not _ready_to_fly:
		return
	var dt := maxf(delta, 0.0)
	_clock += dt
	_splash_time = maxf(_splash_time - dt, 0.0)
	_startle = move_toward(_startle, 1.0 if _splash_time > 0.0 else 0.0, dt * (8.0 if _splash_time > 0.0 else 0.8))
	# The ends of the evening are gradual, and the interval wraps at midnight.
	var night := clampf(smoothstep(17.5, 19.0, hour) + 1.0 - smoothstep(5.5, 6.5, hour), 0.0, 1.0)
	var activity := smoothstep(0.04, 0.80, night)
	var meeting := _still + Vector3(0.0, 0.46, 0.0)
	_pair_goal = shaded and diverted and has_bloom and activity > 0.80
	var angle := _clock * 1.12
	var ready_pair := true
	for i in range(2):
		var agent: Dictionary = _agents[i]
		var moth: Node3D = agent["root"]
		var target := Vector3.ZERO
		if i == 0:
			if not shaded:
				target = _lamp + Vector3(0.45 * cos(_clock * 1.30), 0.10 * sin(_clock * 1.80), 0.45 * sin(_clock * 1.30))
			else:
				var pool := _still if diverted else _main
				var lift := 0.39 if has_bloom else 0.52
				target = pool + Vector3(0.31 * cos(_clock * 1.05), lift + 0.07 * sin(_clock * 1.8), 0.31 * sin(_clock * 1.05))
		else:
			var pool := _still if diverted else _main
			target = pool + Vector3(0.37 * cos(_clock * 0.93 + 1.8), 0.30 + 0.06 * sin(_clock * 1.7), 0.37 * sin(_clock * 0.93 + 1.8))
			if not diverted:
				var away := Vector3(_main.x - _lamp.x, 0.0, _main.z - _lamp.z).normalized()
				if away.length_squared() < 0.01:
					away = Vector3.RIGHT
				var refuge := _main + away * 0.95 + Vector3.UP * 0.58
				target = target.lerp(refuge + Vector3(0.08 * sin(_clock * 2.0), 0.0, 0.0), _startle)
		if _pair_goal:
			var a := angle + PI * i
			var radius := 0.34 + 0.075 * (0.5 + 0.5 * sin(_clock * 0.71))
			target = meeting + Vector3(radius * cos(a), 0.085 * sin(a * 2.0 + i * 0.7) + 0.022 * i, radius * sin(a))
		if has_roost:
			var sleep_at := roost_frame(i).origin
			target = sleep_at.lerp(target, activity)
		moth.visible = activity > 0.025 or has_roost
		moth.scale = Vector3.ONE * (1.0 if has_roost else maxf(activity, 0.001))
		var old := moth.position
		var follow := 1.0 - exp(-dt * (4.4 if i == 0 else 4.8))
		moth.position = target if _first_frame and activity < 0.05 else old.lerp(target, follow)
		var velocity := (moth.position - old) / maxf(dt, 0.0001)
		var speed := Vector2(velocity.x, velocity.z).length()
		if speed > 0.012:
			var facing := atan2(velocity.x, velocity.z)
			var turn := angle_difference(moth.rotation.y, facing)
			moth.rotation.y = lerp_angle(moth.rotation.y, facing, 1.0 - exp(-dt * 5.0))
			moth.rotation.z = lerpf(moth.rotation.z, clampf(-turn * 0.20, -0.24, 0.24), 1.0 - exp(-dt * 5.0))
			moth.rotation.x = lerpf(moth.rotation.x, clampf(-velocity.y * 0.22, -0.24, 0.24), 1.0 - exp(-dt * 5.0))
		else:
			moth.rotation.x = lerpf(moth.rotation.x, 0.0, 1.0 - exp(-dt * 4.0))
			moth.rotation.z = lerpf(moth.rotation.z, 0.0, 1.0 - exp(-dt * 4.0))
		if has_roost:
			var settle := 1.0 - smoothstep(0.02, 0.18, activity)
			var rest_rotation: Vector3 = ROOST_ROTATIONS[i]
			var turn_weight := 1.0 if _first_frame and settle > 0.99 else (1.0 - exp(-dt * 4.0)) * settle
			moth.rotation.x = lerpf(moth.rotation.x, rest_rotation.x, turn_weight)
			moth.rotation.y = lerp_angle(moth.rotation.y, rest_rotation.y, turn_weight)
			moth.rotation.z = lerpf(moth.rotation.z, rest_rotation.z, turn_weight)
		var fold := 1.0 - activity if has_roost else 0.0
		_pose_wings(agent, i, fold)
		_reflect(agent, moth.position, i, shaded, activity)
		if moth.position.distance_to(target) > 0.22 or not moth.visible:
			ready_pair = false
	_paired_now = _pair_goal and ready_pair
	_first_frame = false


func _build() -> void:
	_built = true
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 12
	_ball.rings = 8
	_skin.append(_mat(Color("a49d90"), 0.74))
	_skin.append(_mat(Color("a5a1ac"), 0.74))
	_cream.append(_mat(Color("dcd5c1"), 0.80))
	_cream.append(_mat(Color("d6d0cd"), 0.80))
	_dark = _mat(Color("463d41"), 0.25)
	_glint = _mat(Color("fff0d3"), 0.25)
	for i in range(2):
		var moth := Node3D.new()
		moth.name = "Pearl" if i == 0 else "Silver"
		add_child(moth)
		var face := _make_body(moth, i)
		var fore := _panel_mesh(0, i)
		var hind := _panel_mesh(1, i)
		var marks := _mark_mesh(i)
		var veins := _vein_mesh(0)
		var hind_veins := _vein_mesh(1)
		var panel_mat := _mat(Color.WHITE, 0.53)
		panel_mat.vertex_color_use_as_albedo = true
		panel_mat.vertex_color_is_srgb = true
		panel_mat.metallic = 0.08
		var shade := _mat(Color("655d60") if i == 0 else Color("68616c"), 0.69)
		var pearl := _mat(Color("e2ded0") if i == 0 else Color("d8d9de"), 0.46)
		pearl.metallic = 0.08
		pearl.emission_enabled = true
		pearl.emission = Color("dfd5bd") if i == 0 else Color("cdd1de")
		pearl.emission_energy_multiplier = 0.035
		var threads := _mat(Color.WHITE, 0.68)
		threads.vertex_color_use_as_albedo = true
		threads.vertex_color_is_srgb = true
		threads.metallic = 0.08
		var hinges: Array[Node3D] = []
		for side: float in [-1.0, 1.0]:
			var hinge := Node3D.new()
			hinge.position = Vector3(side * 0.024, 0.022, 0.0)
			moth.add_child(hinge)
			hinges.append(hinge)
			var mirror := Node3D.new()
			mirror.scale.x = side
			hinge.add_child(mirror)
			_mesh(mirror, hind, panel_mat)
			_mesh(mirror, fore, panel_mat)
			_mesh(mirror, marks[0], shade)
			_mesh(mirror, marks[1], pearl)
			_mesh(mirror, veins, threads)
			_mesh(mirror, hind_veins, threads)
		var reflection := Node3D.new()
		reflection.name = "WaterGlints"
		add_child(reflection)
		var shine := _mat(Color("f4dcb7"), 0.30)
		shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for side: float in [-1.0, 1.0]:
			_oval(reflection, Vector3(side * 0.047, 0.0, 0.0), Vector3(0.038, 0.0018, 0.014), shine)
			_oval(reflection, Vector3(side * 0.073, 0.0, -0.037), Vector3(0.019, 0.0015, 0.008), shine)
		reflection.visible = false
		_agents.append({"root": moth, "hinges": hinges, "reflection": reflection, "shine": shine,
			"panel_mat": panel_mat, "head": face["head"], "antennae": face["antennae"], "last_fold": -1.0})


func _pose_wings(agent: Dictionary, index: int, fold: float) -> void:
	var hinges: Array = agent["hinges"]
	var beat := sin(_clock * TAU_F * (7.2 if index == 0 else 6.7))
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var hinge: Node3D = hinges[i]
		# Resting wings sweep back over the abdomen and form a shallow roof.
		var flap := lerpf(0.12 + 0.72 * beat, -0.24, fold)
		hinge.rotation = Vector3(0.0, side * 1.20 * fold, side * flap)
	if not is_equal_approx(float(agent["last_fold"]), fold):
		agent["last_fold"] = fold
		var panel: StandardMaterial3D = agent["panel_mat"]
		panel.albedo_color = Color.WHITE.lerp(Color("b4b9c3"), fold * 0.25)
		var head: Node3D = agent["head"]
		head.rotation.x = 0.22 * fold
		var antennae: Array = agent["antennae"]
		for i in range(antennae.size()):
			var antenna: Node3D = antennae[i]
			antenna.rotation.x = -2.35 * fold


func _reflect(agent: Dictionary, p: Vector3, index: int, shaded: bool, activity: float) -> void:
	var reflection: Node3D = agent["reflection"]
	var water := _main
	if _flat_distance(p, _still) < _flat_distance(p, _main):
		water = _still
	var d := _flat_distance(p, water)
	var strength := (1.0 - smoothstep(0.18, 0.67, d)) * activity
	strength *= 1.0 - smoothstep(0.75, 1.30, maxf(p.y - water.y, 0.0))
	if index == 0 and not shaded:
		strength = 0.0
	reflection.visible = strength > 0.02
	reflection.position = Vector3(p.x, water.y + 0.007, p.z)
	reflection.rotation.y = _agents[index]["root"].rotation.y
	reflection.scale = Vector3(1.0, 1.0, 0.78 + 0.22 * sin(_clock * 7.1 + index))
	var shine: StandardMaterial3D = agent["shine"]
	var col := Color("f4dcb7")
	col.a = 0.42 * strength * (0.84 + 0.16 * sin(_clock * 11.0 + index))
	shine.albedo_color = col


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _mesh(parent: Node3D, geometry: Mesh, mat: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = geometry
	item.material_override = mat
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item


func _oval(parent: Node3D, center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var item := _mesh(parent, _ball, mat)
	item.position = center
	item.scale = size
	return item


func _make_body(moth: Node3D, index: int) -> Dictionary:
	var fur := _skin[index]
	var cream := _cream[index]
	_oval(moth, Vector3(0.0, 0.009, 0.022), Vector3(0.042, 0.042, 0.066), fur)
	# A soft collar and overlapping, tapered abdominal segments.
	_oval(moth, Vector3(0.0, 0.012, 0.064), Vector3(0.044, 0.041, 0.030), cream)
	for i in range(4):
		var r := 0.035 - 0.0058 * i
		_oval(moth, Vector3(0.0, 0.005 - 0.001 * i, -0.037 - 0.036 * i), Vector3(r, r * 0.83, 0.034), fur if i % 2 == 0 else cream)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 0.012, 0.106)
	moth.add_child(head)
	_oval(head, Vector3.ZERO, Vector3(0.034, 0.032, 0.033), fur)
	var antennae: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		_oval(head, Vector3(side * 0.025, 0.006, 0.013), Vector3(0.015, 0.020, 0.017), _dark)
		_oval(head, Vector3(side * 0.026, 0.014, 0.026), Vector3(0.004, 0.005, 0.004), _glint)
		var antenna := Node3D.new()
		antenna.position = Vector3(side * 0.013, 0.012, 0.017)
		head.add_child(antenna)
		antennae.append(antenna)
		var feelers: Array = []
		var feeler_widths: Array = []
		var tip := Vector3(side * 0.060, 0.037, 0.107)
		var stem := PackedVector3Array()
		for j in range(11):
			var t := float(j) / 10.0
			stem.append(tip * t + Vector3(side * 0.012, 0.016, 0.0) * sin(PI * t))
		feelers.append(stem)
		feeler_widths.append(0.0026)
		for j in range(6):
			var t := 0.25 + 0.105 * j
			var p := tip * t + Vector3(side * 0.012, 0.016, 0.0) * sin(PI * t)
			for fork: float in [-1.0, 1.0]:
				feelers.append(PackedVector3Array([p, p + Vector3(side * 0.010 * fork, 0.005, 0.009), p + Vector3(side * 0.017 * fork, 0.008, 0.018)]))
				feeler_widths.append(0.0013)
		_mesh(antenna, _tube_mesh(feelers, feeler_widths), fur)
	# Dense, short velvet is represented by rounded tufts batched at the neck.
	var fluff := MultiMesh.new()
	fluff.transform_format = MultiMesh.TRANSFORM_3D
	fluff.mesh = _ball
	fluff.instance_count = 32
	for i in range(32):
		var ring := floori(float(i) / 16.0)
		var a := TAU_F * (float(i % 16) + 0.45 * ring) / 16.0
		var n := Vector3(cos(a), sin(a), 0.0)
		var at := Vector3(n.x * 0.038, 0.011 + n.y * 0.035, 0.053 + float(ring) * 0.014)
		var b := Basis(Quaternion(Vector3.UP, n)) * Basis.from_scale(Vector3(0.008, 0.010, 0.013))
		fluff.set_instance_transform(i, Transform3D(b, at))
	var collar := MultiMeshInstance3D.new()
	collar.multimesh = fluff
	collar.material_override = cream
	collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moth.add_child(collar)
	var paths: Array = []
	var widths: Array = []
	for side: float in [-1.0, 1.0]:
		for j in range(3):
			var z := 0.047 - 0.047 * j
			paths.append(PackedVector3Array([
				Vector3(side * 0.030, -0.007, z),
				Vector3(side * 0.056, -0.033, z - 0.011),
				Vector3(side * 0.049, -0.051, z - 0.026),
				Vector3(side * 0.041, -0.052, z - 0.032)]))
			widths.append(0.0027)
	_mesh(moth, _tube_mesh(paths, widths), fur)
	return {"head": head, "antennae": antennae}


func _wing_point(part: int, u: float, v: float) -> Vector3:
	var bow := maxf(sin(PI * v), 0.0)
	if part == 0:
		var rim_x := 0.257 + 0.113 * pow(bow, 0.65) - 0.006 * (0.5 + 0.5 * cos(TAU_F * 4.0 * v))
		var z := lerpf(lerpf(0.058, -0.047, v), lerpf(0.108, -0.215, v), u)
		var crease := exp(-pow((v - 0.17 - 0.04 * sin(PI * u)) * 14.0, 2.0))
		var height := 0.016 * sin(PI * u) + 0.009 * bow * u + 0.006 * u * u - 0.0035 * crease * sin(PI * u)
		return Vector3(rim_x * u, height, z)
	var rim_x := 0.244 + 0.055 * pow(bow, 0.65) - 0.010 * (0.5 + 0.5 * cos(TAU_F * 5.0 * v))
	var z := lerpf(lerpf(-0.010, -0.092, v), lerpf(-0.051, -0.251, v), u)
	return Vector3(rim_x * u, -0.018 + 0.010 * sin(PI * u) + 0.004 * bow - 0.003 * u, z)


func _wing_normal(part: int, u: float, v: float) -> Vector3:
	var along := _wing_point(part, minf(u + 0.001, 1.0), v) - _wing_point(part, maxf(u - 0.001, 0.0), v)
	var across := _wing_point(part, u, minf(v + 0.001, 1.0)) - _wing_point(part, u, maxf(v - 0.001, 0.0))
	var n := along.cross(across)
	return n.normalized() if n.length_squared() > 0.000000000000001 else Vector3.UP


func _panel_mesh(part: int, index: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	const ROWS := 22
	const COLS := 20
	var base := Color("868b91") if index == 0 else Color("858891")
	var light := Color("c5c6c2") if index == 0 else Color("c6c2c9")
	var edge := Color("555b63") if index == 0 else Color("595967")
	var rim := Color("b79560") if index == 0 else Color("b49472")
	for i in range(ROWS + 1):
		var u := float(i) / ROWS
		for j in range(COLS + 1):
			var v := float(j) / COLS
			vertices.append(_wing_point(part, u, v))
			normals.append(_wing_normal(part, u, v))
			var c := base.lerp(light, clampf(0.48 + 0.18 * sin(u * 11.0 + v * 9.0) + 0.08 * cos(v * 22.0 - u * 6.0), 0.0, 1.0))
			if part == 1:
				c = c.lerp(edge, 0.16)
			c = c.lerp(edge, maxf(smoothstep(0.78, 0.94, u) * 0.78, (1.0 - smoothstep(0.0, 0.10, minf(v, 1.0 - v))) * 0.47))
			var fold_line := exp(-pow((v - 0.17 - 0.04 * sin(PI * u)) * 13.0, 2.0))
			c = c.lerp(edge, 0.44 * fold_line * sin(PI * u))
			c = c.lerp(rim, smoothstep(0.965, 1.0, u) * 0.88)
			colors.append(c)
	for i in range(ROWS):
		for j in range(COLS):
			var a := i * (COLS + 1) + j
			var b := a + 1
			var c := a + COLS + 1
			indices.append_array(PackedInt32Array([a, b, c, b, c + 1, c]))
	return _array_mesh(vertices, normals, colors, indices)


func _mark_mesh(index: int) -> Array:
	var dark_v := PackedVector3Array()
	var dark_n := PackedVector3Array()
	var dark_i := PackedInt32Array()
	var light_v := PackedVector3Array()
	var light_n := PackedVector3Array()
	var light_i := PackedInt32Array()
	if index == 0:
		_uv_ellipse(dark_v, dark_n, dark_i, Vector2(0.59, 0.47), Vector2(0.19, 0.25), 0.0010)
		_uv_crescent(light_v, light_n, light_i, Vector2(0.59, 0.47), Vector2(0.151, 0.205), -0.40 * PI, 1.40 * PI)
		_uv_ellipse(light_v, light_n, light_i, Vector2(0.82, 0.23), Vector2(0.028, 0.047), 0.0020)
		_uv_ellipse(light_v, light_n, light_i, Vector2(0.82, 0.72), Vector2(0.023, 0.040), 0.0020)
	else:
		_uv_ellipse(dark_v, dark_n, dark_i, Vector2(0.56, 0.57), Vector2(0.22, 0.25), 0.0010)
		_uv_ellipse(light_v, light_n, light_i, Vector2(0.49, 0.52), Vector2(0.068, 0.093), 0.0020)
		_uv_ellipse(light_v, light_n, light_i, Vector2(0.64, 0.64), Vector2(0.053, 0.079), 0.0020)
		_uv_crescent(light_v, light_n, light_i, Vector2(0.58, 0.57), Vector2(0.177, 0.211), 0.15 * PI, 0.90 * PI)
	# A narrow broken moon rim follows the forewing's outside edge.
	for section in range(3):
		var start := 0.12 + section * 0.255
		var offset := light_v.size()
		for j in range(10):
			var t := float(j) / 9.0
			var v := start + 0.22 * t
			for u: float in [0.905 - 0.018 * sin(PI * t), 0.919 - 0.018 * sin(PI * t)]:
				_uv_vertex(light_v, light_n, Vector2(u, v), 0.0020)
			if j > 0:
				var a := offset + (j - 1) * 2
				light_i.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	return [_array_mesh(dark_v, dark_n, PackedColorArray(), dark_i), _array_mesh(light_v, light_n, PackedColorArray(), light_i)]


func _uv_vertex(vertices: PackedVector3Array, normals: PackedVector3Array, uv: Vector2, lift: float) -> void:
	var n := _wing_normal(0, uv.x, uv.y)
	vertices.append(_wing_point(0, uv.x, uv.y) + n * lift)
	normals.append(n)


func _uv_ellipse(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, center: Vector2, radius: Vector2, lift: float) -> void:
	const RINGS := 4
	const SIDES := 28
	var base := vertices.size()
	_uv_vertex(vertices, normals, center, lift)
	for ring in range(1, RINGS + 1):
		for i in range(SIDES):
			var a := TAU_F * float(i) / SIDES
			var uv := center + Vector2(radius.x * cos(a), radius.y * sin(a)) * (float(ring) / RINGS)
			_uv_vertex(vertices, normals, uv, lift)
	for i in range(SIDES):
		indices.append_array(PackedInt32Array([base, base + 1 + i, base + 1 + (i + 1) % SIDES]))
	for ring in range(RINGS - 1):
		for i in range(SIDES):
			var a := base + 1 + ring * SIDES + i
			var b := base + 1 + ring * SIDES + (i + 1) % SIDES
			indices.append_array(PackedInt32Array([a, b, a + SIDES, b, b + SIDES, a + SIDES]))


func _uv_crescent(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, center: Vector2, radius: Vector2, begin: float, end: float) -> void:
	var base := vertices.size()
	for i in range(29):
		var t := float(i) / 28.0
		var angle := lerpf(begin, end, t)
		var pinch := pow(maxf(sin(PI * t), 0.0), 0.72)
		var outer := center + Vector2(radius.x * cos(angle), radius.y * sin(angle))
		var inner := center + Vector2(radius.x * ((1.0 - 0.56 * pinch) * cos(angle) - 0.16 * pinch), radius.y * (1.0 - 0.08 * pinch) * sin(angle))
		_uv_vertex(vertices, normals, outer, 0.0023)
		_uv_vertex(vertices, normals, inner, 0.0023)
		if i > 0:
			var a := base + (i - 1) * 2
			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))


func _vein_mesh(part: int) -> ArrayMesh:
	var paths: Array = []
	var widths: Array = []
	var tints: Array = []
	var vein := Color("888787")
	for tip: float in [0.09, 0.31, 0.54, 0.76, 0.93]:
		var path := PackedVector3Array()
		for i in range(12):
			var t := float(i) / 11.0
			var u := lerpf(0.06, 0.90, t)
			var v := lerpf(0.48, tip, smoothstep(0.0, 1.0, t))
			path.append(_wing_point(part, u, v) + _wing_normal(part, u, v) * 0.0015)
		paths.append(path)
		widths.append(0.00115)
		tints.append(vein)
		var branch := PackedVector3Array()
		for i in range(6):
			var t := float(i) / 5.0
			var u := lerpf(0.55, 0.83, t)
			var v := lerpf(lerpf(0.48, tip, 0.55), clampf(tip + 0.055, 0.0, 1.0), t)
			branch.append(_wing_point(part, u, v) + _wing_normal(part, u, v) * 0.0015)
		paths.append(branch)
		widths.append(0.00075)
		tints.append(vein)
	# Warm, broken edging and a shaded crease follow the folded forewing.
	for section in range(3):
		var edge := PackedVector3Array()
		for i in range(10):
			var v := 0.035 + float(section) * 0.315 + 0.29 * float(i) / 9.0
			var u := 0.982
			edge.append(_wing_point(part, u, v) + _wing_normal(part, u, v) * 0.0014)
		paths.append(edge)
		widths.append(0.0020)
		tints.append(Color("b59561"))
	if part == 0:
		var crease := PackedVector3Array()
		for i in range(18):
			var u := lerpf(0.05, 0.96, float(i) / 17.0)
			var v := 0.17 + 0.04 * sin(PI * u)
			crease.append(_wing_point(part, u, v) + _wing_normal(part, u, v) * 0.0014)
		paths.append(crease)
		widths.append(0.0015)
		tints.append(Color("6d6257"))
		# Small scale ridges catch light beside the crease at close range.
		for i in range(10):
			var u := 0.16 + 0.075 * i
			var ridge := PackedVector3Array()
			for j in range(3):
				var t := float(j) * 0.5
				var ru := u + 0.013 * t
				var rv := 0.22 + 0.044 * t + 0.04 * sin(PI * u)
				ridge.append(_wing_point(part, ru, rv) + _wing_normal(part, ru, rv) * 0.0014)
			paths.append(ridge)
			widths.append(0.0008)
			tints.append(Color("a18d72"))
	return _tube_mesh(paths, widths, tints)


func _array_mesh(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _tube_mesh(paths: Array, widths: Array, tints: Array = []) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	const SIDES := 5
	for path_i in range(paths.size()):
		var path: PackedVector3Array = paths[path_i]
		if path.size() < 2:
			continue
		var base := vertices.size()
		for i in range(path.size()):
			var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var ref := Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.90 else Vector3.RIGHT
			var a := tangent.cross(ref).normalized()
			var b := tangent.cross(a).normalized()
			var t := float(i) / float(path.size() - 1)
			var radius: float = float(widths[path_i]) * lerpf(0.55, 1.0, maxf(sin(PI * t), 0.0))
			for j in range(SIDES):
				var angle := TAU_F * float(j) / SIDES
				var n := a * cos(angle) + b * sin(angle)
				vertices.append(path[i] + radius * n)
				normals.append(n)
				if not tints.is_empty():
					colors.append(tints[path_i])
		for i in range(path.size() - 1):
			for j in range(SIDES):
				var a := base + i * SIDES + j
				var b := base + i * SIDES + (j + 1) % SIDES
				indices.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))
	return _array_mesh(vertices, normals, colors, indices)
