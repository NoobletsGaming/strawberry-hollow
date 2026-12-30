extends Node3D
## A living cutting for the nursery and raft. The flower inherits the same
## visual traits as a garden bed. Split wet roots and a side shoot make the
## cutting legible even before its first bud opens. The caller owns growth.

const FORM := preload("res://features/hollow/glen/blooms/flower_form.gd")
const BLOOM := preload("res://features/hollow/glen/blooms/bloom.gdshader")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SHOOT := preload("res://features/hollow/glen/blooms/river_sprout.gdshader")
const DARK := ["bb443f", "b56a15", "7552a4", "bb8547", "a84472", "388460", "365fa7", "643263"]
const LIGHT := ["ffb09c", "ffda76", "d2b1ff", "fff0c7", "f7add1", "b4ebbf", "a8d8ff", "c598c8"]
const SEASONS := [0.0, 0.04, 0.62, 0.32]

static var _flowers: Dictionary = {}
static var _shoot_mesh: ArrayMesh
static var _shoot_material: ShaderMaterial

var _built := false
var _occupied := false
var _index := 0
var _species := 0
var _form := 0
var _colour := 0
var _pattern := 0
var _seed := 0
var _lean := 0.0
var _growth := 0.0
var _thirsty := false
var _season := 0
var _focused := false
var _droop := 0.0
var _time := 0.0
var _yaw := 0.0
var _bend := Vector2.ZERO
var _last_pose := -1.0
var _flower: MeshInstance3D
var _fork: MeshInstance3D
var _surface: ShaderMaterial


## Local origin is the soil contact, in the scale supplied by plant_mount().
## Index only varies the breeze. Repeated calls are safe.
func setup(index: int = 0) -> void:
	if _built:
		return
	_index = index
	_surface = ShaderMaterial.new()
	_surface.shader = BLOOM
	_flower = MeshInstance3D.new()
	_flower.name = "InheritedFlower"
	_flower.material_override = _surface
	_flower.custom_aabb = AABB(Vector3(-0.72, -0.10, -0.72), Vector3(1.44, 1.55, 1.44))
	add_child(_flower)
	_fork = MeshInstance3D.new()
	_fork.name = "WetSplitAndYoungLeaves"
	_fork.mesh = _shoot()
	_fork.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fork)
	_built = true
	_apply(true)


## Accepts the same plant dictionary as bed.present(). An empty dictionary
## hides the cutting. Growth zero still shows the small rooted cutting.
func present(plant: Dictionary, growth: float, thirsty: bool, season: int, focused: bool = false) -> void:
	var was_occupied := _occupied
	var old_species := _species
	var old_form := _form
	var old_colour := _colour
	var old_pattern := _pattern
	var old_seed := _seed
	var old_season := _season
	_occupied = not plant.is_empty()
	_growth = clampf(growth, 0.0, 1.0) if is_finite(growth) else 0.0
	_thirsty = thirsty
	_season = posmod(season, SEASONS.size())
	_focused = focused
	if _occupied:
		_species = maxi(0, FORM.SPECIES.find(String(plant.get("species", "bell"))))
		_form = clampi(int(plant.get("form", 0)), 0, 2)
		_colour = clampi(int(plant.get("color", 0)), 0, DARK.size() - 1)
		_pattern = clampi(int(plant.get("pattern", 0)), 0, 3)
		_seed = maxi(0, int(plant.get("seed", 0)))
		var lean := float(plant.get("lean", 0.0))
		_lean = clampf(lean, -1.0, 1.0) if is_finite(lean) else 0.0
		if not was_occupied or old_species != _species or old_form != _form or old_seed != _seed:
			_droop = 1.0 if thirsty else 0.0
	var changed := not was_occupied or old_species != _species or old_form != _form \
		or old_colour != _colour or old_pattern != _pattern or old_seed != _seed or old_season != _season
	if _built:
		_apply(changed)


static func _flower_mesh(species: int, form: int) -> ArrayMesh:
	var key := species * 3 + form
	if not _flowers.has(key):
		_flowers[key] = FORM.new().build(species, form)
	return _flowers[key]


