extends Node3D
## A strawberry is a separate plant. Its two pedicels, leaves, runner and
## fruit share a rooted transform. The caller owns growth and pollination.

const SKIN := preload("res://features/hollow/glen/blooms/strawberry_skin.gd")
const FRUIT := preload("res://features/hollow/glen/blooms/strawberry.gdshader")
const BOTANY := preload("res://features/hollow/glen/blooms/strawberry_botany.gdshader")
const RESPONSE := 1.8
const BOUNDS := AABB(Vector3(-0.95, -0.04, -0.90), Vector3(2.08, 1.17, 1.70))

static var _assets: Dictionary = {}
static var _pollen_mesh: SphereMesh
static var _pollen_material: StandardMaterial3D

var _canopy: Node3D
var _bloom: Dictionary = {}
var _first: Dictionary = {}
var _berry: Node3D
var _fruit_material: ShaderMaterial
var _green_material: ShaderMaterial
var _detail_material: StandardMaterial3D
var _index := 0
var _growth := 0.0
var _dust := 0
var _fruit := 0.0
var _season := 0
var _thirsty := false
var _droop := 0.0
var _time := 0.0
var _response := ""
var _age := RESPONSE
var _ready_view := false
var _has_presented := false
var _last_season := -1
var _last_fruit := -1.0


func setup(index: int) -> void:
	if _ready_view:
		return
	_index = index
	if _assets.is_empty():
		_assets = SKIN.build()
	if _pollen_mesh == null:
		_pollen_mesh = SphereMesh.new()
		_pollen_mesh.radius = 1.0
		_pollen_mesh.height = 2.0
		_pollen_mesh.radial_segments = 8
		_pollen_mesh.rings = 4
		_pollen_material = StandardMaterial3D.new()
		_pollen_material.albedo_color = Color("efb84b")
		_pollen_material.roughness = 0.78
	_green_material = ShaderMaterial.new()
	_green_material.shader = BOTANY
	# Golden seeds and the receptacle stay warm through the seasons.
	_detail_material = StandardMaterial3D.new()
	_detail_material.vertex_color_use_as_albedo = true
	_detail_material.roughness = 0.68
	_detail_material.metallic_specular = 0.20
	_detail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_canopy = Node3D.new()
	_canopy.name = "RootedCrown"
	add_child(_canopy)
	var green := _mesh(_assets.green, _green_material)
	green.name = "LeavesAndRunners"
	_canopy.add_child(green)
	_bloom = _flower(SKIN.BLOOM, 0.55)
	_first = _flower(SKIN.NECK, 0.31)
	_berry = Node3D.new()
	_berry.name = "HangingBerry"
	_berry.position = SKIN.NECK
	_canopy.add_child(_berry)
	_fruit_material = ShaderMaterial.new()
	_fruit_material.shader = FRUIT
	_fruit_material.set_shader_parameter("cream", Color("c6d771"))
	_fruit_material.set_shader_parameter("blush", Color("f4683f"))
	_fruit_material.set_shader_parameter("ruby", Color("ad2727"))
	var skin := _mesh(_assets.berry, _fruit_material)
	skin.name = "DimpledReceptacle"
	_berry.add_child(skin)
	var seeds := MultiMeshInstance3D.new()
	seeds.name = "GoldenAchenes"
	seeds.multimesh = _assets.achenes
	seeds.material_override = _detail_material
	_berry.add_child(seeds)
	var calyx := _mesh(_assets.calyx, _green_material)
	calyx.name = "Calyx"
	_berry.add_child(calyx)
	_ready_view = true
	_update()


