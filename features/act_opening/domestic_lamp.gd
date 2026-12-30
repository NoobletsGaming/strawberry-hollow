extends Node3D
## A small pleated reading lamp beside the lounge sofa.

const WOOD := Color("a56c3e")
const EDGE := Color("774727")
const BRASS := Color("bd8d4e")
const LINEN := Color("d7ae76")
const DAYLIGHT := preload("res://features/act_opening/domestic_daylight.gd")
var _oak: Shader
var _contact: ShaderMaterial

func _ready() -> void:
	_oak = Shader.new()
	_oak.code = DAYLIGHT.OAK
	var contact_shader := Shader.new()
	contact_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
void fragment() {
	float d = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = vec3(0.10, 0.048, 0.022);
	ALPHA = 0.25 * (1.0 - smoothstep(0.48, 1.0, d));
}"""
	_contact = ShaderMaterial.new()
	_contact.shader = contact_shader
	# The round table, rolled rim and splayed feet keep the lamp off the floor.
	_cylinder(Vector3(0, 0.575, 0), 0.275, 0.275, 0.045, WOOD)
	_cylinder(Vector3(0, 0.545, 0), 0.255, 0.255, 0.025, EDGE)
	for i in 3:
		var a := TAU * i / 3.0 + 0.3
		var radial := Vector3(cos(a), 0, sin(a))
		var start := radial * 0.165 + Vector3.UP * 0.54
		var end := radial * 0.235 + Vector3.UP * 0.025
		_rod(start, end, 0.030, 0.019, WOOD)
		_cylinder(end - Vector3.UP * 0.010, 0.022, 0.022, 0.025, EDGE)
		_shadow(radial * 0.235 + Vector3.UP * 0.014, 0.12)
	_cylinder(Vector3(0, 0.616, 0), 0.105, 0.087, 0.036, BRASS)
	_shadow(Vector3(0, 0.599, 0), 0.32)
	_cylinder(Vector3(0, 0.641, 0), 0.073, 0.055, 0.020, BRASS)
	_rod(Vector3(0, 0.65, 0), Vector3(0, 0.96, 0), 0.019, 0.013, BRASS)
	_cylinder(Vector3(0, 0.928, 0), 0.031, 0.031, 0.062, BRASS)
	_shade()
	_ring(0.925, 0.176)
	_ring(1.153, 0.095)
	_cylinder(Vector3(0, 1.160, 0), 0.013, 0.009, 0.022, BRASS)
	# A short pull hangs just beneath the rim.
	_rod(Vector3(0.060, 0.935, 0.014), Vector3(0.060, 0.834, 0.014), 0.0018, 0.0018, BRASS)
	_cylinder(Vector3(0.060, 0.827, 0.014), 0.008, 0.005, 0.018, BRASS)
	var glow := OmniLight3D.new()
	glow.name = "LinenGlow"
	glow.position = Vector3(0, 1.005, 0)
	glow.light_color = Color("ffdfab")
	glow.light_energy = 0.24
	glow.omni_range = 1.8
	glow.omni_attenuation = 1.5
	add_child(glow)

func _part(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	add_child(part)
	part.position = at
	return part

func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.74
	mat.metallic = 0.32 if color == BRASS else 0.0
	return mat

func _finish(color: Color) -> Material:
	if color != WOOD and color != EDGE:
		return _material(color)
	var mat := ShaderMaterial.new()
	mat.shader = _oak
	mat.set_shader_parameter("dye", color)
	return mat

func _shadow(at: Vector3, width: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * width
	var part := _part(plane, at, _contact)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _cylinder(at: Vector3, bottom: float, top: float, height: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 32
	_part(mesh, at, _finish(color))

func _rod(a: Vector3, b: Vector3, bottom: float, top: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 16
	var item := _part(mesh, (a + b) * 0.5, _finish(color))
	item.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))

func _ring(y: float, radius: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.004
	mesh.outer_radius = radius + 0.004
	mesh.rings = 64
	_part(mesh, Vector3.UP * y, _material(BRASS))

func _shade() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := _material(LINEN)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	# The ceiling is lit from outside. Keep the linen's folds readable even
	# directly beneath the sun, with the small light providing the room glow.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Twenty-four gentle folds, each sampled four times.
	for i in 96:
		for corner in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0),
				Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var angle: float = TAU * (float(i) + corner.x) / 96.0
			var up: float = corner.y
			var fold := cos(angle * 24.0)
			var radius := lerpf(0.176, 0.095, up) + 0.0025 * fold
			var radial := Vector3(cos(angle), 0, sin(angle))
			var tangent := Vector3(-sin(angle), 0, cos(angle))
			var normal := (radial + Vector3.UP * 0.355
				+ tangent * sin(angle * 24.0) * 0.0025 * 24.0 / radius).normalized()
			surface.set_normal(normal)
			surface.set_color(Color.WHITE * (0.83 + 0.12 * fold + 0.035 * up))
			surface.add_vertex(radial * radius + Vector3.UP * lerpf(0.925, 1.153, up))
	_part(surface.commit(), Vector3.ZERO, mat)