func _apply(appearance: bool) -> void:
	_flower.visible = _occupied
	_fork.visible = _occupied
	if not _occupied:
		return
	if appearance:
		var mesh := _flower_mesh(_species, _form)
		if _flower.mesh != mesh:
			_flower.mesh = mesh
			_last_pose = -1.0
		_yaw = (fposmod(float(_seed) * 0.61803398875, 1.0) - 0.5) * 0.78
		_flower.rotation.y = _yaw
		_surface.set_shader_parameter(&"pigment_dark", Color(DARK[_colour]))
		_surface.set_shader_parameter(&"pigment_light", Color(LIGHT[_colour]))
		_surface.set_shader_parameter(&"pattern", _pattern)
		_surface.set_shader_parameter(&"petal_species", _species)
		_surface.set_shader_parameter(&"variation", float(_seed % 1024) / 1024.0)
		_surface.set_shader_parameter(&"season", SEASONS[_season])
	_pose()
	if appearance:
		_motion(12.0)


func _pose() -> void:
	if _last_pose == _growth:
		return
	_last_pose = _growth
	var natural := _growth * 5.0
	var lower := mini(4, floori(natural))
	var weight := smoothstep(0.0, 1.0, natural - lower)
	for i in 5:
		var value := 0.0
		if i + 1 == lower:
			value = 1.0 - weight
		elif i + 1 == lower + 1:
			value = weight
		_flower.set_blend_shape_value(i, value)
	_surface.set_shader_parameter(&"petal_open", clampf((natural - 3.0) * 0.5, 0.0, 1.0))
	_surface.set_shader_parameter(&"bud_colour", smoothstep(0.51, 0.82, _growth))


func _motion(hour: float) -> void:
	var phase := float((_seed + _index * 97) % 997) * 0.117
	var breeze := sin(_time * 1.54 + phase) + 0.31 * sin(_time * 2.71 + phase * 0.7)
	var strength := 0.020 + 0.008 * cos(hour * TAU / 24.0)
	_bend = Vector2(_lean * 0.17 + strength * breeze, 0.014 * breeze + 0.39 * _droop)
	_surface.set_shader_parameter(&"bend", Vector4(_bend.x, _bend.y, 0.3 if _thirsty else 0.0, 1.0 if _focused else 0.0))
	# The low split shares the same rooted tilt, with less travel than the tip.
	var angle := _bend.length()
	var tilt := Basis.IDENTITY
	if angle > 0.00001:
		tilt = Basis(Vector3(_bend.y, 0.0, -_bend.x) / angle, angle * 0.38)
	var spread := lerpf(0.57, 1.0, _growth)
	var rise := lerpf(0.36, 1.0, _growth)
	_fork.basis = Basis(Vector3.UP, _yaw) * tilt * Basis.from_scale(Vector3(spread, rise, spread))


func advance(delta: float, hour: float) -> void:
	if not _built or not _occupied or not is_finite(delta) or delta < 0.0:
		return
	_time = fposmod(_time + delta, 4096.0)
	_droop = move_toward(_droop, 1.0 if _thirsty else 0.0, delta * (0.73 if _thirsty else 1.8))
	_motion(fposmod(hour, 24.0) if is_finite(hour) else 12.0)


## The selected anther on the current morph, in cutting-local coordinates.
## It is useful as a close-up mark once the flower opens.
func bloom_contact() -> Vector3:
	if not _built or not _occupied or _flower.mesh == null:
		return Vector3.ZERO
	var data: Dictionary = _flower.mesh.get_meta(&"glen_pollen", {})
	if data.is_empty():
		return Vector3.ZERO
	var poses: PackedVector3Array = data.poses
	var value := _growth * 5.0
	var lower := mini(4, floori(value))
	var weight := smoothstep(0.0, 1.0, value - lower)
	var p := poses[lower].lerp(poses[lower + 1], weight)
	var angle := _bend.length()
	if angle > 0.00001:
		p = p.rotated(Vector3(_bend.y, 0.0, -_bend.x) / angle, angle)
	return _flower.transform * p


static func _tint(hex: String, tissue: float) -> Color:
	var c := Color(hex).srgb_to_linear()
	c.a = tissue
	return c


