extends Node3D
## A read-only view of one Glade bed. The owner supplies the saved plant and
## time, and commits every action. This node only animates the immediate reply.

const FORM := preload("res://features/hollow/glen/blooms/flower_form.gd")
const BLOOM := preload("res://features/hollow/glen/blooms/bloom.gdshader")
const SOIL := preload("res://features/hollow/glen/blooms/soil.gdshader")
const COVER := preload("res://features/hollow/glen/blooms/groundcover.gd")
const ROOTS := preload("res://features/hollow/glen/blooms/roots.gd")
const SPECIES := ["bell", "star", "cup", "lantern", "plume", "moon"]
const DARK := ["bb443f", "b56a15", "7552a4", "bb8547", "a84472", "388460", "365fa7", "643263"]
const LIGHT := ["ffb09c", "ffda76", "d2b1ff", "fff0c7", "f7add1", "b4ebbf", "a8d8ff", "c598c8"]
const ROOT_Y := 0.052
const RESPONSE := 1.55
const BREATH_DURATION := 1.35

static var _flowers: Dictionary = {}
static var _soils: Dictionary = {}
static var _stone: SphereMesh
static var _stone_material: StandardMaterial3D
static var _spark_mesh: SphereMesh
static var _spark_materials: Dictionary = {}
static var _cover_mesh: ArrayMesh
static var _cover_surface: ShaderMaterial
static var _root_mesh: ArrayMesh

var _index := 0
var _ready_view := false
var _flower: MeshInstance3D
var _soil: MeshInstance3D
var _roots: MeshInstance3D
var _surface: ShaderMaterial
var _earth: ShaderMaterial
var _fruit: Node3D
var _sparks: Array[MeshInstance3D] = []
var _species := 0
var _shape := 0
var _seed := 0
var _lean := 0.0
var _growth := 0.0
var _thirsty := false
var _droop := 0.0
var _wet := 0.0
var _focus := false
var _elapsed := 0.0
var _age := RESPONSE
var _transplant := 1.0
var _action := ""
var _bend := Vector2.ZERO
var _head := Vector3.ZERO
var _lift := Vector3.ZERO
var _opening := 1.0
var _open_target := 1.0
var _dew_age := RESPONSE
var _aim := Vector3.INF
var _aim_amount := 0.0
var _nod := Vector3.ZERO
var _touch_site := 0
var _breath_age := BREATH_DURATION
var _breath := 0.0
var _breath_from := 0.0
var _breath_power := 0.0
var _invite := 0.0
var _invite_target := 0.0


func setup(index: int) -> void:
	if _ready_view:
		return
	_index = clampi(index, 0, 6)
	_ready_view = true
	_earth = ShaderMaterial.new()
	_earth.shader = SOIL
	_soil = MeshInstance3D.new()
	_soil.name = "Loam"
	_soil.mesh = _soil_mesh(_index)
	_soil.material_override = _earth
	add_child(_soil)
	_make_grains()
	_make_cover()
	if _root_mesh == null:
		_root_mesh = ROOTS.build()
	_roots = MeshInstance3D.new()
	_roots.name = "RootCollar"
	_roots.mesh = _root_mesh
	_roots.material_override = _earth
	_roots.position.y = ROOT_Y
	_roots.rotation.y = _index * 0.81
	_roots.visible = false
	add_child(_roots)
	_surface = ShaderMaterial.new()
	_surface.shader = BLOOM
	_flower = MeshInstance3D.new()
	_flower.name = "Flower"
	_flower.position.y = ROOT_Y
	_flower.material_override = _surface
	_flower.visible = false
	add_child(_flower)
	_fruit = Node3D.new()
	_fruit.name = "SeedPods"
	add_child(_fruit)
	_make_fruit()
	_fruit.visible = false
	for i in 9:
		var spark := MeshInstance3D.new()
		spark.name = "Reply%02d" % i
		spark.mesh = _spark_shape()
		spark.visible = false
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(spark)
		_sparks.append(spark)


