extends RefCounted
## Small fittings shared by the travelling and parked hatchback.

const SHAPES := preload("res://features/act_opening/ride_shapes.gd")

static func fit(host: Node3D) -> void:
	var plate := Node3D.new()
	plate.name = "RearNumberPlate"
	host.add_child(plate)
	SHAPES.box(plate, Vector3(0, 0.66, 2.076), Vector3(0.46, 0.145, 0.018), Color("75604a"))
	SHAPES.box(plate, Vector3(0, 0.66, 2.088), Vector3(0.425, 0.115, 0.008), Color("ead7a9"))
	var text := Label3D.new()
	text.text = "HLY 7"
	text.font_size = 32
	text.pixel_size = 0.0026
	text.modulate = Color("544333")
	text.outline_size = 0
	text.position = Vector3(0, 0.66, 2.095)
	plate.add_child(text)
	for x in [-0.193, 0.193]:
		SHAPES.oval(plate, Vector3(x, 0.66, 2.095), Vector3(0.014, 0.014, 0.006), Color("88775e"))

static func ride_contact(host: Node3D) -> void:
	var shade := MeshInstance3D.new()
	shade.name = "RoadContact"
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.73, 4.95)
	shade.mesh = plane
	shade.position.y = -0.022
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
void fragment() {
	vec2 p = abs(UV - 0.5);
	float body = 1.0 - smoothstep(0.245, 0.5, max(p.x, p.y));
	float wheel = 1.0 - smoothstep(0.018, 0.137, length((p - vec2(0.31, 0.25)) * vec2(1.0, 1.65)));
	ALBEDO = vec3(0.028, 0.016, 0.012);
	ALPHA = min(0.77, 0.54 * body + 0.41 * wheel);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	shade.material_override = material
	host.add_child(shade)
