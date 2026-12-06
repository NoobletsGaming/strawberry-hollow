shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform vec3 first_steps_breeze_vector_world;
global uniform float first_steps_breeze_strength;
global uniform float first_steps_breeze_phase;

uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength = 1.0;
uniform float roughness = 0.98;
uniform float specular = 0.5;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform vec4 footprint_bounds;
uniform vec2 height_bounds;
uniform vec3 cushion_pose = vec3(0.0);
uniform vec3 sole_left = vec3(0.0);
uniform vec3 sole_right = vec3(0.0);

float sole_pressure(vec2 position, vec3 contact) {
	return (1.0 - smoothstep(0.04, 0.47, distance(position, contact.xy))) * contact.z;
}

void vertex() {
	float activity = abs(cushion_pose.y) + length(cushion_pose.xz) + sole_left.z + sole_right.z;
	vec3 rest_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 footprint = (VERTEX.xz - footprint_bounds.xy) / max(footprint_bounds.zw, vec2(0.001));
	float rim = 1.0 - smoothstep(0.65, 1.0, length(footprint));
	float top = smoothstep(0.0, 0.69, (VERTEX.y - height_bounds.x) / max(height_bounds.y, 0.001));
	float crown = rim * top;
	if (activity > 0.0001) {
		float dent = max(sole_pressure(VERTEX.xz, sole_left), sole_pressure(VERTEX.xz, sole_right));
		VERTEX.y -= crown * (cushion_pose.y + 0.32 * dent);
		VERTEX.xz += crown * cushion_pose.xz;
	}
	vec2 wind_direction = first_steps_breeze_vector_world.xz;
	float phase = first_steps_breeze_phase + dot(rest_world.xz, wind_direction * 0.72);
	float wave = sin(phase) + 0.22 * sin(phase * 1.61 + 0.6);
	vec3 local_wind = inverse(mat3(MODEL_MATRIX)) * first_steps_breeze_vector_world;
	// Keep the rim anchored while the loose crown has the larger motion needed
	// for soft moss to read at normal gameplay camera distance.
	VERTEX += crown * local_wind * (0.045 * first_steps_breeze_strength * wave);
	UV = UV * uv_scale + uv_offset;
}

void fragment() {
	ALBEDO = base_color.rgb * texture(base_texture, UV).rgb;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