func present(plant: Dictionary, growth: float, thirsty: bool, season: int, focused: bool) -> void:
	if not _ready_view:
		return
	_focus = focused
	_earth.set_shader_parameter(&"focus", 1.0 if focused else 0.0)
	var had_plant := _flower.visible
	var old_seed := _seed
	var old_species := _species
	var old_shape := _shape
	_flower.visible = not plant.is_empty()
	_roots.visible = not plant.is_empty()
	if plant.is_empty():
		_fruit.visible = false
		if had_plant:
			_growth = 0.0
			_thirsty = false
			_droop = 0.0
			_dew_age = RESPONSE
			_nod = Vector3.ZERO
			_aim = Vector3.INF
			_aim_amount = 0.0
			_clear_cues()
		return
	_species = maxi(0, SPECIES.find(String(plant.get("species", "bell"))))
	_shape = clampi(int(plant.get("form", 0)), 0, 2)
	_seed = maxi(0, int(plant.get("seed", 0)))
	_lean = clampf(float(plant.get("lean", 0.0)), -1.0, 1.0)
	_growth = clampf(growth, 0.0, 1.0)
	_thirsty = thirsty
	if not had_plant or old_seed != _seed or old_species != _species or old_shape != _shape:
		# A restored or newly planted flower already has its saved posture.
		_clear_cues()
		_droop = 1.0 if thirsty else 0.0
		_bend = Vector2(_lean * 0.17, 0.39 * _droop)
	var key := _species * 3 + _shape
	if not _flowers.has(key):
		_flowers[key] = FORM.new().build(_species, _shape)
	if _flower.mesh != _flowers[key]:
		_flower.mesh = _flowers[key]
	# Seed changes on a bed can occur without a species change.
	_flower.rotation.y = (fposmod(float(_seed) * 0.61803398875, 1.0) - 0.5) * 0.78
	var colour := clampi(int(plant.get("color", 0)), 0, 7)
	_surface.set_shader_parameter(&"pigment_dark", Color(DARK[colour]))
	_surface.set_shader_parameter(&"pigment_light", Color(LIGHT[colour]))
	_surface.set_shader_parameter(&"pattern", clampi(int(plant.get("pattern", 0)), 0, 3))
	_surface.set_shader_parameter(&"petal_species", _species)
	_surface.set_shader_parameter(&"variation", float(_seed % 1024) / 1024.0)
	_surface.set_shader_parameter(&"season", [0.0, 0.04, 0.62, 0.32][posmod(season, 4)])
	_pose(_growth)
	_fruit.visible = bool(plant.get("fruit", false)) and _growth >= 0.75
	_show_motion()


func _pose(growth: float) -> void:
	# An empty bed has no mesh or blend shapes yet. Opening can still
	# advance, and present() will apply its current value when planted.
	if _flower == null or _flower.mesh == null or not _flower.visible:
		return
	var natural := clampf(growth, 0.0, 1.0) * 5.0
	var value := natural
	if value > 3.0:
		value = 3.0 + (value - 3.0) * _display_opening()
	var lower := mini(4, floori(value))
	var mix_value := smoothstep(0.0, 1.0, value - lower)
	for i in 5:
		var weight := 0.0
		if i + 1 == lower:
			weight = 1.0 - mix_value
		elif i + 1 == lower + 1:
			weight = mix_value
		_flower.set_blend_shape_value(i, weight)
	var posed: Vector3 = FORM.spine(_species, lower, 1.0).lerp(FORM.spine(_species, lower + 1, 1.0), mix_value)
	# Closing a mature flower folds its petals without shortening its stem.
	var natural_lower := mini(4, floori(natural))
	var natural_mix := smoothstep(0.0, 1.0, natural - natural_lower)
	var natural_head: Vector3 = FORM.spine(_species, natural_lower, 1.0).lerp(
		FORM.spine(_species, natural_lower + 1, 1.0), natural_mix)
	_lift = natural_head - posed
	_surface.set_shader_parameter(&"lift", _lift)
	_surface.set_shader_parameter(&"petal_open", clampf((value - 3.0) * 0.5, 0.0, 1.0))
	_surface.set_shader_parameter(&"bud_colour", smoothstep(0.51, 0.82, growth))
	_head = posed + _lift


func open_amount(value: float) -> void:
	# Only the bud and petal poses respond. Growth and thirst remain owned
	# by the caller, and the stem and root stay in place.
	_open_target = clampf(value, 0.0, 1.0)

