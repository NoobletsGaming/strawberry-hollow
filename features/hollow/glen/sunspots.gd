extends Node3D
## A small amount of bounced amber light catches edges under the canopy.
## Shared sun, fog, exposure and time belong to the home scene.
const CONTACT := preload("res://features/hollow/glen/contact.gdshader")
const PROPS := preload("res://features/hollow/glen/keepsakes.gd")
var _floor := PlaneMesh.new()
var _feet: MeshInstance3D
var _long: MeshInstance3D
var _others := {}
var _lamps: Array[OmniLight3D] = []
var _previous := -1.0

func _spot(pos: Vector3, shape: Vector2, alpha: float) -> MeshInstance3D:
	var imprint := MeshInstance3D.new()
	imprint.name = "MossContact"
	imprint.position = Vector3(pos.x,2.208,pos.z)
	imprint.scale = Vector3(shape.x,1,shape.y)
	imprint.mesh = _floor
	var mat := ShaderMaterial.new()
	mat.shader = CONTACT
	mat.set_shader_parameter("resin",Color(.074,.037,.008,alpha))
	imprint.material_override = mat
	imprint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(imprint)
	return imprint

func _sun(at: Vector3, reach: float, tint: Color) -> void:
	var light := OmniLight3D.new()
	light.light_color = tint
	light.position = at
	light.omni_range = reach
	light.light_specular = .30
	light.omni_attenuation = 1.38
	light.light_energy = 1.9
	add_child(light)
	_lamps.append(light)

func setup(beds: Array) -> void:
	_floor.size = Vector2.ONE
	_feet = _spot(Vector3.ZERO,Vector2(1.07,.74),.70)
	_long = _spot(Vector3.ZERO,Vector2(1.37,.72),.36)
	_long.rotation.y = -.42
	for pos: Vector3 in beds:
		_spot(pos + Vector3(-.14,0,.12),Vector2(1.94,1.52),.44)
	_spot(PROPS.TABLE,Vector2(2.18,1.87),.89)
	_spot(PROPS.MILL,Vector2(2.30,1.16),.88)
	for actor in ["snail","bee","butterfly","moth"]:
		_others[actor] = _spot(Vector3.ZERO,Vector2(1.12,.77),.34)
	_sun(Vector3(39.6,4.33,-40.25),5.8,Color("ffcd7b"))
	_sun(Vector3(43.35,4.14,-32.7),5.2,Color("ffd790"))
	_sun(Vector3(35.86,3.36,-30.55),3.4,Color("ffcf92"))

func advance(daylight: float, feet: Vector3, crowd: Node3D) -> void:
	var low := clampf(1.0-absf(feet.y-2.20)*.74,.15,1.0)
	_feet.visible = feet.x > 31.7 and feet.y < 3.75
	_long.visible = _feet.visible
	_feet.position = Vector3(feet.x,2.218,feet.z)
	_long.position = _feet.position + Vector3(-.27,-.002,.11)
	if not is_equal_approx(_previous,low):
		_feet.material_override.set_shader_parameter("density",low)
		_previous = low
	for actor in _others:
		var point: Vector3 = crowd.point(actor)
		var spot: MeshInstance3D = _others[actor]
		spot.visible = point.is_finite()
		if spot.visible:
			spot.position = Vector3(point.x,2.214,point.z)
	for light in _lamps:
		light.light_energy = lerpf(.10,1.92,daylight)
