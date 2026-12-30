extends Node3D
## The doorway is local zero. +Z leads back into the clearing. The walkable
## floor belongs to the route and stays flush through every cutaway.
const SHELL := preload("res://features/hollow/home/shell.gd")
const ROOM := preload("res://features/hollow/home/room.gd")
const CEILING := preload("res://features/hollow/home/ceiling.gd")
const LINING := preload("res://features/hollow/home/lining.gdshader")
const HAZEL := preload("res://features/hollow/home/hazel.gdshader")
const QUILT := preload("res://features/hollow/home/quilt.gdshader")
const WINDOW := preload("res://features/hollow/home/window.gdshader")
const FURNISHINGS := preload("res://features/hollow/home/furnishings.gdshader")
const LAMP_GLASS := preload("res://features/hollow/home/lamp_glass.gdshader")
const CUP := preload("res://assets/environment/grove_props/acorn_cup_upright.glb")
const BASKET := preload("res://assets/environment/grove_props/woven_basket.glb")
const REST := Vector3(-1.40,0,-2.55)
const TABLE := Vector3(1.895,0.34,-2.487)
const STOOL := Vector3(1.343,0.25,-2.115)

var threshold: Marker3D
var bedside: Marker3D
var pillow: Marker3D
var bed: Node3D
var walls: StaticBody3D
var porch_trim: StaticBody3D
var _room: Node3D
var _front: Node3D
var _cap: MeshInstance3D
var _ceiling: MeshInstance3D
var _lining: ShaderMaterial
var _port: MeshInstance3D
var _wood: ShaderMaterial
var _tiles: ShaderMaterial
var _posts: ShaderMaterial
var _curtain: ShaderMaterial
var _cover: ShaderMaterial
var _glow: StandardMaterial3D
var _lamp_glass: ShaderMaterial
var _pane: ShaderMaterial
var _lamp: OmniLight3D
var _sun: OmniLight3D
var _fill: OmniLight3D
var _bounce: OmniLight3D
var _reading: OmniLight3D
var _time := 0.0

func _mark(title: String, at: Vector3) -> Marker3D:
	var point := Marker3D.new()
	point.name = title
	point.position = at
	_room.add_child(point)
	return point

func _material(grain: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HAZEL
	mat.set_shader_parameter(&"grain",grain)
	return mat

func setup() -> void:
	if _room:
		reset()
	_room = Node3D.new()
	_room.name = "AcornRoom"
	add_child(_room)
	threshold = _mark("Threshold",Vector3.ZERO)
	bedside = _mark("Bedside",Vector3(-0.39,0,-2.40))
	pillow = _mark("Pillow",Vector3(-1.40,0.53,-3.14))
	bed = Node3D.new()
	bed.name = "MossBed"
	bed.position = REST
	_room.add_child(bed)
	_wood = _material(1.0)
	_tiles = _material(0.85)
	_posts = _material(0.92)
	_posts.set_shader_parameter(&"porch",true)
	_curtain = _material(0.06)
	var house := SHELL.new()
	house.floorboards()
	house.walls()
	house.piece(_room,"HazelFrame").material_override = _wood
	house.roof()
	_cap = house.piece(_room,"AcornScales")
	_cap.material_override = _tiles
	var weave := CEILING.new()
	_lining = ShaderMaterial.new()
	_lining.shader = LINING
	weave.eaves()
	weave.piece(_room,"GatheredEaves").material_override = _lining
	weave.lining()
	_ceiling = weave.piece(_room,"WovenCeiling")
	_ceiling.material_override = _lining.duplicate()
	_front = Node3D.new()
	_front.name = "Front"
	_room.add_child(_front)
	house.porch()
	house.piece(_front,"TwoLoopsAndATuck").material_override = _posts
	house.curtains()
	house.piece(_front,"RoseSilk").material_override = _curtain
	var furniture := ROOM.new()
	var inside := ShaderMaterial.new()
	inside.shader = FURNISHINGS
	furniture.sitting_room()
	furniture.piece(_room,"APlaceForTea").material_override = inside
	furniture.cradle()
	furniture.piece(bed,"NewMoss").material_override = inside
	furniture.cloth()
	var cover := furniture.piece(bed,"StitchedCover")
	_cover = ShaderMaterial.new()
	_cover.shader = QUILT
	cover.material_override = _cover
	cover.extra_cull_margin = 0.6
	_prop(CUP,Vector3(1.826,0.738,-2.041),1.04)
	_prop(BASKET,Vector3(1.89,0.019,-1.04),0.75)
	_lights()
	_obstacles()
	tuck(0.0)
	advance(0.0,0.0,0.0)

func _prop(scene: PackedScene, at: Vector3, size: float) -> void:
	var prop := scene.instantiate() as Node3D
	prop.position = at
	prop.scale = Vector3.ONE * size
	prop.rotation.y = 0.37
	_room.add_child(prop)

func _glass(parent: Node3D, at: Vector3, size: Vector3, finish: Material) -> MeshInstance3D:
	var bead := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radial_segments = 36
	ball.rings = 17
	bead.mesh = ball
	bead.material_override = finish
	bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bead.position = at
	bead.scale = size
	parent.add_child(bead)
	return bead

func _light(at: Vector3, tint: String, reach: float) -> OmniLight3D:
	var bulb := OmniLight3D.new()
	bulb.position = at
	bulb.light_color = Color(tint)
	bulb.light_specular = 0.14
	bulb.omni_range = reach
	bulb.omni_attenuation = 1.42
	_room.add_child(bulb)
	return bulb

func _lights() -> void:
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.emission_enabled = true
	_glow.emission = Color("ffad45")
	_pane = ShaderMaterial.new()
	_pane.shader = WINDOW
	_lamp_glass = ShaderMaterial.new()
	_lamp_glass.shader = LAMP_GLASS
	_glass(_room,Vector3(0.53,1.959,-3.38),Vector3(0.218,0.271,0.218),_lamp_glass)
	_glass(_room,Vector3(1.43,1.700,-3.529),Vector3(0.126,0.186,0.126),_lamp_glass)
	_port = _glass(_front,Vector3(-1.68,1.286,0.155),Vector3(0.76,0.76,0.058),_glow)
	_glass(_room,Vector3(-0.60,1.504,-3.818),Vector3(0.90,0.90,0.06),_pane)
	if DisplayServer.get_name() != "headless":
		_lamp = _light(Vector3(0.43,1.72,-3.08),"ffbc72",3.57)
		_sun = _light(Vector3(-0.74,1.65,-2.975),"fff3c5",2.53)
		# A broad reflected pool keeps the quilt and faces legible at night.
		_fill = _light(Vector3(0.0,1.95,-1.56),"ffdfae",4.72)
		# The wall returns a broad, warm light across the pillow and face.
		_bounce = _light(Vector3(-1.72,1.97,-2.77),"ffdab4",3.35)
		_reading = _light(Vector3(1.43,1.62,-3.39),"ffba68",2.20)

func _box(at: Vector3, size: Vector3, parent_body: StaticBody3D = null) -> void:
	var solid := BoxShape3D.new()
	solid.size = size
	var part := CollisionShape3D.new()
	part.position = at
	part.shape = solid
	(parent_body if parent_body else walls).add_child(part)

func _obstacles() -> void:
	walls = StaticBody3D.new()
	walls.name = "CottageWalls"
	_room.add_child(walls)
	for side: float in [-1.0,1.0]:
		_box(Vector3(2.40*side,1.22,-1.97),Vector3(0.20,2.44,4.14))
		_box(Vector3(1.67*side,1.22,0.0),Vector3(1.66,2.44,0.22))
	_box(Vector3(0,1.22,-4.0),Vector3(5.00,2.44,0.20))
	_box(Vector3(0,2.195,0.0),Vector3(1.68,0.49,0.22))
	_box(Vector3(0,2.47,-1.97),Vector3(4.6,0.18,3.94))
	_box(REST + Vector3.UP*0.21,Vector3(1.12,0.42,1.92))
	_box(Vector3(-0.48,0.26,-3.35),Vector3(0.414,0.52,0.628))
	_box(TABLE,Vector3(0.71,0.80,1.84))
	_box(STOOL,Vector3(0.64,0.50,0.61))
	_box(Vector3(1.89,0.18,-1.04),Vector3(0.34,0.36,0.33))
	# The woven jambs, portlight and curtain loops stand proud of the
	# structural wall. Let the outside camera slide in front of that trim.
	# The walking body and the full width of the threshold stay unchanged.
	porch_trim = StaticBody3D.new()
	porch_trim.name = "PorchCameraTrim"
	porch_trim.collision_layer = 0
	porch_trim.collision_mask = 0
	_room.add_child(porch_trim)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(1.705 * side, 1.20, 0.195), Vector3(1.73, 2.36, 0.43), porch_trim)
	_box(Vector3(0, 2.19, 0.15), Vector3(1.68, 0.46, 0.36), porch_trim)