func breathe(amount: float = 1.0) -> bool:
	# An optional, temporary hand cue. It never changes the caller's opening
	# target or a plant's saved traits. A second cue joins the current pose.
	if not _ready_view or _flower == null or not _flower.visible or _growth < 0.80:
		return false
	if not is_finite(amount) or amount <= 0.0:
		return false
	_breath_from = _breath
	_breath_power = clampf(amount, 0.0, 1.0)
	_breath_age = 0.0
	return true

func _display_opening() -> float:
	return lerpf(_opening, 1.0, _breath)

func _clear_cues() -> void:
	_transplant = 1.0
	if is_instance_valid(_flower):
		_flower.scale = Vector3.ONE
	_touch_site = 0
	_breath_age = BREATH_DURATION
	_breath = 0.0
	_breath_from = 0.0
	_breath_power = 0.0
	_invite = 0.0
	_invite_target = 0.0
	_nod = Vector3.ZERO
	_aim = Vector3.INF
	_aim_amount = 0.0
	_action = ""
	_age = RESPONSE


func aim_petal(target: Vector3, amount: float) -> void:
	# Target is in bed space. A zero amount releases the stem to its resting
	# posture. The root never moves.
	_aim = target
	_aim_amount = clampf(amount, 0.0, 1.0) if target.is_finite() else 0.0

func transplant(offset: Vector3) -> void:
	# The damp soil, moss and resident roots stay under the marker.
	# Only this plant's collar, stem and new leaves travel together.
	_flower.position = offset + Vector3.UP*ROOT_Y
	_roots.position = _flower.position

func invite_brush(weight: float) -> void:
	# The caller may update this cue every frame. Only upright, mature flowers
	# lean forward. A zero weight lets the rooted stem return to its posture.
	_invite_target = clampf(weight, 0.0, 1.0) if is_finite(weight) else 0.0
	if not _ready_view or _flower == null or not _flower.visible or _growth < 0.80 or _species not in [1, 2, 3]:
		_invite_target = 0.0


func advance(delta: float, hour: float) -> void:
	if not _ready_view or delta <= 0.0:
		return
	_elapsed += delta
	if _transplant < 1.0:
		_transplant = minf(1.0,_transplant+delta/1.08)
		var ease := smoothstep(.0,.86,_transplant)
		var size := lerpf(.46,1.0,ease)
		var settle := sin(PI*smoothstep(.62,1.0,_transplant))*.034
		_flower.scale = Vector3(size,size+settle,size)
	_age = minf(RESPONSE, _age + delta)
	_dew_age = minf(RESPONSE, _dew_age + delta)
	_wet = move_toward(_wet, 0.0, delta * 0.55)
	var was_open := _opening
	_opening = move_toward(_opening, _open_target, delta * 0.72)
	var was_breath := _breath
	_breath_age = minf(BREATH_DURATION, _breath_age + delta)
	var breath_t := _breath_age / BREATH_DURATION
	var rise := smoothstep(0.0, 0.28, breath_t)
	var fall := 1.0 - smoothstep(0.34, 1.0, breath_t)
	_breath = lerpf(_breath_from, _breath_power, rise) * fall
	if _opening != was_open or _breath != was_breath:
		_pose(_growth)
		if was_open < 0.55 and _opening >= 0.55 and _growth >= 0.80 \
				and _flower != null and _flower.visible:
			_dew_age = 0.0
			_wet = maxf(_wet, 0.44)
	_droop = move_toward(_droop, 1.0 if _thirsty else 0.0, delta * (0.73 if _thirsty else 1.8))
	_invite = move_toward(_invite, _invite_target, delta * 2.6)
	# A slow breeze is independent of maturity and the world clock. Hour only
	# changes its strength, so sleeping cannot jump the plant between poses.
	var phase := float((_seed + _index * 97) % 997) * 0.117
	var breeze := sin(_elapsed * 1.54 + phase) + 0.31 * sin(_elapsed * 2.71 + phase * 0.7)
	var strength := 0.020 + 0.008 * cos(hour * TAU / 24.0)
	_bend = Vector2(_lean * 0.17 + strength * breeze, 0.014 * breeze + 0.39 * _droop)
	var t := _age / RESPONSE
	var tail := 1.0 - smoothstep(0.0, 1.0, t)
	if _action == "tickle":
		var recoil := exp(-_age * 3.3) * tail
		var strength_site := 1.0 if _touch_site == 0 else 0.45
		_bend += Vector2(sin(_age * 14.0) * 0.070, sin(_age * 11.0) * 0.038) * recoil * strength_site
	elif _action == "water":
		_bend.y -= sin(_age * 10.0) * 0.15 * tail
	elif _action == "brush":
		_bend.x += sin(_age * 12.0) * 0.27 * tail
	if _invite > 0.0 and _species in [1, 2, 3]:
		# Rotate toward the opening, keeping the root fixed. Account for the
		# current breeze and thirst when aiming the face toward the hand.
		var face: Vector3 = FORM.flower_face(_species)
		var forward := Vector2(face.x, face.z).normalized()
		var angle := maxf(0.0, asin(clampf(face.y, -1.0, 1.0)) - asin(0.56))
		for i in 3:
			var facing := _turn_point(face, _bend + forward * angle)
			angle = clampf(angle + asin(clampf(facing.y, -1.0, 1.0)) - asin(0.56), 0.0, 1.2)
		_bend += forward * angle * smoothstep(0.0, 1.0, _invite)
	var goal := Vector3.ZERO
	if _aim_amount > 0.0 and _flower != null and _flower.visible:
		var head_in_bed := _flower.transform * _turn_point(_head, _bend)
		var delta_to_hand := _aim - head_in_bed
		var horizontal := Vector3(delta_to_hand.x, 0.0, delta_to_hand.z).limit_length(0.08)
		var down := clampf(delta_to_hand.y, -0.18, -0.13)
		goal = _flower.basis.inverse() * (horizontal + Vector3.UP * down) * _aim_amount
	if _invite > 0.0 and _flower != null and _flower.visible:
		var anther := _flower.transform * _turn_point(_pollen_local(), _bend)
		var drop := clampf(anther.y - 0.76, 0.0, 0.24) * smoothstep(0.0, 1.0, _invite)
		goal.y = minf(goal.y, -drop)
	_nod = _nod.lerp(goal, 1.0 - exp(-delta * 9.0))
	_show_motion()
	_show_sparks()


