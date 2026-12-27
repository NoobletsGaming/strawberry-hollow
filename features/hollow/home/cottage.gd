extends Node3D
## The doorway is local zero. +Z leads back into the clearing. The walkable
## floor belongs to the route and stays flush through every cutaway.
const SHELL := preload("res://features/hollow/home/shell.gd")
const ROOM := preload("res://features/hollow/home/room.gd")
const HAZEL := preload("res://features/hollow/home/hazel.gdshader")
const QUILT := preload("res://features/hollow/home/quilt.gdshader")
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
var _room: Node3D
var _front: Node3D
var _cap: MeshInstance3D
var _port: MeshInstance3D
var _wood: ShaderMaterial
var _tiles: ShaderMaterial
var _posts: ShaderMaterial
var _curtain: ShaderMaterial
var _cover: ShaderMaterial
var _glow: StandardMaterial3D
var _pane: StandardMaterial3D
var _lamp: OmniLight3D
var _sun: OmniLight3D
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
	_curtain = _material(0.06)
	var house := SHELL.new()
	house.floorboards()
	house.walls()
	house.piece(_room,"HazelFrame").material_override = _wood
	house.roof()
	_cap = house.piece(_room,"AcornScales")
	_cap.material_override = _tiles
	_front = Node3D.new()
	_front.name = "Front"
	_room.add_child(_front)
	house.porch()
	house.piece(_front,"TwoLoopsAndATuck").material_override = _posts
	house.curtains()
	house.piece(_front,"RoseSilk").material_override = _curtain
	var furniture := ROOM.new()
	furniture.sitting_room()
	furniture.piece(_room,"APlaceForTea")
	furniture.cradle()
	furniture.piece(bed,"NewMoss")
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

func _glass(parent: Node3D, at: Vector3, size: Vector3, finish: StandardMaterial3D) -> MeshInstance3D:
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
	_pane = StandardMaterial3D.new()
	_pane.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glass(_room,Vector3(0.53,1.959,-3.38),Vector3(0.283,0.331,0.283),_glow)
	_port = _glass(_front,Vector3(-1.68,1.286,0.155),Vector3(0.76,0.76,0.058),_glow)
	_glass(_room,Vector3(-0.60,1.504,-3.818),Vector3(0.90,0.90,0.06),_pane)
	if DisplayServer.get_name() != "headless":
		_lamp = _light(Vector3(0.43,1.72,-3.08),"ffbc72",3.57)
		_sun = _light(Vector3(-0.74,1.65,-2.975),"fff3c5",2.53)

func _box(at: Vector3, size: Vector3) -> void:
	var solid := BoxShape3D.new()
	solid.size = size
	var part := CollisionShape3D.new()
	part.position = at
	part.shape = solid
	walls.add_child(part)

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
	_box(TABLE,Vector3(0.71,0.80,1.84))
	_box(STOOL,Vector3(0.64,0.50,0.61))
	_box(Vector3(1.89,0.18,-1.04),Vector3(0.34,0.36,0.33))

func tuck(weight: float) -> void:
	if _cover:
		_cover.set_shader_parameter(&"tucked",clampf(weight,0.0,1.0))

func advance(delta: float, cutaway: float, morning: float) -> void:
	if not _room:
		return
	_time += delta
	var open := clampf(cutaway,0.0,1.0)
	var day := clampf(morning,0.0,1.0)
	var light := 1.0 - day
	var ripple := 0.026*sin(_time*2.9)+0.013*sin(_time*5.3)
	_cap.position.y = 0.82*open
	_cap.visible = open < 0.998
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
	_pane.albedo_color = Color("8b7086").lerp(Color("aee6db"),day)
	if _lamp:
		_lamp.light_energy = 0.17 + (1.06+ripple)*light
		_sun.light_energy = 0.53*day

func reset() -> void:
	if _room:
		_room.free()
	_room = null
	walls = null
	threshold = null
	bedside = null
	pillow = null
	bed = null
	_cap = null
	_front = null
	_port = null
	_lamp = null
	_sun = null
	_cover = null
	_wood = null
	_tiles = null
	_posts = null
	_curtain = null
	_glow = null
	_pane = null
	_time = 0.0
