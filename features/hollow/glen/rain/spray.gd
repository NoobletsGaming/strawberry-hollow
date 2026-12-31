extends Node3D
## One small living patch on the lip of a pool. The caller owns the seed,
## growth and opening conditions. Everything animated here is a local response.

const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const BED := preload("res://features/hollow/glen/blooms/bed.gd")
const FORM := preload("res://features/hollow/glen/blooms/flower_form.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/bloom.gdshader")
const RINGS := preload("res://features/hollow/glen/visitors/rain/skipper.gd").MARKS

const MAIN_SCALE := 0.22
const ROOT_DEPTH := -0.003
const SPRIG_ROOTS := [Vector3(-0.023, ROOT_DEPTH, 0.015), Vector3(0.025, ROOT_DEPTH, -0.016)]
const SEASONS := [0.0, 0.04, 0.62, 0.32]

static var _sprig_mesh: ArrayMesh

var _ready_view := false
var _side := 0
var _code := ""
var _season := -1
var _preview := false
var _growth := 0.0
var _openness := 0.0
var _species := 0
var _pose_value := -1.0
var _pose_growth := -1.0
var _lift := Vector3.ZERO
var _crown := Vector3.ZERO
var _phase := 0.0
var _tilt := Vector2.ZERO
var _velocity := Vector2.ZERO
var _bend := Vector2.ZERO
var _flower: MeshInstance3D
var _surface: ShaderMaterial
var _sprig_surface: ShaderMaterial
var _sprigs: Array[MeshInstance3D] = []

func setup(side: int) -> void:
	if _ready_view:
		return
	_side = posmod(side, 2)
	_phase = 0.6 + float(_side) * 2.3
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE
	_sprig_surface = ShaderMaterial.new()
	_sprig_surface.shader = SURFACE
	_sprig_surface.set_shader_parameter(&"petal_open", 0.0)
	_sprig_surface.set_shader_parameter(&"bud_colour", 0.9)
	_flower = MeshInstance3D.new()
	_flower.name = "Flower"
	_flower.material_override = _surface
	_flower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flower.position = Vector3(0.0, ROOT_DEPTH, 0.0)
	_flower.scale = Vector3.ONE * MAIN_SCALE
	_flower.visible = false
	add_child(_flower)
	if _sprig_mesh == null:
		_sprig_mesh = SprigBuilder.new().build()
	for i in range(2):
		var sprig := MeshInstance3D.new()
		sprig.name = "Shoot%d" % i
		sprig.mesh = _sprig_mesh
		sprig.material_override = _sprig_surface
		sprig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sprig.position = SPRIG_ROOTS[i]
		sprig.rotation.y = (0.35 if _side == 0 else -0.35) + (1.25 if i == 0 else 4.5)
		sprig.visible = false
		add_child(sprig)
		_sprigs.append(sprig)
	_ready_view = true

func present(code: String, growth: float, openness: float, season: int, preview: bool) -> void:
	if not _ready_view:
		return
	if not BOOK.valid(code):
		_code = ""
		_flower.visible = false
		for sprig in _sprigs:
			sprig.visible = false
		_tilt = Vector2.ZERO
		_velocity = Vector2.ZERO
		_pose_value = -1.0
		return
	var changed := code != _code
	if changed:
		_code = code
		_pose_value = -1.0
		_tilt = Vector2.ZERO
		_velocity = Vector2.ZERO
		# The same four inherited traits drive the existing flower renderer.
		var token := _side
		for i in range(4):
			token = token * 6 + BOOK.gene(code, i)
		var looks := BOOK.looks(code, token, false)
		_species = FORM.SPECIES.find(looks.species)
		var form: int = looks.form
		var key := _species * 3 + form
		# Share the bed's mesh cache, including its six poses. This is the same
		# cache populated by bed.present(), so a line change never rebakes it twice.
		if not BED._flowers.has(key):
			BED._flowers[key] = FORM.new().build(_species, form)
		_flower.mesh = BED._flowers[key]
		_flower.rotation.y = (float(token % 23) / 22.0 - 0.5) * 0.55
		var colour := clampi(int(looks.color), 0, BED.DARK.size() - 1)
		for material: ShaderMaterial in [_surface, _sprig_surface]:
			material.set_shader_parameter(&"pigment_dark", Color(BED.DARK[colour]))
			material.set_shader_parameter(&"pigment_light", Color(BED.LIGHT[colour]))
			material.set_shader_parameter(&"pattern", int(looks.pattern))
			material.set_shader_parameter(&"petal_species", _species)
			material.set_shader_parameter(&"variation", float(token % 1024) / 1024.0)
	var which_season := posmod(season, 4)
	if changed or which_season != _season:
		_season = which_season
		_surface.set_shader_parameter(&"season", SEASONS[_season])
		_sprig_surface.set_shader_parameter(&"season", SEASONS[_season])
	_preview = preview
	var prior_growth := _growth
	_growth = 1.0 if preview else clampf(growth, 0.0, 1.0) if is_finite(growth) else 0.0
	_openness = 1.0 if preview else clampf(openness, 0.0, 1.0) if is_finite(openness) else 0.0
	_flower.visible = true
	_pose()
	if changed or not is_equal_approx(_growth, prior_growth):
		_sprout()
	if changed:
		_motion()

