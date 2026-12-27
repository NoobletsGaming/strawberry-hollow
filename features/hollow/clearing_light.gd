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

func setup(performance: Node) -> void:
	_meeting = performance
	_camera = performance.opening.sequence_camera
	global_transform = performance._props.global_transform
	_rng.seed = 4217
	for id in ["Shelter", "LooseTwig", "LooseFork"]:
		var piece: Node3D = performance._props.get_node_or_null(id)
		if piece:
			_items.append(piece)
			_was_visible.append(piece.visible)
			piece.hide()
	if DisplayServer.get_name() == "headless":
		return
	# Plum shadows, a low warm key and a small patch of cool skylight reflected
	# from the silk. Lighting stays inside this one clearing.
	_lamp(Vector3(-0.45, 1.78, 1.08), Color("ffe6bd"), 1.65, 3.3)
	_lamp(Vector3(2.06, 1.19, 0.76), Color("fff0d0"), 0.79, 2.3)
	_lamp(Vector3(1.30, 1.50, -0.97), Color("d1eafa"), 1.07, 2.85)
	_dark(Vector3(0.05, 0.019, 0.02), Vector2(1.2, 0.76), 0.68)
	_dark(Vector3(0.17, 0.023, 0.13), Vector2(0.88, 0.52), 0.49)
	_pool = _dark(Vector3(2.4, 0.018, 0), Vector2(0.98, 0.55), 0.62)
	_dark(Vector3(1.69, 0.014, -0.43), Vector2(2.2, 0.57), 0.33)
	_dark(Vector3(1.2, 0.017, -1.0), Vector2(5.85, 2.1), 0.72)
	_dark(Vector3(1.18, 0.011, 0.79), Vector2(5.90, 1.75), 0.54)
	_meadow()
	_dust()
	_lens = ShaderMaterial.new()
	_lens.shader = LENS
	_lens.render_priority = -126
	var rectangle := QuadMesh.new()
	rectangle.size = Vector2(2.0, 2.0)
	_layer = MeshInstance3D.new()
	_layer.name = "FocalPlane"
	_layer.mesh = rectangle
	_layer.material_override = _lens
	_layer.extra_cull_margin = 12.0
	_layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_layer)

func reset() -> void:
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

func _meadow() -> void:
	# Fine, irregular grass tufts around the clearing edge and a scattering
	# of small fallen petals. One mesh keeps the cutaway inexpensive.
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 240:
		var at := Vector3(_rng.randf_range(-1.6, 3.7), 0.001, _rng.randf_range(-1.44, 1.16))
		var near := minf(Vector2(at.x, at.z).length(), Vector2(at.x - 0.62, at.z - 0.12).length())
		if near < 0.46 or (at.z > -0.64 and at.z < 0.35 and at.x >= -0.52 and at.x < 3.13):
			continue
		var height := _rng.randf_range(0.037, 0.15) * (1.6 if at.z < -0.65 else 1.0)
		var base := Color("334728").lerp(Color("677737"), _rng.randf())
		var tip := base.lerp(Color("c6cb54"), _rng.randf_range(0.32, 0.74))
		for j in 4:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
			var side := dir.cross(Vector3.UP) * _rng.randf_range(0.007, 0.020)
			var root := at + dir * 0.023
			var bend := root + (dir * 0.29 + Vector3.UP * 0.65) * height
			var point := root + (dir * 0.72 + Vector3.UP) * height
			_tri(surf, root - side, root + side, bend - side * 0.65, base, base, tip)
			_tri(surf, bend - side * 0.65, root + side, bend + side * 0.65, tip, base, tip)
			_tri(surf, bend - side * 0.65, bend + side * 0.65, point, tip, tip, tip.lightened(0.18))
	for i in 37:
		var at := Vector3(_rng.randf_range(-1.15, 3.7), 0.016, _rng.randf_range(-0.66, 1.02))
		var dir := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		var tip := at + dir * _rng.randf_range(0.034, 0.081) + Vector3.UP * 0.006
		var side := dir.cross(Vector3.UP) * at.distance_to(tip) * 0.31
		var c := at.lerp(tip, 0.6) - Vector3.UP * 0.005
		var amber := Color("dab04b").lerp(Color("f6cf9b"), _rng.randf())
		for sign_side in [-1.0, 1.0]:
			var edge: Vector3 = c + Vector3.UP * 0.008 + side * sign_side
			_tri(surf, at, c, edge, amber.darkened(0.4), amber, amber.lightened(0.19))
			_tri(surf, c, tip, edge, amber, amber.lightened(0.21), amber)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.88
	mat.rim_enabled = true
	mat.rim = 0.27
	surf.set_material(mat)
	surf.generate_normals()
	var field := MeshInstance3D.new()
	field.mesh = surf.commit()
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)

func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	s.set_color(ca.srgb_to_linear())
	s.add_vertex(a)
	s.set_color(cb.srgb_to_linear())
	s.add_vertex(b)
	s.set_color(cc.srgb_to_linear())
	s.add_vertex(c)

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
	if is_instance_valid(_layer):
		_layer.visible = lens
	if is_instance_valid(_pool):
		_pool.visible = shade

func advance(delta: float, push: float) -> void:
	if not is_instance_valid(_layer):
		return
	_time += delta
	_layer.global_transform = _camera.global_transform.translated_local(Vector3.FORWARD * 0.2)
	var behind := to_local(_camera.global_position).z
	_lens.set_shader_parameter(&"sharp_to", behind + 0.51 + 0.04 * push)
	var pip: Vector3 = _meeting._pip.position
	_pool.position = Vector3(pip.x, 0.02, pip.z)
	_pool.scale = Vector3.ONE * clampf(1.0 + 0.7 * pip.y, 0.82, 1.23)
	for i in _motes.size():
		var t := _time * (0.32 + (i % 7) * 0.038) + i * 19.7
		_motes[i].position = _seeds[i] + Vector3(0.11 * sin(t), 0.09 * sin(t * 1.8), 0.05 * cos(t))
		_motes[i].scale = Vector3.ONE * (0.0025 + 0.008 * pow(0.5 + 0.5 * sin(t * 2.0), 3.0))
