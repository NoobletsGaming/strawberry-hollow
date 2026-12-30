extends MeshInstance3D
## Softer distance, warm reflected light and a contact shadow while exploring.
## Each chore or conversation with its own focal plane retains that camera.
const GLASS := preload("res://features/hollow/art/clover_lens.gdshader")
var _host: Node
var _story: Node
var _settings: Node
var _glass: ShaderMaterial
var _follow: Camera3D
var _clear := 4.5
var _sun: DirectionalLight3D

func setup(host: Node) -> void:
	_host = host
	_story = host.opening
	_sun = _story.get_node("Sun")
	_settings = _story.get_node("/root/GameSettings")
	name = "CloverLight"
	process_priority = 118
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	mesh = quad
	_glass = ShaderMaterial.new()
	_glass.shader = GLASS
	_glass.render_priority = -127
	material_override = _glass
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 3.
	hide()

func _available() -> bool:
	if _settings.quality <= 0:
		return false
	if _story.phase == &"small":
		return is_instance_valid(_story.bank) and _story.bank.control_restored
	if _story.phase != &"hollow" or not is_instance_valid(_host.route):
		return false
	var path = _host.route
	if path.phase not in [&"trail",&"tree"]:
		return false
	if is_instance_valid(path.sun) and _lit(path.sun._layer):
		return false
	if is_instance_valid(path.council) and is_instance_valid(path.council.light) and _lit(path.council.light._glass):
		return false
	return not (is_instance_valid(path.moss) and is_instance_valid(path.moss.lens) and _lit(path.moss.lens._glass))

static func _lit(plane: MeshInstance3D) -> bool:
	return is_instance_valid(plane) and plane.is_visible_in_tree()

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not _available():
		hide()
		_follow = null
		return
	show()
	global_transform = camera.global_transform.translated_local(Vector3.FORWARD*.245)
	var hour := 10.5
	var filtered_sun := .0
	var cutaway := .0
	var is_shot: bool = camera != _story.gameplay_camera
	if _story.phase == &"hollow":
		var day = _host.route.day
		if is_instance_valid(day) and day.beat != &"idle":
			hour = day._sky()
			cutaway = day.cutaway
			if not is_shot and is_instance_valid(day.light):
				filtered_sun = day.light.canopy_light
	var eyes: Vector3 = _story.runner.global_position+Vector3.UP*.68
	var reach := camera.global_position.distance_to(eyes)
	var keep := maxf(4.34,reach+2.35)
	if cutaway>.01:
		keep = lerpf(keep,reach+1.28,cutaway)
	# Hold the walking focus steady when passing behind a thin stem.
	# A cut takes immediate effect, even when the old lens had been short.
	var ease := 1. if _follow!=camera else 1.-exp(-delta*6.25)
	_follow = camera
	_clear = lerpf(_clear,keep,ease)
	_glass.set_shader_parameter(&"clear_to",_clear)
	_glass.set_shader_parameter(&"portrait",1. if is_shot and cutaway<.8 else .0)
	_glass.set_shader_parameter(&"room",cutaway)
	_glass.set_shader_parameter(&"oak_light",filtered_sun)
	var height := sin((hour-5.80)*PI/12.65)
	_glass.set_shader_parameter(&"noon",smoothstep(-.19,.33,height))
	_glass.set_shader_parameter(&"afterglow",smoothstep(-.38,-.025,height)*(1.-smoothstep(.12,.48,height)))
	_glass.set_shader_parameter(&"fine",_settings.quality>1)
	_glass.set_shader_parameter(&"light_dir",_sun.global_basis.z.normalized())