func _pose() -> void:
	var natural := _growth * 5.0
	var value := 3.0 + (natural - 3.0) * _openness if natural > 3.0 else natural
	if is_equal_approx(value, _pose_value) and is_equal_approx(_growth, _pose_growth):
		return
	_pose_value = value
	_pose_growth = _growth
	var lower := mini(4, floori(value))
	var mix_value := smoothstep(0.0, 1.0, value - lower)
	for i in range(5):
		var weight := 0.0
		if i + 1 == lower:
			weight = 1.0 - mix_value
		elif i + 1 == lower + 1:
			weight = mix_value
		_flower.set_blend_shape_value(i, weight)
	var posed: Vector3 = FORM.spine(_species, lower, 1.0).lerp(FORM.spine(_species, lower + 1, 1.0), mix_value)
	var natural_lower := mini(4, floori(natural))
	var natural_mix := smoothstep(0.0, 1.0, natural - natural_lower)
	_crown = FORM.spine(_species, natural_lower, 1.0).lerp(FORM.spine(_species, natural_lower + 1, 1.0), natural_mix)
	_lift = _crown - posed
	_surface.set_shader_parameter(&"lift", _lift)
	_surface.set_shader_parameter(&"petal_open", clampf((value - 3.0) * 0.5, 0.0, 1.0))
	_surface.set_shader_parameter(&"bud_colour", smoothstep(0.51, 0.82, _growth))

func _sprout() -> void:
	for i in range(_sprigs.size()):
		var amount := smoothstep(0.05, 0.65, _growth) if i == 0 else smoothstep(0.34, 1.0, _growth)
		_sprigs[i].visible = amount > 0.015
		_sprigs[i].scale = Vector3.ONE * maxf(0.001, amount * (0.86 if i == 0 else 0.70))

func touch() -> void:
	if not _ready_view or _code.is_empty() or _preview:
		return
	# A rooted, damped nod. Repeated touches add a bounded impulse rather than
	# snapping the flower back to its first pose.
	_velocity = (_velocity + Vector2(3.8 if _side == 0 else -3.8, 1.45) * (0.55 + 0.45 * _growth)).limit_length(5.5)

## One impulse for each played note, including when sound is muted. The rings
## and bank share the hollow's XZ frame. Slightly fan the directions apart so
## the three small gestures remain legible from the opposite bank.
func answer(index: int) -> void:
	if not _ready_view or index < 0 or index >= RINGS.size() or _preview \
			or _code.is_empty() or _growth < 1.0 or _openness < 1.0:
		return
	if not is_instance_valid(_flower) or _flower.mesh == null or not _flower.is_visible_in_tree():
		return
	var root_xz := Vector2(position.x, position.z)
	var aim: Vector2 = RINGS[index] - root_xz
	var middle: Vector2 = RINGS[1] - root_xz
	if aim.length_squared() < 0.000001 or middle.length_squared() < 0.000001:
		return
	aim = aim.normalized()
	middle = middle.normalized()
	aim = (aim + Vector2(-middle.y, middle.x) * float(index - 1) * 0.30).normalized()
	# Bend is expressed in the flower's rotated local frame, the same frame
	# used by crown() and the shader. No separate transform moves the petals.
	var local := _flower.basis.orthonormalized().transposed() * Vector3(aim.x, 0.0, aim.y)
	_velocity = (_velocity + Vector2(local.x, local.z) * 3.8).limit_length(5.5)

func advance(delta: float) -> void:
	if not _ready_view or _code.is_empty() or not is_finite(delta) or delta <= 0.0:
		return
	var dt := minf(delta, 4.0)
	_phase = fposmod(_phase + minf(delta, 1.0) * 1.54, TAU)
	# Analytic underdamped spring, stable even after a slow frame.
	const DAMP := 7.0
	const OMEGA := 16.0
	var freq := sqrt(OMEGA * OMEGA - DAMP * DAMP)
	var s := sin(freq * dt)
	var c := cos(freq * dt)
	var decay := exp(-DAMP * dt)
	var old_tilt := _tilt
	_tilt = (_tilt * c + (_velocity + DAMP * _tilt) * (s / freq)) * decay
	_velocity = (_velocity * c - (DAMP * _velocity + OMEGA * OMEGA * old_tilt) * (s / freq)) * decay
	if _tilt.length_squared() > 0.0144:
		var axis := _tilt.normalized()
		_tilt = axis * 0.12
		_velocity -= axis * maxf(0.0, _velocity.dot(axis)) * 1.35
	if _tilt.length_squared() + _velocity.length_squared() < 0.000001:
		_tilt = Vector2.ZERO
		_velocity = Vector2.ZERO
	_motion()

