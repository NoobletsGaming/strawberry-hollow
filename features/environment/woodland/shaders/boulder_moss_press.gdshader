shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://features/water/shaders/water_caustics.gdshaderinc"

global uniform vec3 first_steps_breeze_vector_world;
global uniform float first_steps_breeze_strength;
global uniform float first_steps_breeze_phase;

uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_base_texture = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal_texture = false;
uniform sampler2D packed_surface_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_packed_surface_texture = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.96;
uniform float base_specular : hint_range(0.0, 1.0) = 0.5;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform vec4 wind_bounds = vec4(0.0, 1.0, 0.0, 0.0); // Local minimum Y, height, footprint center XZ.
uniform vec2 wind_footprint = vec2(0.5);
uniform float moss_sway_amplitude = 0.014;
uniform float moss_contact_radius = 0.17;
uniform vec4 moss_contacts[4];
uniform float moss_rebound_age[4];

varying vec3 world_position;
varying vec3 world_normal;
varying float moss_press;

void vertex() {
	UV = UV * uv_scale + uv_offset;
	vec3 rest_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	moss_press = 0.0;
	float moss_rebound = 0.0;
	for (int index = 0; index < 4; index++) {
		vec4 contact = moss_contacts[index];
		float radius = index < 2 ? moss_contact_radius : moss_contact_radius * 0.82;
		float patch = 1.0 - smoothstep(0.0, radius, distance(rest_world, contact.xyz));
		moss_press = max(moss_press, patch * contact.w);
		if (moss_rebound_age[index] >= 0.0) {
			float rebound = exp(-moss_rebound_age[index] * 6.5)
				* max(0.0, sin(moss_rebound_age[index] * 24.0));
			moss_rebound = max(moss_rebound, patch * rebound);
		}
	}
	float height_fraction = clamp((VERTEX.y - wind_bounds.x) / max(wind_bounds.y, 0.001), 0.0, 1.0);
	vec2 footprint = (VERTEX.xz - wind_bounds.zw) / max(wind_footprint, vec2(0.001));
	float crown = smoothstep(0.08, 0.68, height_fraction)
		* (1.0 - smoothstep(0.68, 1.0, length(footprint)));
	// A little movement remains visible on upright moss patches, while the
	// underside of rocks stays still. The mask and bounds keep the substrate fixed.
	float exposed_surface = mix(0.32, 1.0, smoothstep(-0.12, 0.72, world_normal.y));
	vec2 wind_direction = first_steps_breeze_vector_world.xz;
	float wind_phase = first_steps_breeze_phase + dot(rest_world.xz, wind_direction * 0.42);
	float wind_wave = sin(wind_phase) + 0.24 * sin(wind_phase * 1.73 + 0.8);
	float wind_motion = moss_sway_amplitude * first_steps_breeze_strength * wind_wave * crown * exposed_surface;
	vec3 wind_tangent = vec3(wind_direction.x, 0.0, wind_direction.y);
	wind_tangent -= world_normal * dot(wind_tangent, world_normal);
	vec3 deformation = wind_tangent * wind_motion
		+ world_normal * (0.0025 * wind_motion + 0.010 * moss_rebound - 0.028 * moss_press);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * deformation;
	world_position = rest_world + deformation;
}

void fragment() {
	vec3 albedo = has_base_texture ? texture(base_texture, UV).rgb : vec3(1.0);
	vec3 base = base_color.rgb * albedo * (1.0 - 0.14 * moss_press);
	float face_weight = mix(0.22, 1.0, smoothstep(-0.12, 0.76, normalize(world_normal).y));
	float fringe_light = 0.0;
	float fringe_side = 0.0;
	float light_pattern = water_caustic_light_layers(world_position, fringe_light, fringe_side) * face_weight;
	vec3 caustics = water_caustic_color.rgb * light_pattern * water_caustic_strength;
	if (water_caustic_fringe_strength > 0.001) {
		caustics += water_caustic_spectral_color(fringe_side) * fringe_light * face_weight *
			water_caustic_strength * water_caustic_fringe_strength;
	}
	ALBEDO = base + caustics * 0.34;
	if (has_normal_texture) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	ROUGHNESS = roughness;
	AO = 1.0;
	if (use_packed_surface_texture) {
		vec3 packed_surface = texture(packed_surface_texture, UV).rgb;
		AO = packed_surface.r;
		ROUGHNESS *= packed_surface.g;
	}
	EMISSION = caustics * 0.16;
	SPECULAR = base_specular;
}