func _mesh(resource: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = resource
	view.material_override = material
	return view


func _flower(point: Vector3, tilt: float) -> Dictionary:
	var root := Node3D.new()
	root.name = "WhiteBlossom"
	root.position = point
	root.basis = Basis(Vector3.RIGHT, tilt)
	_canopy.add_child(root)
	var petals: Array[Node3D] = []
	for i in 5:
		var hinge := Node3D.new()
		root.add_child(hinge)
		var petal := _mesh(_assets.petal, _green_material)
		petal.position.z = 0.018
		hinge.add_child(petal)
		petals.append(hinge)
	var heart := _mesh(_assets.heart, _detail_material)
	heart.name = "Stamens"
	root.add_child(heart)
	var dust: Array[MeshInstance3D] = []
	for i in 3:
		var a := 0.67 + i * 2.08
		var fleck := _mesh(_pollen_mesh, _pollen_material)
		fleck.position = Vector3(sin(a) * 0.057, 0.019, cos(a) * 0.057)
		fleck.scale = Vector3(0.010, 0.004, 0.013)
		root.add_child(fleck)
		dust.append(fleck)
	return {"root": root, "petals": petals, "heart": heart, "dust": dust}


func present(growth: float, dust: int, fruit: float, season: int, thirsty: bool) -> void:
	if not _ready_view:
		return
	_growth = clampf(growth, 0.0, 1.0)
	_dust = clampi(dust, 0, 3)
	_fruit = clampf(fruit, 0.0, 1.0)
	_season = posmod(season, 4)
	_thirsty = thirsty
	if not _has_presented:
		_droop = 1.0 if thirsty else 0.0
		_has_presented = true
	_update()


func advance(delta: float, hour: float) -> void:
	if not _ready_view or delta <= 0.0:
		return
	_time += delta
	_age = minf(RESPONSE, _age + delta)
	_droop = move_toward(_droop, 1.0 if _thirsty else 0.0, delta * (0.74 if _thirsty else 1.7))
	_update(hour)


func respond(verb: String) -> void:
	if verb in ["plant", "water", "pollinate", "pollen", "brush", "gather"]:
		_response = verb
		_age = 0.0


func _pose_flower(flower: Dictionary, size: float, opening: float, dust: int, wobble: float) -> void:
	var root: Node3D = flower.root
	root.visible = size > 0.002
	root.scale = Vector3.ONE * maxf(size, 0.0001)
	for i in 5:
		var hinge: Node3D = flower.petals[i]
		var angle := TAU * i / 5.0 + 0.035 * sin(i * 2.4)
		var fold := (1.0 - opening) * (1.08 + 0.045 * sin(i * 2.1))
		fold += wobble * sin(i * 2.4 + _time * 14.0)
		fold += 0.010 * opening * sin(_time * 1.7 + i * 2.4)
		hinge.basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, -fold)
		# The petal root starts close to the receptacle, even while folded.
		hinge.position = Basis(Vector3.UP, angle) * Vector3(0, 0, 0.009)
	var heart: MeshInstance3D = flower.heart
	heart.visible = opening > 0.10
	for i in 3:
		var fleck: MeshInstance3D = flower.dust[i]
		fleck.visible = i < dust and opening > 0.65


func _update(hour := 10.0) -> void:
	if not _ready_view:
		return
	var phase := float(posmod(_index * 173, 997)) * 0.13
	var breeze := sin(_time * 1.54 + phase) + 0.29 * sin(_time * 2.63 + phase * 0.72)
	var tail := 1.0 - smoothstep(0.0, RESPONSE, _age)
	var twitch := 0.0
	if _response in ["water", "plant", "pollinate", "pollen", "brush", "gather"]:
		twitch = sin(_age * (12.0 if _response == "water" else 16.0)) * tail
	var spread := 0.12 + 0.88 * smoothstep(0.0, 0.54, _growth)
	var rise := 0.07 + 0.93 * smoothstep(0.0, 0.72, _growth)
	var wind := 0.014 + 0.006 * cos(hour * TAU / 24.0)
	_canopy.rotation = Vector3(0.009 * breeze + _droop * 0.08,
		0.13 * sin(float(_index) * 2.4), wind * breeze - _droop * 0.10 + twitch * 0.035)
	_canopy.scale = Vector3(spread, rise * (1.0 - 0.18 * _droop), spread)
	if _last_season != _season:
		var leaf_tints := [Color("ffffff"), Color("f9f4db"), Color("e7c694"), Color("d4dfb3")]
		_green_material.set_shader_parameter("season_tint", leaf_tints[_season])
		_last_season = _season
	var blossom_size := smoothstep(0.27, 0.72, _growth)
	var opening := smoothstep(0.57, 0.99, _growth)
	_pose_flower(_bloom, blossom_size, opening, _dust, twitch * 0.12)
	_pose_flower(_first, blossom_size * (1.0 - smoothstep(0.0, 0.25, _fruit)),
		opening, _dust, twitch * 0.10)
	var fruit_size := smoothstep(0.0, 1.0, _fruit)
	_berry.visible = _fruit > 0.001
	_berry.scale = Vector3.ONE * maxf(0.0001, fruit_size)
	_berry.rotation = Vector3(0.018 * breeze, 0.0, (twitch * 0.14 if _response == "gather" else 0.0))
	if _last_fruit != _fruit:
		_fruit_material.set_shader_parameter("ripeness", _fruit)
		_last_fruit = _fruit


func bloom_point() -> Vector3:
	# Local to this plant. The neighbouring white blossom is the bee's landing.
	if not _ready_view:
		return SKIN.BLOOM
	var root: Node3D = _bloom.root
	return _canopy.transform * (root.transform * Vector3(0, 0.027, 0))


func pollen_point() -> Vector3:
	# The blossom on this stem becomes the hanging fruit.
	if not _ready_view:
		return SKIN.NECK
	var root: Node3D = _first.root
	return _canopy.transform * (root.transform * Vector3(0,0.027,0))


func berry_point() -> Vector3:
	# Local centre of the hanging receptacle, including its current motion.
	if not _ready_view:
		return SKIN.NECK
	return _canopy.transform * (_berry.transform * Vector3(0, -SKIN.BERRY_LENGTH * 0.5, 0))
