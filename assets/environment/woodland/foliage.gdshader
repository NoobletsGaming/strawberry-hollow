shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float shininess : hint_range(0.0, 1.0) = 0.4;
uniform float plant_height = 0.5;
uniform float wind_amplitude = 0.0;
uniform float wind_amplitude_scale = 1.0;
uniform bool use_ambient_wind_phase = false;
uniform bool use_first_steps_breeze = false;
global uniform float first_steps_breeze_phase;
global uniform float first_steps_breeze_strength;
uniform bool foliage_visible = true;
uniform bool use_vertex_wind_weight = false;
uniform float vertex_tint : hint_range(0.0, 1.0) = 0.0;
uniform float transmission : hint_range(0.0, 1.0) = 0.12;
uniform vec4 backlight_color : source_color = vec4(0.84, 0.87, 0.56, 1.0);
uniform float detail_cutout : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D color_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength = 0.0;
uniform bool use_color_map = false;
uniform bool use_detail_map = false;
uniform bool use_roughness_map = false;
uniform bool use_surface_map = false;
instance uniform vec3 creek_contact_bend = vec3(0.0);

void vertex() {
	float vertex_weight = use_vertex_wind_weight ? COLOR.a : 1.0;
	float anchor = clamp(VERTEX.y / plant_height, 0.0, 1.0) * vertex_weight;
	vec2 base_world = MODEL_MATRIX[3].xz;
	float phase_origin = use_ambient_wind_phase ? first_steps_breeze_phase : TIME * 1.122;
	float phase = phase_origin + dot(base_world, vec2(1.2, 0.74));
	vec3 wind = vec3(sin(phase), 0.0, 0.62 * sin(phase + 1.1));
	float anchored_weight = anchor * anchor;
	float breeze_strength = use_first_steps_breeze ? first_steps_breeze_strength : 1.0;
	VERTEX += wind * wind_amplitude * wind_amplitude_scale * breeze_strength * anchored_weight;
	VERTEX += creek_contact_bend * anchored_weight;
}

void fragment() {
	if (!foliage_visible) {
		discard;
	}
	vec3 color = base_color.rgb;
	if (use_color_map) {
		color *= texture(color_map, UV).rgb;
	}
	if (use_detail_map) {
		float detail = texture(detail_map, UV).r;
		if (detail < detail_cutout) {
			discard;
		}
		color *= 1.0 + 0.12 * detail;
	}
	ALBEDO = color * mix(vec3(1.0), COLOR.rgb, vertex_tint);
	ROUGHNESS = roughness;
	if (use_roughness_map) {
		ROUGHNESS = texture(roughness_map, UV).r;
	}
	if (use_surface_map) {
		vec3 surface = texture(surface_map, UV).rgb;
		AO = surface.r;
		ROUGHNESS = surface.g;
	}
	SPECULAR = shininess;
	if (normal_strength > 0.0) {
		NORMAL_MAP = texture(normal_map, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	vec3 backlight = mix(ALBEDO, backlight_color.rgb, 0.25);
	BACKLIGHT = backlight * transmission;
}