## The compact stem straightens once the roots settle into the deep soil.
## The flower's true age stays unchanged through this short response.
func unfold_cutting() -> void:
	if not _ready_view or not _flower.visible:
		return
	_transplant = .0
	_flower.scale = Vector3.ONE*.46
	respond("plant")

func respond(action: String) -> void:
	if not _ready_view:
		return
	if action not in ["plant", "water", "tickle", "pollen", "cross", "gather", "brush"]:
		return
	_action = action
	_age = 0.0
	_touch_site = 0
	if action == "water":
		_wet = 1.0
	_show_sparks()

func respond_at(action: String, site: int) -> void:
	# Site 0 is the petal, 1 the top of the second leaf, 2 its underside.
	# Existing respond("tickle") remains the petal response.
	respond(action)
	if action == "tickle" and _ready_view:
		_touch_site = clampi(site, 0, 2)


func _show_motion() -> void:
	if _surface == null:
		return
	_surface.set_shader_parameter(&"bend", Vector4(_bend.x, _bend.y, _wet, 1.0 if _focus else 0.0))
	_surface.set_shader_parameter(&"nod", _nod)
	_surface.set_shader_parameter(&"flutter", _flutter_value())
	_surface.set_shader_parameter(&"touch_site", _touch_site)
	if _flower != null and _flower.visible:
		_fruit.position = _turn_point(_head, _bend) + _nod
		_fruit.position = _flower.transform * _fruit.position
		_fruit.rotation.y = _flower.rotation.y


func _flutter_value() -> Vector2:
	var flick := exp(-_age * 3.3) * (1.0 - smoothstep(0.0, 1.0, _age / RESPONSE)) if _action == "tickle" else 0.0
	return Vector2(sin(_age * 21.0), sin(_age * 17.0)) * flick + Vector2(0.30, 0.68) * _breath