static func _leaf(s: SCULPT, root: Vector3, reach: Vector3, width: float) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var up := (Vector3.UP * 0.80 + Vector3.BACK * 0.60).slide(reach.normalized()).normalized()
	var last := -1
	for row in 7:
		var t := float(row) / 6.0
		var w := width * (0.015 + pow(maxf(0.0, sin(PI * t)), 0.68))
		var centre := root + reach * t + up * width * 0.48 * sin(PI * t)
		var start: int = s.herbs.count
		for j in 6:
			var a := TAU * float(j) / 6.0
			var x := cos(a)
			var p := centre + side * x * w + up * w * (0.21 * sin(a) - 0.10 * x * x)
			var c := Color("78993c").lerp(Color("b1c363"), t * 0.32 + (1.0 - absf(x)) * 0.12)
			var linear := c.srgb_to_linear()
			linear.a = 0.75
			s.herbs.vertex(p, Vector2(x, t), linear)
		if last >= 0:
			for j in 6:
				var n := (j + 1) % 6
				s.herbs.quad(last + j, last + n, start + n, start + j)
		last = start


static func _bead(s: SCULPT, at: Vector3, radius: float) -> void:
	var last := -1
	for row in 5:
		var phi := 0.006 + (PI - 0.012) * float(row) / 4.0
		var start: int = s.herbs.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			var p := Vector3(cos(a) * sin(phi), 0.68 * cos(phi), sin(a) * sin(phi)) * radius
			s.herbs.vertex(at + p, Vector2.ZERO, _tint("bed8a4", 0.25))
		if last >= 0:
			for j in 8:
				var n := (j + 1) % 8
				s.herbs.quad(last + j, last + n, start + n, start + j)
		last = start


static func _shoot() -> ArrayMesh:
	if _shoot_mesh != null:
		return _shoot_mesh
	if _shoot_material == null:
		_shoot_material = ShaderMaterial.new()
		_shoot_material.shader = SHOOT
	var s := SCULPT.new()
	var stem := _tint("769143", 1.0)
	var root := _tint("9a7044", 1.0)
	# Two low roots dive into the wet earth, with a green lateral shoot rising
	# from their junction. The inherited flower stem forms the other fork.
	s.tube(s.herbs, [Vector3(-0.125, -0.038, 0.030), Vector3(-0.067, 0.012, 0.018),
		Vector3(0, 0.025, 0), Vector3(0.092, -0.034, -0.018)],
		[0.002, 0.009, 0.013, 0.002], root, 6, 3)
	s.tube(s.herbs, [Vector3(0, -0.017, 0), Vector3(-0.020, 0.052, 0.006),
		Vector3(-0.049, 0.122, 0.018), Vector3(-0.094, 0.202, 0.027)],
		[0.014, 0.011, 0.0075, 0.004], stem, 7, 3, 0.06)
	s.tube(s.herbs, [Vector3(0.005, 0.010, -0.003), Vector3(0.043, 0.068, -0.019),
		Vector3(0.086, 0.105, -0.029)], [0.008, 0.006, 0.0028], stem, 6, 3)
	# A pale raised fibre follows the front of the split stem.
	s.tube(s.herbs, [Vector3(-0.004, 0.012, 0.012), Vector3(-0.026, 0.060, 0.015),
		Vector3(-0.055, 0.125, 0.024), Vector3(-0.094, 0.202, 0.030)],
		[0.0023, 0.0021, 0.0015, 0.0006], _tint("a8bc64", 1.0), 5, 2)
	var leaf_root := Vector3(-0.020, 0.052, 0.006)
	var leaf_reach := Vector3(-0.125, 0.045, 0.032)
	var leaf_width := 0.046
	_leaf(s, leaf_root, leaf_reach, leaf_width)
	_leaf(s, Vector3(-0.049, 0.122, 0.018), Vector3(0.050, 0.048, 0.075), 0.039)
	_leaf(s, Vector3(-0.094, 0.202, 0.027), Vector3(-0.050, 0.062, 0.015), 0.027)
	_leaf(s, Vector3(0.043, 0.068, -0.019), Vector3(0.087, 0.035, -0.035), 0.034)
	var up := (Vector3.UP * 0.80 + Vector3.BACK * 0.60).slide(leaf_reach.normalized()).normalized()
	var wet_point := leaf_root + leaf_reach * 0.55 + up * (leaf_width * 0.68)
	_bead(s, wet_point, 0.0075)
	_shoot_mesh = s.herbs.finish(_shoot_material)
	return _shoot_mesh
