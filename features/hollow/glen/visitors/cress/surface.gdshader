shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.4, 0.6, 0.4, 1.0);
uniform vec4 light_tint : source_color = vec4(0.7, 0.8, 0.5, 1.0);
uniform float kind = 0.0;
varying vec3 p;

void vertex() { p = VERTEX; }

float hash(vec2 x) { return fract(sin(dot(x, vec2(43.31, 157.73))) * 4137.45); }
float grain_noise(vec2 x) {
	vec2 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float soft_line(float distance_to_line, float width, float pixel) {
	float aa = clamp(pixel,0.001,0.30);
	return (1.0-smoothstep(max(0.0,width-aa),width+aa,distance_to_line))*min(1.0,width/aa);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 q = vec2(p.x + 0.34 * p.z, p.y - 0.23 * p.z);
	float broad = grain_noise(q * 3.6);
	float texture_value = 0.0;
	if (kind > 1.5 && kind < 2.5) {
		vec2 fibre = vec2(UV.x*80.0 + 1.4*sin(UV.y*4.0), UV.y*9.0) + vec2(broad,0.0);
		float aa = 1.0 - smoothstep(0.6, 2.0, length(fwidth(fibre)));
		texture_value = (grain_noise(fibre) - 0.5) * 0.13 * aa;
	} else if (kind > 0.5) {
		vec2 weave = q * 145.0;
		float aa = 1.0 - smoothstep(0.6, 2.0, length(fwidth(weave)));
		texture_value = sin(weave.x * 6.283) * sin(weave.y * 6.283) * 0.065 * aa;
	}
	vec3 base = mix(tint.rgb, light_tint.rgb, clamp(0.23 + broad * 0.23 + p.y * 0.11, 0.0, 1.0));
	if (kind > 2.5) {
		// Petal seams live on the cloth surface and soften with pixel size.
		float du = fwidth(UV.x);
		float dv = fwidth(UV.y);
		float rib = soft_line(abs(UV.x-0.5),0.025,du) * smoothstep(0.08,0.22,UV.y);
		float hem = soft_line(abs(UV.y-0.94),0.022,dv);
		float edge = 1.0-smoothstep(0.015,0.075+min(du,0.18),min(UV.x,1.0-UV.x));
		base *= 1.0-0.11*edge;
		base = mix(base,light_tint.rgb,0.34*rib+0.30*hem);
	}
	ALBEDO = base * (0.93 + 0.09 * broad + texture_value);
	ROUGHNESS = kind > 1.5 && kind < 2.5 ? 0.73 : 0.84;
	SPECULAR = kind > 1.5 && kind < 2.5 ? 0.26 : 0.18;
	RIM = 0.12;
}