func tickle_sites() -> Array[Vector3]:
	# These are mesh surface points in bed space, including the same morph,
	# lift, flutter and bend used by the shader. The second and third points
	# are opposite faces of the lower leaf.
	var result: Array[Vector3] = []
	if _flower == null or not _flower.visible or _flower.mesh == null:
		return result
	var data: Dictionary = _flower.mesh.get_meta(&"glen_tickle_sites", {})
	if data.is_empty():
		return result
	var poses: Array = data.poses
	var flex: PackedFloat32Array = data.flex
	var tips: PackedFloat32Array = data.tips
	var sides: PackedFloat32Array = data.sides
	var value := clampf(_growth, 0.0, 1.0) * 5.0
	if value > 3.0:
		value = 3.0 + (value - 3.0) * _display_opening()
	var lower := mini(4, floori(value))
	var weight := smoothstep(0.0, 1.0, value - lower)
	var flutter := _flutter_value()
	for i in 3:
		var p: Vector3 = poses[lower][i].lerp(poses[lower + 1][i], weight)
		p += _lift * flex[i]
		var tip := sin(PI * tips[i])
		if i == 0:
			var gain := 1.0 if _touch_site == 0 else 0.22
			p.y += flutter.y * tip * 0.013 * sin(p.x * 8.0 + 0.8) * gain
		else:
			# The stored vertices belong to leaf 1, as in flower_form.gd.
			var leaf_u := sides[i] - 4.0 * floorf((sides[i] + 2.0) * 0.25)
			var gain := 0.20 if _touch_site == 0 else 1.0
			var roll := -1.0 if _touch_site == 2 else 1.0
			p.y += flutter.x * tip * (0.022 + 0.016 * leaf_u * roll) * gain
			p.x += flutter.y * tip * 0.009 * gain
		p = _turn_point(p, _bend * flex[i]) + _nod * smoothstep(0.08, 1.0, flex[i])
		result.append(_flower.transform * p)
	return result


static func _turn_point(p: Vector3, bend: Vector2) -> Vector3:
	var angle := bend.length()
	if angle < 0.00001:
		return p
	return p.rotated(Vector3(bend.y, 0.0, -bend.x) / angle, angle)


func _pollen_local() -> Vector3:
	if _flower == null or not _flower.visible or _flower.mesh == null:
		return Vector3.ZERO
	var data: Dictionary = _flower.mesh.get_meta(&"glen_pollen", {})
	if data.is_empty():
		return Vector3.ZERO
	var poses: PackedVector3Array = data.poses
	var value := clampf(_growth, 0.0, 1.0) * 5.0
	if value > 3.0:
		value = 3.0 + (value - 3.0) * _display_opening()
	var lower := mini(4, floori(value))
	var weight := smoothstep(0.0, 1.0, value - lower)
	# Anthers have full flex and no petal flutter, matching bloom.gdshader.
	return poses[lower].lerp(poses[lower + 1], weight) + _lift

func pollen_point() -> Vector3:
	# Bed-local point on the selected anther's exposed tip, including the
	# same lift, bend and nod used by the shader. Empty beds return the root.
	if _flower == null or not _flower.visible or _flower.mesh == null:
		return Vector3(0.0, ROOT_Y, 0.0)
	return _flower.transform * (_turn_point(_pollen_local(), _bend) + _nod)

func pollen_face() -> Vector3:
	# Outward direction through the mouth, in bed space. Nod and lift are
	# translations, so only the rooted bend and seed rotation affect it.
	if _flower == null or not _flower.visible or _flower.mesh == null:
		return Vector3.ZERO
	var data: Dictionary = _flower.mesh.get_meta(&"glen_pollen", {})
	if data.is_empty():
		return Vector3.ZERO
	var face: Vector3 = data.face
	return (_flower.basis * _turn_point(face, _bend)).normalized()

func bloom_point() -> Vector3:
	# Local to the bed. Matches the bend applied by the flower shader.
	if _flower == null or not _flower.visible:
		return Vector3(0.0, ROOT_Y + 0.05, 0.0)
	return _flower.transform * (_turn_point(_head, _bend) + _nod)


