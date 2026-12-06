shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.48, 0.94, 0.88, 1.0);
uniform vec4 deep_color : source_color = vec4(0.035, 0.51, 0.62, 1.0);
uniform vec4 foam_color : source_color = vec4(0.96, 1.0, 0.93, 1.0);
uniform bool impact_mode = false;
uniform float flow_speed : hint_range(0.0, 4.0, 0.01) = 1.3;

varying vec2 waterfall_uv;

void vertex() {
	waterfall_uv = UV;
	if (!impact_mode) {
		float vertical_edge_mask = smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.90, 1.0, UV.y));
		float sheet_motion = sin(UV.x * 18.0 + UV.y * 5.0 - TIME * 1.7) * 0.014;
		sheet_motion += sin(UV.x * 31.0 - UV.y * 3.0 + TIME * 2.2) * 0.006;
		VERTEX += NORMAL * sheet_motion * vertical_edge_mask;
	}
}

void fragment() {
	vec2 uv = waterfall_uv;
	if (impact_mode) {
		float drift = uv.y * 10.0 - TIME * flow_speed;
		float churn_a = sin(uv.x * 13.0 + drift * 0.72 + sin(uv.y * 9.0 + TIME * 0.8) * 0.9);
		float churn_b = sin(uv.x * 21.0 - drift * 0.46 + TIME * 0.8);
		float broad_churn = sin(uv.x * 7.0 + uv.y * 4.0 + TIME * 0.65);
		float broken_foam = smoothstep(-0.62, 0.86, churn_a * 0.40 + churn_b * 0.27 + broad_churn * 0.33);
		float side_fade = smoothstep(0.0, 0.16, uv.x) * (1.0 - smoothstep(0.84, 1.0, uv.x));
		float landing_fade = smoothstep(0.0, 0.12, uv.y) * (1.0 - smoothstep(0.78, 1.0, uv.y));
		float coverage = broken_foam * side_fade * (0.72 + landing_fade * 0.28);
		ALBEDO = mix(deep_color.rgb, foam_color.rgb, 0.30 + coverage * 0.53);
		ALPHA = 0.12 + coverage * 0.48;
		ROUGHNESS = 0.80;
		SPECULAR = 0.055;
		EMISSION = foam_color.rgb * coverage * 0.036;
	} else {
		float ribbon_phase = uv.x * 29.0 + uv.y * 1.35 - TIME * flow_speed * 1.15;
		ribbon_phase += 0.32 * sin(uv.y * 5.5 - TIME * flow_speed * 0.7);
		float ribbon_core = pow(max(sin(ribbon_phase), 0.0), 7.0);
		float ribbon_body_wave = sin(uv.x * 17.0 + uv.y * 0.8 - TIME * flow_speed * 0.9);
		float ribbon_body = pow(max(ribbon_body_wave, 0.0), 3.2);
		float lower_foam = smoothstep(0.80, 1.0, uv.y) * (0.70 + 0.30 * sin(uv.x * 23.0 + TIME * 1.8));
		float depth_mix = smoothstep(0.0, 0.92, uv.y) * 0.56;
		vec3 water_color = mix(shallow_color.rgb, deep_color.rgb, depth_mix);
		water_color = mix(water_color, vec3(0.58, 0.84, 0.82), 0.32);
		water_color = mix(water_color, foam_color.rgb, 0.08 + ribbon_body * 0.25 + ribbon_core * 0.50 + lower_foam * 0.22);
		float middle_weight = sin(PI * uv.y);
		float edge_wobble = 0.028 * sin(uv.y * 18.0 - TIME * flow_speed * 0.5);
		edge_wobble += 0.014 * sin(uv.y * 37.0 + TIME * flow_speed * 0.25);
		float feather_width = mix(0.025, 0.19, middle_weight);
		float left_edge = smoothstep(edge_wobble, edge_wobble + feather_width, uv.x);
		float right_edge = smoothstep(-edge_wobble, -edge_wobble + feather_width, 1.0 - uv.x);
		float edge_taper = mix(1.0, left_edge * right_edge, middle_weight);
		ALBEDO = water_color;
		ALPHA = edge_taper * (0.70 + ribbon_body * 0.05 + ribbon_core * 0.14 + lower_foam * 0.07);
		ROUGHNESS = 0.28;
		SPECULAR = 0.22;
		EMISSION = shallow_color.rgb * (0.018 + ribbon_body * 0.025 + ribbon_core * 0.050) + foam_color.rgb * lower_foam * 0.060;
	}
}