func tuck(weight: float) -> void:
	if _cover:
		_cover.set_shader_parameter(&"tucked",clampf(weight,0.0,1.0))

func advance(delta: float, cutaway: float, morning: float, hour := 19.0) -> void:
	if not _room:
		return
	_time += delta
	var open := clampf(cutaway,0.0,1.0)
	var day := clampf(morning,0.0,1.0)
	var light := 1.0 - day
	var ripple := 0.026*sin(_time*2.9)+0.013*sin(_time*5.3)
	_cap.position.y = 0.82*open
	_cap.visible = open < 0.998
	_ceiling.position.y = 0.82*open
	_ceiling.visible = open < 0.998
	(_ceiling.material_override as ShaderMaterial).set_shader_parameter(&"cut",open)
	_front.visible = open < 0.998
	_tiles.set_shader_parameter(&"cut",open)
	_posts.set_shader_parameter(&"cut",open)
	_curtain.set_shader_parameter(&"cut",open)
	_wood.set_shader_parameter(&"morning",day)
	_cover.set_shader_parameter(&"breath",sin(_time*2.19))
	# The portlight moves with the near wall. Its frame cuts back across
	# the glass well before the last strip of the entrance is out of shot.
	_port.visible = open < 0.17
	_glow.albedo_color = Color("ffcb74").lerp(Color("d9b07c"),day)
	_glow.emission_energy_multiplier = (0.49+ripple)*light
	_lamp_glass.set_shader_parameter(&"lit", light)
	_pane.set_shader_parameter(&"daylight",day)
	_pane.set_shader_parameter(&"hour",hour)
	if _lamp:
		_lamp.light_energy = 0.17 + (1.55+ripple)*light
		_sun.light_energy = 0.70*day
		_fill.light_energy = 1.18 + 0.95*light
		_bounce.light_energy = 1.10*light + 0.32*day
		_reading.light_energy = 0.88*light + 0.06*day

func reset() -> void:
	if _room:
		_room.free()
	_room = null
	walls = null
	porch_trim = null
	threshold = null
	bedside = null
	pillow = null
	bed = null
	_cap = null
	_ceiling = null
	_lining = null
	_front = null
	_port = null
	_lamp = null
	_sun = null
	_fill = null
	_bounce = null
	_reading = null
	_cover = null
	_lamp_glass = null
	_wood = null
	_tiles = null
	_posts = null
	_curtain = null
	_glow = null
	_pane = null
	_time = 0.0