func _show_sparks() -> void:
	if _sparks.is_empty():
		return
	var action := _action if _age < RESPONSE else "dew" if _dew_age < RESPONSE else ""
	var t := clampf((_dew_age if action == "dew" else _age) / RESPONSE, 0.0, 1.0)
	var alive := t < 1.0
	var origin := bloom_point()
	if action == "plant":
		origin = Vector3(0.0, ROOT_Y, 0.0)
	var kind := "pollen"
	if action in ["water", "dew"]:
		kind = "water"
	elif action == "plant" or action == "gather":
		kind = "seed"
	var material := _spark_material(kind)
	for i in _sparks.size():
		var spark := _sparks[i]
		spark.visible = alive and action not in ["", "tickle", "brush"] and (i < 6 or action == "cross")
		if not spark.visible:
			continue
		var a := TAU * i / 9.0 + 0.21 * _index
		var u := clampf(t * 1.22 - i * 0.018, 0.0, 1.0)
		var radius := 0.08 + 0.38 * u
		var offset := Vector3(cos(a) * radius, 0.30 * sin(PI * u) - 0.30 * u * u, sin(a) * radius)
		if action == "water":
			offset = Vector3(cos(a) * radius, 0.18 * (1.0 - u) - 0.26 * u * u, sin(a) * radius)
		elif action == "dew":
			offset = Vector3(cos(a) * (0.12 + 0.12 * u), 0.05 - 0.34 * u * u, sin(a) * (0.12 + 0.12 * u))
		elif action == "cross":
			offset = Vector3((u - 0.5) * 0.72, 0.18 * sin(PI * u) + 0.045 * sin(a), 0.14 * cos(a))
		elif action == "gather":
			offset *= 0.58
			offset.y += 0.30 * u
		elif action == "plant":
			offset *= 0.30
		spark.position = origin + offset
		spark.material_override = material
		var size := (0.010 if action == "dew" else 0.018 if kind == "water" else 0.013) * sin(PI * u)
		spark.scale = Vector3(size, size * (1.48 if kind == "water" else 1.0), size)


