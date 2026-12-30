extends Node3D
## Reversible visual rig for a little carved dye press. Coordinates are local to
## the bare workbank top, with +Z toward the player. The caller owns all input,
## supplies, rewards and time.

const ART := preload("res://features/hollow/glen/blooms/dye_craft.gd")
const RIBBON := preload("res://features/hollow/glen/blooms/dye_ribbon.gdshader")

static var _meshes: Dictionary = {}

var _built := false
var _kind := "bilberry"
var _load := 0.0
var _press := 0.0
var _soak := 0.0
var _lever: MeshInstance3D
var _plunger: MeshInstance3D
var _mash: MeshInstance3D
var _pool: MeshInstance3D
var _flow: MeshInstance3D
var _liquid: StandardMaterial3D
var _ribbon_mat: ShaderMaterial
var _flow_mat: ShaderMaterial
var _swirl_mat: StandardMaterial3D


static func _prepare() -> void:
	if not _meshes.is_empty():
		return
	_meshes["base"] = ART.base()
	_meshes["lever"] = ART.lever()
	_meshes["plunger"] = ART.plunger()
	_meshes["ribbon"] = ART.ribbon()
	_meshes["flow"] = ART.flow()
	_meshes["glint"] = ART.pool_mark(false)
	_meshes["swirl"] = ART.pool_mark(true)
	for kind: String in ART.KINDS:
		_meshes[kind] = ART.mash(kind)
	var drop := SphereMesh.new()
	drop.radius = 1.0
	drop.height = 2.0
	drop.radial_segments = 24
	drop.rings = 8
	_meshes["drop"] = drop


func _piece(key: String, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _meshes[key] as Mesh
	add_child(node)
	return node


## Idempotent. The most recent presentation can be supplied before setup.
func setup() -> void:
	if _built:
		return
	_prepare()
	_piece("base", "CarvedPress")
	_lever = _piece("lever", "Handle")
	_lever.position = ART.PIVOT
	_plunger = _piece("plunger", "PressPlate")
	_mash = _piece(_kind, "Ingredients")
	_liquid = StandardMaterial3D.new()
	_liquid.roughness = 0.18
	_liquid.metallic = 0.06
	_liquid.metallic_specular = 0.55
	_pool = _piece("drop", "PigmentPool")
	_pool.material_override = _liquid
	_pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glint := MeshInstance3D.new()
	glint.mesh=_meshes["glint"] as Mesh
	var shine := StandardMaterial3D.new()
	shine.albedo_color=Color("f4dbad")
	shine.roughness=0.22
	shine.emission_enabled=true
	shine.emission=Color("dfbd83")
	shine.emission_energy_multiplier=0.12
	glint.material_override=shine
	glint.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool.add_child(glint)
	var swirl := MeshInstance3D.new()
	swirl.mesh=_meshes["swirl"] as Mesh
	_swirl_mat=StandardMaterial3D.new()
	_swirl_mat.roughness=0.26
	_swirl_mat.metallic=0.04
	swirl.material_override=_swirl_mat
	swirl.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool.add_child(swirl)
	_flow = _piece("flow","JuiceChannel")
	_flow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flow_mat=ShaderMaterial.new()
	_flow_mat.shader=RIBBON
	_flow_mat.set_shader_parameter("channel",true)
	_flow.material_override=_flow_mat
	var cloth := _piece("ribbon", "DyeRibbon")
	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = RIBBON
	cloth.material_override = _ribbon_mat
	_built = true
	_apply()


## All three values are reversible and normalized. Unknown colours use bilberry.
func present(kind: String, load_amount: float, press: float, soak: float) -> void:
	_kind = kind if kind in ART.KINDS else "bilberry"
	_load = clampf(load_amount, 0.0, 1.0) if is_finite(load_amount) else 0.0
	_press = clampf(press, 0.0, 1.0) if is_finite(press) else 0.0
	_soak = clampf(soak, 0.0, 1.0) if is_finite(soak) else 0.0
	if _built:
		_apply()


func _apply() -> void:
	_lever.rotation.x = _press * 0.50
	var pad_y := lerpf(0.146,0.074,_press)
	_plunger.position = Vector3(ART.TRAY.x,pad_y,ART.TRAY.z)
	if _mash.mesh != _meshes[_kind]:
		_mash.mesh = _meshes[_kind] as Mesh
	_mash.visible = _load > 0.001
	_mash.position = ART.TRAY + Vector3.UP * 0.009
	# Fruit only compresses when the pad actually reaches it. Its top stays
	# below the pad's lower face, even with a full load of berries.
	var top := 0.034 if _kind=="bilberry" else 0.024
	var room := maxf(0.001,pad_y-0.010-0.051-0.0008)
	var squash := minf(1.0-0.64*_soak,clampf(room/maxf(0.0001,top*_load),0.05,1.0))
	var spread_xy := _load*(1.0+0.06*(1.0-squash))
	_mash.scale = Vector3(maxf(0.001,spread_xy),maxf(0.001,_load*squash),maxf(0.001,spread_xy))
	var juice := _load * maxf(_press, _soak)
	var pool_level := smoothstep(0.35,0.85,juice)
	var spread := sqrt(pool_level)
	var colour: Color = ART.colour(_kind)
	_liquid.albedo_color = colour
	_pool.visible = pool_level>0.001
	_pool.position = ART.WELL + Vector3.UP * 0.023
	_pool.scale = Vector3(maxf(0.001, 0.071 * spread), 0.0028, maxf(0.001, 0.068 * spread))
	_flow.visible = juice>0.001
	_flow_mat.set_shader_parameter("pigment",colour)
	_flow_mat.set_shader_parameter("flow_progress",minf(1.0,juice*2.0))
	_swirl_mat.albedo_color=colour.lightened(0.30)
	_ribbon_mat.set_shader_parameter("pigment", colour)
	_ribbon_mat.set_shader_parameter("soak", _soak * _load)


## Palm contact on the live grip, in press-local coordinates.
func hand_target(left: bool) -> Vector3:
	var grip := ART.GRIP + Vector3(-0.068 if left else 0.068, 0.012, 0.0)
	return ART.PIVOT + Basis(Vector3.RIGHT, _press * 0.50) * grip


func well() -> Vector3:
	return ART.WELL + Vector3.UP * 0.027


func sprig() -> Vector3:
	return ART.TRAY + Vector3.UP * 0.053
