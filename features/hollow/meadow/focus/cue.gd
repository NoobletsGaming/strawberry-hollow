extends Node3D
## A single, non-interactive light on the selected flower. The normal choice
## buttons still own keyboard, gamepad and touch actions.

const LIGHT := preload("res://features/hollow/meadow/focus/flower_light.gdshader")
const FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const PEAK := 0.62

var _light := ShaderMaterial.new()
var _mesh: MeshInstance3D
var _label: Label3D
var _strength := 0.0

func _init() -> void:
	_light.shader = LIGHT
	_label = Label3D.new()
	_label.name = "NearFlowerPrompt"
	_label.font = FONT
	_label.font_size = 38
	_label.pixel_size = 0.0024
	_label.modulate = Color("fff0c9")
	_label.outline_modulate = Color("442a29e8")
	_label.outline_size = 5
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_label.hide()
	add_child(_label)

func clear() -> void:
	if is_instance_valid(_mesh):
		_mesh.material_overlay = null
	_mesh = null
	_strength = 0.0
	_label.hide()

## `flower` is the live flower view. An empty prompt leaves only the light.
func point(flower: Node3D, delta: float, prompt: String) -> void:
	if not is_instance_valid(flower):
		clear()
		return
	var mesh := flower.get("flower") as MeshInstance3D
	if not is_instance_valid(mesh):
		clear()
		return
	if mesh != _mesh:
		clear()
		_mesh = mesh
		_mesh.material_overlay = _light
	_strength = move_toward(_strength, PEAK, maxf(0.0, delta) * 3.4)
	var base := _mesh.get_active_material(0) as ShaderMaterial
	if base:
		var gesture: Variant = base.get_shader_parameter(&"gesture")
		if gesture is Vector4:
			_light.set_shader_parameter(&"gesture", gesture)
	_light.set_shader_parameter(&"strength", _strength)
	_label.text = prompt
	_label.visible = not prompt.is_empty()
	if _label.visible:
		_place_label(flower)

func _place_label(flower: Node3D) -> void:
	var crown := Vector3(flower.call(&"crown_global"))
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not lens or lens.is_position_behind(crown):
		_label.global_position = crown + Vector3.UP * 0.23
		return
	var height := maxf(1.0, get_viewport().get_visible_rect().size.y)
	var depth := maxf(lens.near, -lens.to_local(crown).z)
	# The open cup spreads around its tip. Reserve its projected radius and
	# half a line of text, even when the camera looks down on the petals.
	var age := float(flower.get(&"maturity"))
	var radius := lerpf(0.045, 0.18, smoothstep(2.0, 4.6, age))
	var rim := crown + lens.global_basis.y.normalized() * radius
	var screen := lens.unproject_position(rim)
	screen.y = maxf(height * 0.032, screen.y - height * 0.023)
	# Keep the lettering roughly the same proportion of the screen on a phone
	# and a desktop, while retaining depth testing against the world.
	_label.pixel_size = clampf(0.039 * 2.0 * tan(deg_to_rad(lens.fov * 0.5)) * depth / 38.0,
		0.0007, 0.004)
	_label.global_position = lens.project_position(screen, depth)