func _motion() -> void:
	var breeze := sin(_phase + float(_side) * 0.71) + 0.26 * sin(_phase * 2.0 + 1.1)
	_bend = Vector2((0.034 if _side == 0 else -0.034) + 0.017 * breeze, 0.009 * breeze) + _tilt
	var flutter := Vector2(_tilt.x, _tilt.y) * 2.1
	_surface.set_shader_parameter(&"bend", Vector4(_bend.x, _bend.y, 0.0, 0.0))
	_surface.set_shader_parameter(&"flutter", flutter)
	_sprig_surface.set_shader_parameter(&"bend", Vector4(_bend.x * 0.65, _bend.y * 0.65, 0.0, 0.0))
	_sprig_surface.set_shader_parameter(&"flutter", flutter * 0.5)

static func _turn_point(p: Vector3, bend: Vector2) -> Vector3:
	var angle := bend.length()
	if angle < 0.00001:
		return p
	return p.rotated(Vector3(bend.y, 0.0, -bend.x) / angle, angle)

func crown() -> Vector3:
	# Same rooted rotation as bloom.gdshader. The centre of the corolla remains
	# a useful camera point even while its petals are folded or the stem nods.
	if not _ready_view or _code.is_empty():
		return Vector3.ZERO
	return _flower.transform * _turn_point(_crown, _bend)

## A compact, shared side shoot with a closed bud and three thick blades.
## UV2 follows the part and flex convention of bloom.gdshader.
class SprigBuilder:
	extends RefCounted
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var info := PackedVector2Array()
	var indices := PackedInt32Array()

	func point(p: Vector3, n: Vector3, tex: Vector2, part: float, flex: float) -> void:
		vertices.append(p)
		normals.append(n.normalized())
		uv.append(tex)
		info.append(Vector2(part, flex))

	func rows(start: int, count: int, sides: int) -> void:
		for row in range(count - 1):
			for j in range(sides):
				var a := start + row * sides + j
				var b := start + row * sides + (j + 1) % sides
				indices.append_array(PackedInt32Array([a, b, a + sides, a + sides, b, b + sides]))

	func stem() -> void:
		var start := vertices.size()
		for i in range(9):
			var t := i / 8.0
			var p := Vector3(0.012 * t * t, 0.084 * t, -0.007 * sin(PI * t))
			var radius := lerpf(0.0027, 0.0012, t)
			for j in range(7):
				var a := TAU * j / 7.0
				var n := Vector3(cos(a), 0.0, sin(a))
				point(p + n * radius, n, Vector2(j / 7.0, t), 0.0, smoothstep(0.0, 1.0, t))
		rows(start, 9, 7)

	func leaf(index: int) -> void:
		var start := vertices.size()
		var joint: float = [0.20, 0.42, 0.64][index]
		var base := Vector3(0.012 * joint * joint, 0.084 * joint, -0.007 * sin(PI * joint))
		var angle := index * 2.39996 + 0.4
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3.UP.cross(dir)
		var length: float = [0.052, 0.046, 0.036][index]
		for i in range(9):
			var t := i / 8.0
			var arch := pow(maxf(0.0, sin(PI * t)), 0.67)
			var p := base + dir * length * t + Vector3.UP * length * (0.78 * t - 0.43 * t * t)
			p += side * length * 0.06 * t * t
			for j in range(8):
				var a := TAU * j / 8.0
				var s := sin(a)
				var w := length * (0.002 + 0.38 * arch)
				var h := length * (0.001 + 0.065 * arch)
				var pos := p + side * w * s + Vector3.UP * (h * cos(a) + length * 0.12 * arch * (1.0 - s * s))
				var n := (Vector3.UP * cos(a) + side * s * 0.52 - dir * 0.18 * cos(a)).normalized()
				point(pos, n, Vector2(s + 4.0 * index, t), 1.15 if cos(a) < -0.01 else 1.0,
					smoothstep(0.0, 1.0, joint) + 0.08 * t)
		rows(start, 9, 8)

	func bud() -> void:
		var start := vertices.size()
		var base := Vector3(0.012, 0.080, 0.0)
		for i in range(8):
			var t := i / 7.0
			var arch := pow(maxf(0.0, sin(PI * t)), 0.68)
			for j in range(10):
				var a := TAU * j / 10.0
				var n := Vector3(cos(a), 0.0, sin(a))
				var r := (0.0002 + 0.009 * arch) * (0.91 + 0.09 * cos(5.0 * a))
				var p := base + Vector3.UP * 0.021 * t + n * r
				point(p, (n * arch + Vector3.UP * (2.0 * t - 1.0) * 0.6).normalized(), Vector2(sin(a), t),
					3.15 if cos(a) < -0.6 else 3.0, 1.0)
		rows(start, 8, 10)

	func build() -> ArrayMesh:
		stem()
		for i in range(3):
			leaf(i)
		bud()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = info
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
