extends RefCounted
## Curved petioles and rolled, heart-shaped leaflets for the Reach.
## Append to a dedicated sculpt, then mount the batch in route coordinates.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SHADER := preload("res://features/hollow/glen/land/hero_clover.gdshader")

## Tint is linear, as in sculpt.gd. The root may sit a little below the soil.
## Hero plants and the cheaper forms share their silhouette and material.
static func append(s: SCULPT, dew: SCULPT.Surface, at: Vector3, size: float,
		turn: float, tint: Color, detailed := true) -> void:
	var lean := Vector3(cos(turn), 0.0, sin(turn))
	var joint := at + lean * size * 0.48 + Vector3.UP * size * 1.50
	var stem := tint.darkened(0.27)
	if detailed:
		s.tube(s.herbs, [at, at + lean * size * 0.025 + Vector3.UP * size * 0.60,
			at + lean * size * 0.20 + Vector3.UP * size * 1.27, joint],
			[size * 0.047, size * 0.039, size * 0.029, size * 0.018], stem, 8, 3, 0.045)
	else:
		s.tube(s.herbs, [at, at + lean * size * 0.10 + Vector3.UP * size * 0.98, joint],
			[size * 0.044, size * 0.031, size * 0.018], stem, 5, 2)
	for k in 3:
		var a := turn + TAU * float(k) / 3.0 + float([0.0, -0.045, 0.035][k])
		var slope: float = [0.16, 0.09, -0.12][k] + 0.035 * sin(turn + float(k))
		var direction := Vector3(cos(a), slope, sin(a)) * size * (0.92 - float(k) * 0.025)
		var width := size * (0.51 - float(k) * 0.015)
		var lift := size * (0.13 + float(k) * 0.012)
		var curl := size * float([0.085, 0.105, 0.195][k])
		var colour := tint.lightened(float(k) * 0.018)
		_leaf(s, joint, direction, width, lift, curl, colour, detailed)
		if detailed and k != 1:
			var across := 0.10 if k == 0 else -0.14
			var t := 0.58 if k == 0 else 0.66
			var side := Vector3.UP.cross(direction).normalized()
			var radius := size * (0.025 if k == 0 else 0.018)
			var p := joint + direction * t + side * across * width
			p.y += _height(t, across, width, lift, curl) + radius * 0.40
			_drop(dew, p, radius)

## A shallow dome, tapered central fold, soft lip and a real underside.
static func _height(t: float, across: float, width: float, lift: float, curl: float) -> float:
	var bend := smoothstep(0.64, 1.0, t)
	return lift * sin(clampf(t, 0.0, 1.0) * PI) * (1.0 - 0.14 * across * across) \
		- width * 0.13 * across * across - curl * bend * bend

static func _leaf(s: SCULPT, root: Vector3, direction: Vector3, width: float, lift: float,
		curl: float, tint: Color, detailed: bool) -> void:
	var side := Vector3.UP.cross(direction).normalized()
	var sides := 20 if detailed else 12
	var centre := s.foliage.vertex(root + direction * 0.53 + Vector3.UP * _height(0.53, 0.0, width, lift, curl),
		Vector2(0.0, 0.53), tint)
	var radii: Array = [0.34, 0.68, 1.0, 1.015, 0.67] if detailed else [0.63, 1.0, 1.01]
	var unders: Array = [0.0, 0.0, 0.0, 0.038, 0.090] if detailed else [0.0, 0.0, 0.055]
	var previous := -1
	for ring in radii.size():
		var r: float = radii[ring]
		var under: float = unders[ring]
		var start := s.foliage.count
		for j in sides:
			var a := TAU * float(j) / sides
			# A rounded heart with a small cleft at the outer end.
			var x := pow(absf(sin(a)), 3.0) * signf(sin(a)) * r
			var outline_t := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.53, outline_t, r)
			var y := _height(t, x, width, lift, curl) - under * width
			var colour := tint.darkened(under * 1.8)
			# Vertex alpha marks the underside without enabling transparency.
			colour.a = 1.0 - clampf(under * 9.0, 0.0, 0.9)
			s.foliage.vertex(root + direction * t + side * x * width + Vector3.UP * y, Vector2(x, t), colour)
		for j in sides:
			var n := (j + 1) % sides
			if previous < 0:
				s.foliage.tri(centre, start + j, start + n)
			else:
				s.foliage.quad(previous + j, start + j, start + n, previous + n)
		previous = start
	var back_colour := tint.darkened(0.16)
	back_colour.a = 0.10
	var back := s.foliage.vertex(root + direction * 0.53 +
		Vector3.UP * (_height(0.53, 0.0, width, lift, curl) - width * 0.095),
		Vector2(0.0, 0.53), back_colour)
	for j in sides:
		s.foliage.tri(back, previous + (j + 1) % sides, previous + j)

static func _drop(out: SCULPT.Surface, at: Vector3, radius: float) -> void:
	var previous := -1
	for i in 5:
		var phi := 0.005 + (PI - 0.010) * float(i) / 4.0
		var start := out.count
		for j in 7:
			var a := TAU * float(j) / 7.0
			out.vertex(at + Vector3(cos(a) * sin(phi), cos(phi) * 0.55, sin(a) * sin(phi)) * radius)
		if previous >= 0:
			for j in 7:
				var n := (j + 1) % 7
				out.quad(previous + j, previous + n, start + n, start + j)
		previous = start

static func material(stem_mode := false, fine_detail := true, dew_mode := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("stem_mode", stem_mode)
	mat.set_shader_parameter("fine_detail", fine_detail)
	mat.set_shader_parameter("dew_mode", dew_mode)
	mat.set_shader_parameter("near_hide", 0.42)
	mat.set_shader_parameter("near_full", 0.95)
	mat.set_shader_parameter("edge_motion", 0.012)
	return mat

## Three draws per spatial batch. No collision, processing or shadow passes.
static func mount(parent: Node3D, s: SCULPT, dew: SCULPT.Surface, fine_detail := true) -> Node3D:
	var group := Node3D.new()
	group.name = "CurledClover"
	parent.add_child(group)
	if s.foliage.count > 0:
		_mesh(group, s.foliage.finish(material(false, fine_detail)), "HeartLeaves")
	if s.herbs.count > 0:
		_mesh(group, s.herbs.finish(material(true, fine_detail)), "CurvedPetioles")
	if dew.count > 0:
		_mesh(group, dew.finish(material(false, fine_detail, true)), "Dew")
	return group

static func _mesh(parent: Node3D, mesh: Mesh, label: String) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
