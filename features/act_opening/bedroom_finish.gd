extends RefCounted
## Surface and contact details for the bedroom, in the furniture's own space.

const QUILT := """shader_type spatial;
varying vec3 cloth;

// The seam continues around the edge of the hanging quilt.
vec2 cells(vec3 p) {
	float fold = max(0.0, 0.49 - p.y);
	float u = p.x + fold * smoothstep(0.87, 1.01, p.x);
	float v = p.z + sign(p.z) * fold * smoothstep(0.33, 0.49, abs(p.z));
	return (vec2(u - 0.10, v) / vec2(0.245, 0.26));
}
void vertex() {
	cloth = VERTEX;
	vec2 q = cells(VERTEX);
	vec2 wave = 0.5 - 0.5 * cos(TAU * q);
	vec2 slope = 0.5 * TAU * sin(TAU * q) / vec2(0.245, 0.26);
	float loft = wave.x * wave.y;
	vec3 gradient = vec3(slope.x * wave.y, 0.0, slope.y * wave.x);
	gradient -= NORMAL * dot(NORMAL, gradient);
	VERTEX += NORMAL * (loft - 0.5) * 0.0025;
	NORMAL = normalize(NORMAL - gradient * 0.0025);
}
uniform vec3 dye : source_color;
void fragment() {
	vec2 q = cells(cloth);
	vec2 d = abs(fract(q + 0.5) - 0.5);
	float edge = min(d.x, d.y);
	float footprint = max(fwidth(q.x), fwidth(q.y));
	float detail = 1.0 - smoothstep(0.055, 0.20, footprint);
	float seam = 1.0 - smoothstep(0.012, 0.034 + footprint * 0.65, edge);
	vec2 wave = 0.5 - 0.5 * cos(TAU * q);
	float loft = wave.x * wave.y;
	float along = d.x < d.y ? q.y : q.x;
	float stitch = (1.0 - smoothstep(0.08, 0.20, edge))
		* smoothstep(0.52, 0.68, cos(along * TAU * 7.0));
	float weave = sin((cloth.x + cloth.y * 0.7) * 620.0)
		* sin((cloth.z + cloth.y * 0.55) * 620.0);
	float fibre = 1.0 - smoothstep(0.001, 0.004, length(fwidth(cloth)));
	ALBEDO = dye * (0.93 + 0.07 * loft - 0.12 * seam * detail
		+ 0.075 * stitch * detail + 0.035 * weave * fibre);
	ROUGHNESS = 0.93;
}
"""

const PAPER := """shader_type spatial;
varying vec3 paper;
void vertex() { paper = VERTEX; }
float hash(vec2 p) {
	vec3 a = fract(p.xyx * 0.1031);
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}
uniform vec3 dye : source_color;
void fragment() {
	vec2 uv = vec2(paper.x + paper.z, paper.y + paper.z * 0.31);
	float fine = 1.0 - smoothstep(0.0015, 0.006, length(fwidth(uv)));
	float grain = (hash(floor(uv * vec2(820.0, 410.0))) - 0.5) * fine;
	float fibre = sin(uv.x * 151.0 + sin(uv.y * 41.0) * 1.3);
	ALBEDO = dye * (0.965 + grain * 0.15 + fibre * 0.016);
	ROUGHNESS = 0.96;
}
"""

const OAK := """shader_type spatial;
varying vec3 point;
void vertex() { point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
uniform vec3 dye : source_color;
void fragment() {
	float crossgrain = point.y + point.z * 0.09;
	float bend = sin(point.x * 4.0 + point.z * 2.0) * 0.009;
	float grain = sin((crossgrain + bend) * 195.0);
	float visible = 1.0 - smoothstep(0.006, 0.024, fwidth(crossgrain));
	ALBEDO = dye * (0.97 + 0.035 * grain * visible);
	ROUGHNESS = 0.72;
}
"""

const CONTACT := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float bed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	vec2 a = abs(p);
	float shape = pow(pow(a.x, 4.0) + pow(a.y, 4.0), 0.25);
	float shade = (1.0 - smoothstep(0.68, 1.0, shape)) * 0.17;
	if (bed > 0.5) {
		// Four small pools at the posts anchor the bed to the boards.
		vec2 foot = abs(a - vec2(0.75, 0.56));
		shade += (1.0 - smoothstep(0.035, 0.15, length(foot))) * 0.24;
	}
	ALBEDO = vec3(0.105, 0.048, 0.022);
	ALPHA = shade;
}
"""

static func setup(model: Node3D, carton: Node3D, host: Node3D) -> void:
	if not is_instance_valid(model):
		return
	var quilt := Shader.new()
	quilt.code = QUILT
	var oak := Shader.new()
	oak.code = OAK
	var paper := Shader.new()
	paper.code = PAPER
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if not part or not part.mesh:
			continue
		for surface in part.mesh.get_surface_count():
			var src := part.get_active_material(surface) as StandardMaterial3D
			if not src:
				continue
			var label := (src.resource_name + " " + str(part.name)).to_lower()
			if "quilt" in label and "binding" not in label and "hem" not in label:
				var dye := src.albedo_color.lerp(Color("d3a45f"), 0.36)
				part.set_surface_override_material(surface, _paint(quilt, dye))
			elif "honey oak" in label:
				part.set_surface_override_material(surface, _paint(oak, src.albedo_color))
	if is_instance_valid(carton):
		for child in carton.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			var src := part.material_override as StandardMaterial3D
			if src and src.albedo_color in [Color("bd8955"), Color("d5a466"), Color("99683d")]:
				part.material_override = _paint(paper, src.albedo_color)
	var contact := Shader.new()
	contact.code = CONTACT
	_shadow(host, contact, model.global_transform, Vector3(0, 0.013, 0), Vector2(2.65, 1.70), true)
	if is_instance_valid(carton):
		_shadow(host, contact, Transform3D.IDENTITY, Vector3(0.81, 3.013, -1.68), Vector2(0.69, 0.91), false)

static func _paint(shader: Shader, color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("dye", color)
	return mat

static func _shadow(host: Node3D, shader: Shader, frame: Transform3D, at: Vector3,
		size: Vector2, is_bed: bool) -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("bed", 1.0 if is_bed else 0.0)
	var shade := MeshInstance3D.new()
	shade.name = "BedContact" if is_bed else "CartonContact"
	shade.mesh = plane
	shade.material_override = material
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(shade)
	shade.global_transform = Transform3D(frame.basis.orthonormalized(), frame * at)
