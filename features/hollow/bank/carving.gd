extends MeshInstance3D
## On the upper hairs of the moss, just in front of the sole. A single
## engraving stays in place when the light goes out.
const MARK := Vector3(-.713,.239,.095)
const LIGHT := preload("res://features/hollow/bank/gold_leaf.gdshader")
var leaf := ShaderMaterial.new()
var _strength := 0.0

func _init() -> void:
	name = "LeafPrint"
	var field := PlaneMesh.new()
	field.size = Vector2.ONE*.31
	leaf.shader = LIGHT
	leaf.render_priority = 5
	mesh = field
	material_override = leaf
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = MARK
	rotation.z = -atan(1./3.)

func shine(amount: float) -> void:
	if is_equal_approx(amount,_strength): return
	_strength = amount
	leaf.set_shader_parameter(&"light",amount)
