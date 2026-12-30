extends Node3D
## Close-focus light for the clearing. All geometry is local to the original
## seat; releasing this scene leaves the authored opening unchanged.

const LENS := preload("res://features/hollow/clearing_light.gdshader")
const CONTACT := preload("res://features/hollow/contact.gdshader")
var _meeting: Node
var _camera: Camera3D
var _lens: ShaderMaterial
var _layer: MeshInstance3D
var _pool: MeshInstance3D
var _items: Array[Node3D] = []
var _was_visible: Array[bool] = []
var _motes: Array[MeshInstance3D] = []
var _seeds: Array[Vector3] = []
var _time := 0.0
var _rng := RandomNumberGenerator.new()

var _moss: Array[ShaderMaterial] = []
var _near_visit := true
var _twig := true
var _sun: DirectionalLight3D
var _shadow := 1.0

func setup(performance: Node, portrait := false) -> void:
	_meeting = performance
	_camera = performance.opening.sequence_camera
	global_transform = performance._props.global_transform
	_rng.seed = 4217
	if is_instance_valid(performance._bower):
		for id in ["Carpet", "Tufts"]:
			var patch: MeshInstance3D = performance._bower.get_node(id)
			patch.material_override = patch.mesh.surface_get_material(0).duplicate()
			_moss.append(patch.material_override)
	if not portrait:
		clear_floor()
	if DisplayServer.get_name() == "headless":
		return
	if portrait and _twig:
		_sun = performance.opening.get_node_or_null("Sun")
		if _sun:
			# The rim of a two-storey leaf projects a hard diagonal across
			# Chibi's face. Light scattered from the clearing fills that shade.
			_shadow = _sun.shadow_opacity
			_sun.shadow_opacity = _shadow*.24
	# Plum shadows, a low warm key and a small patch of cool skylight reflected
	# from the silk. Lighting stays inside this one clearing.
	_lamp(Vector3(-0.61,1.29,0.63), Color("ffe6bc"), 0.23, 2.86)
	_lamp(Vector3(1.48,1.21,0.76), Color("fff2d5"), 0.215, 2.29)
	_lamp(Vector3(0.88,1.50,-0.90), Color("ffd293"), 1.32, 3.54)
	_lamp(Vector3(2.83,1.13,0.39), Color("ffecbf"), 0.265, 2.52)
	_pool = _dark(Vector3(1.64,0.021,0),Vector2(.89,.54),.41)
	_dark(Vector3(.89,.014,-1.0),Vector2(5.45,1.78),.25)
	_dust()
	_lens = ShaderMaterial.new()
	_lens.shader = LENS
	_lens.render_priority = -126
	_lens.set_shader_parameter(&"detail",.5 if OS.has_feature("mobile") else 1.)
	var rectangle := QuadMesh.new()
	rectangle.size = Vector2(2.0, 2.0)
	_layer = MeshInstance3D.new()
	_layer.name = "FocalPlane"
	_layer.mesh = rectangle
	_layer.material_override = _lens
	_layer.extra_cull_margin = 12.0
	_layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_layer)

func _leave_clearing() -> void:
	if is_instance_valid(_sun):
		_sun.shadow_opacity = _shadow
	_sun = null

func clear_floor() -> void:
	_leave_clearing()
	_twig = false
	for id in ["Shelter", "LooseTwig", "LooseFork"]:
		var piece: Node3D = _meeting._props.get_node_or_null(id)
		if piece:
			_items.append(piece)
			_was_visible.append(piece.visible)
			piece.hide()
	_update_ground()

func _update_ground() -> void:
	for ground in _moss:
		ground.set_shader_parameter(&"pip",_meeting._pip.position)
		ground.set_shader_parameter(&"visit", 1.0 if _near_visit else 0.0)
		ground.set_shader_parameter(&"twig", 1.0 if _twig else 0.0)
		ground.set_shader_parameter(&"beetle",_meeting._beetle.position)

func reset() -> void:
	_leave_clearing()
	for i in _items.size():
		if is_instance_valid(_items[i]):
			_items[i].visible = _was_visible[i]
	_items.clear()

func _lamp(where: Vector3, hue: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = hue
	lamp.light_energy = energy
	lamp.light_specular = 0.26
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.45
	lamp.position = where
	add_child(lamp)

func _dark(at: Vector3, spread: Vector2, alpha: float) -> MeshInstance3D:
	var card := PlaneMesh.new()
	card.size = spread
	var ink := ShaderMaterial.new()
	ink.shader = CONTACT
	ink.render_priority = -115
	ink.set_shader_parameter(&"strength", alpha)
	var item := MeshInstance3D.new()
	item.mesh = card
	item.material_override = ink
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.position = at
	add_child(item)
	return item

func _dust() -> void:
	var pollen := SphereMesh.new()
	pollen.radial_segments = 6
	pollen.rings = 3
	var honey := StandardMaterial3D.new()
	honey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	honey.albedo_color = Color("ffe998")
	pollen.material = honey
	for i in 23:
		var item := MeshInstance3D.new()
		item.mesh = pollen
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(item)
		_motes.append(item)
		_seeds.append(Vector3(_rng.randf_range(-1.5, 3.8), _rng.randf_range(0.12, 1.8), _rng.randf_range(-1.8, -0.59)))

func set_closeup(lens: bool, shade: bool) -> void:
	_near_visit = shade
	_update_ground()
	if is_instance_valid(_layer):
		_layer.visible = lens
	if is_instance_valid(_pool):
		_pool.visible = shade

func advance(delta: float, push: float) -> void:
	if not is_instance_valid(_layer):
		return
	_update_ground()
	_time += delta
	_layer.global_transform = _camera.global_transform.translated_local(Vector3.FORWARD * 0.2)
	var behind := to_local(_camera.global_position).z
	_lens.set_shader_parameter(&"sharp_to", maxf(0.35, behind + 0.27 + 0.51 * push + (0.53 if _meeting.time > 3.08 and _meeting.time < 6.89 else 0.0)))
	var seated := smoothstep(7.4,10.7,float(_meeting.time)) if _twig else 0.0
	_lens.set_shader_parameter(&"sitting",seated*smoothstep(1.55,2.56,behind))
	var pip: Vector3 = _meeting._pip.position
	_pool.position = Vector3(pip.x, 0.02, pip.z)
	_pool.scale = Vector3.ONE * clampf(1.0 + 0.7 * pip.y, 0.82, 1.23)
	for i in _motes.size():
		var t := _time * (0.32 + (i % 7) * 0.038) + i * 19.7
		_motes[i].position = _seeds[i] + Vector3(0.11 * sin(t), 0.09 * sin(t * 1.8), 0.05 * cos(t))
		_motes[i].scale = Vector3.ONE * (0.0025 + 0.008 * pow(0.5 + 0.5 * sin(t * 2.0), 3.0))
