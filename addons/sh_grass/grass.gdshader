shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_burley, specular_disabled;

uniform vec4 root_color : source_color = vec4(0.16, 0.27, 0.075, 1.0);
uniform vec4 leaf_color : source_color = vec4(0.37, 0.57, 0.16, 1.0);
uniform vec4 tip_color : source_color = vec4(0.65, 0.73, 0.30, 1.0);
uniform float wind_speed : hint_range(0.0, 4.0) = 1.25;
uniform float wind_bend : hint_range(0.0, 1.0) = 0.17;
uniform float presence_bend : hint_range(0.0, 1.0) = 0.32;

// Per batch values; the material can be shared by all patches.
instance uniform vec3 grass_wind = vec3(1.0, 0.0, 0.0);
instance uniform float grass_presence_enabled = 0.0;
instance uniform float grass_wind_enabled = 1.0;
varying float tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float height_weight = UV.y * UV.y;
	float wave = sin(dot(root.xz, vec2(1.7, 2.3)) - TIME * wind_speed * 2.0 + INSTANCE_CUSTOM.y * 2.0);
	wave += 0.35 * sin(dot(root.xz, vec2(4.1, -1.9)) + TIME * wind_speed * 2.7);
	vec2 wind = grass_wind.xz * wave * wind_bend * grass_wind_enabled;
	// The last two custom channels store the local response, including recovery.
	vec2 response = INSTANCE_CUSTOM.zw * 2.0 - 1.0;
	float strength = max(0.0, (length(response) - 0.006) / 0.994);
	vec2 radial = response / max(length(response), 0.0001);
	float instance_scale = length(MODEL_MATRIX[1].xyz);
	vec2 bend = radial * strength * presence_bend * instance_scale * grass_presence_enabled;
	float press = clamp(strength * grass_presence_enabled, 0.0, 1.0);
	float lay_weight = mix(height_weight, UV.y, press);
	VERTEX.xz += wind * height_weight * (1.0 - press * 0.95) + bend * lay_weight;
	// Compress every upright vertex into the low canopy while keeping roots fixed.
	float height_above_root = max(VERTEX.y - root.y, 0.0);
	float flat_height = min(height_above_root, 0.035 * instance_scale);
	VERTEX.y = root.y + mix(height_above_root, flat_height, press);
	// Soft upward lighting gives the narrow leaves a common canopy normal.
	NORMAL = vec3(0.0, 1.0, 0.0);
	tint = INSTANCE_CUSTOM.x;
}

void fragment() {
	float height = clamp(UV.y, 0.0, 1.0);
	float basal = step(1.5, UV.x);
	float blade_u = UV.x - 2.0 * basal;
	vec3 color = mix(root_color.rgb, leaf_color.rgb, smoothstep(0.0, 0.65, height));
	color = mix(color, tip_color.rgb, smoothstep(0.63, 1.0, height) * 0.72);
	color = mix(color, mix(root_color.rgb, leaf_color.rgb, 0.58 + height * 0.65), basal);
	// A narrow central vein and shaded edges give each leaf a painted ridge.
	float ridge = 1.0 - smoothstep(0.025, 0.19, abs(blade_u - 0.5));
	float edge = smoothstep(0.34, 0.5, abs(blade_u - 0.5));
	color *= (0.83 + 0.29 * tint) * (1.0 + 0.13 * ridge - 0.10 * edge);
	ALBEDO = color;
	ROUGHNESS = 0.95;
}