static func _soil_mesh(index: int) -> ArrayMesh:
	if _soils.has(index):
		return _soils[index]
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var rings := [0.001, 0.22, 0.46, 0.65, 0.78, 0.89, 0.99, 1.08]
	var sides := 48
	var phase := float(index) * 1.73
	for ring in rings.size():
		var r := float(rings[ring])
		for j in sides:
			var a := TAU * j / sides
			# Low-frequency variation makes an irregular, soft edge, with a
			# little more earth gathered on the sheltered side of each bed.
			var outline := 1.0 + 0.085 * sin(3.0 * a + phase) + 0.052 * sin(7.0 * a - phase)
			var x := cos(a) * 0.64 * r * outline
			var z := sin(a) * 0.64 * r * outline
			var rim := exp(-pow((r - 0.75) / 0.18, 2.0))
			var fall := smoothstep(0.88, 1.08, r)
			var y := ROOT_Y + 0.017 * rim - 0.085 * fall
			y += 0.0035 * sin(x * 31.0 + phase) * cos(z * 27.0 - phase) * (1.0 - fall)
			points.append(Vector3(x, y, z))
			var slope := smoothstep(0.88, 1.08, r) * 0.55
			normals.append(Vector3(cos(a) * slope, 1.0, sin(a) * slope).normalized())
			var earth := Color("594331").lerp(Color("876547"), 0.42 + 0.19 * sin(13.0 * x + phase) * cos(19.0 * z))
			earth *= 1.0 - 0.23 * (1.0 - smoothstep(0.0, 0.36, r))
			earth = earth.lerp(Color("68723a"), smoothstep(0.79, 1.07, r) * 0.87)
			colours.append(earth.srgb_to_linear())
			if ring > 0:
				var a0 := (ring - 1) * sides + j
				var b0 := (ring - 1) * sides + (j + 1) % sides
				var c0 := ring * sides + j
				var d0 := ring * sides + (j + 1) % sides
				indices.append_array(PackedInt32Array([a0, c0, b0, c0, d0, b0]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_soils[index] = mesh
	return mesh


static func _grain_shape() -> SphereMesh:
	if _stone == null:
		_stone = SphereMesh.new()
		_stone.radius = 0.5
		_stone.height = 1.0
		_stone.radial_segments = 8
		_stone.rings = 4
	return _stone


func _make_grains() -> void:
	if _stone_material == null:
		_stone_material = StandardMaterial3D.new()
		_stone_material.vertex_color_use_as_albedo = true
		_stone_material.roughness = 0.91
	var grains := MultiMesh.new()
	grains.transform_format = MultiMesh.TRANSFORM_3D
	grains.use_colors = true
	grains.mesh = _grain_shape()
	grains.instance_count = 52
	var rng := RandomNumberGenerator.new()
	rng.seed = 34431 + 317 * _index
	for i in grains.instance_count:
		var a := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(0.19, 0.62) if i < 32 else rng.randf_range(0.51, 0.67)
		var p := Vector3(cos(a) * r, ROOT_Y + 0.004, sin(a) * r)
		var scale: Vector3
		var tint: Color
		if i < 22:
			scale = Vector3(rng.randf_range(0.018, 0.047), rng.randf_range(0.013, 0.026), rng.randf_range(0.018, 0.045))
			tint = Color("806347").lerp(Color("a88b60"), rng.randf())
		elif i < 32:
			scale = Vector3(rng.randf_range(0.058, 0.101), rng.randf_range(0.018, 0.030), rng.randf_range(0.025, 0.045))
			tint = Color("684932").lerp(Color("917149"), rng.randf())
		else:
			p.y -= 0.019
			scale = Vector3(rng.randf_range(0.050, 0.105), rng.randf_range(0.025, 0.051), rng.randf_range(0.044, 0.090))
			tint = Color("5b692e").lerp(Color("8d9145"), rng.randf())
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(scale)
		grains.set_instance_transform(i, Transform3D(basis, p))
		grains.set_instance_color(i, tint.srgb_to_linear())
	var view := MultiMeshInstance3D.new()
	view.name = "EarthAndMoss"
	view.multimesh = grains
	view.material_override = _stone_material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _make_cover() -> void:
	if _cover_mesh == null:
		_cover_mesh = COVER.new().build()
		_cover_surface = ShaderMaterial.new()
		_cover_surface.shader = BLOOM
		_cover_surface.set_shader_parameter(&"wind_strength", 1.0)
	var clover := MultiMesh.new()
	clover.transform_format = MultiMesh.TRANSFORM_3D
	clover.mesh = _cover_mesh
	clover.instance_count = 2
	for i in 2:
		var a := float(_index) * 1.91 + float(i) * 2.22 + 0.29
		var p := Vector3(cos(a) * 0.56, ROOT_Y + 0.005, sin(a) * 0.56)
		var size := 0.86 + 0.18 * sin(2.1 * a)
		var basis := Basis(Vector3.UP, a).scaled_local(Vector3.ONE * size)
		clover.set_instance_transform(i, Transform3D(basis, p))
	var view := MultiMeshInstance3D.new()
	view.name = "CloverAtTheEdge"
	view.multimesh = clover
	view.material_override = _cover_surface
	add_child(view)


static func _spark_shape() -> SphereMesh:
	if _spark_mesh == null:
		_spark_mesh = _grain_shape()
	return _spark_mesh


static func _spark_material(kind: String) -> StandardMaterial3D:
	if not _spark_materials.has(kind):
		var mat := StandardMaterial3D.new()
		if kind == "water":
			mat.albedo_color = Color("b9e4d7")
			mat.roughness = 0.19
			mat.metallic = 0.08
		elif kind == "seed":
			mat.albedo_color = Color("e3a959")
			mat.roughness = 0.58
		else:
			mat.albedo_color = Color("ffd467")
			mat.roughness = 0.46
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 0.14 if kind == "water" else 0.25
		_spark_materials[kind] = mat
	return _spark_materials[kind]


func _make_fruit() -> void:
	var pod := StandardMaterial3D.new()
	pod.albedo_color = Color("d7a14e")
	pod.roughness = 0.61
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color("778c35")
	leaf.roughness = 0.77
	for i in 3:
		var a := TAU * i / 3.0 + 0.45
		var centre := Vector3(cos(a) * 0.070, -0.080 - 0.023 * i, sin(a) * 0.070)
		var seed := MeshInstance3D.new()
		seed.mesh = _grain_shape()
		seed.material_override = pod
		seed.position = centre
		seed.scale = Vector3(0.050, 0.087, 0.050)
		_seed_rotation(seed, a)
		_fruit.add_child(seed)
		var cap := MeshInstance3D.new()
		cap.mesh = _grain_shape()
		cap.material_override = leaf
		cap.position = centre + Vector3.UP * 0.032
		cap.scale = Vector3(0.053, 0.023, 0.053)
		_fruit.add_child(cap)


func _seed_rotation(seed: MeshInstance3D, a: float) -> void:
	seed.rotation = Vector3(0.18 * cos(a), 0.0, 0.18 * sin(a))
