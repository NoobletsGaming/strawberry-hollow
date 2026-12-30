shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int kind = 0; // 0 is flowing, 1 is the still pool
uniform int season = 0;
uniform float flow = 0.0;
uniform bool adjust_level = false;
uniform float level_y = 0.205;
uniform float front = 1.08;
uniform float tail = -0.08;
uniform float waves = -1.0;
uniform vec2 ring_source = vec2(0.0);
varying vec3 local_p;
varying vec3 world_p;
varying vec3 view_x;
varying vec3 view_z;
varying vec2 surface_uv;

void vertex() {
	surface_uv = UV;
	if (adjust_level) {
		// The last part sinks just under the pool, at every supplied level.
		VERTEX.y = mix(VERTEX.y, level_y - 0.012, smoothstep(0.76, 1.0, UV.x));
	}
	local_p = VERTEX;
	// Local dapple avoids high-coordinate precision seams across one pool.
	world_p = VERTEX + vec3(3.31,0.0,-1.75);
	view_x = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	view_z = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

// Local shadows follow the moving hulls, even without a filtered shadow map.
uniform vec2 pier = vec2(10.0);
uniform vec3 skiff = vec3(10.0, 10.0, 0.0);

// Transform water samples into the moving boat's local frame. Each
// of fold_boat.B -> R's six panels has two triangles. Their planes
// intersect for a convex fold or join for a concave fold. Leave
// 1.4 mm for the stitched paper edge. Roll and pitch both matter.
uniform mat4 skiff_local;
bool in_paper(vec4 h) {
	return
	max(dot(h, vec4(0.431182, -0.753406, 0.496449, -0.107660)),
		dot(h, vec4(0.418197, -0.470487, 0.777016, -0.174173))) <= 0.0014 &&
	max(dot(h, vec4(0.549478, -0.835508, 0.000000, -0.044839)),
		dot(h, vec4(0.582200, -0.812883, 0.016258, -0.049505))) <= 0.0014 &&
	min(dot(h, vec4(0.632717, -0.429551, -0.644326, -0.144973)),
		dot(h, vec4(0.272982, -0.696767, -0.663322, -0.122520))) <= 0.0014 &&
	max(dot(h, vec4(-0.389852, -0.792181, -0.469538, -0.102771)),
		dot(h, vec4(-0.376401, -0.513906, -0.770859, -0.173443))) <= 0.0014 &&
	min(dot(h, vec4(-0.584690, -0.811257, 0.000000, -0.047323)),
		dot(h, vec4(-0.552647, -0.833249, 0.016665, -0.042579))) <= 0.0014 &&
	min(dot(h, vec4(-0.660633, -0.388833, 0.642163, -0.143945)),
		dot(h, vec4(-0.316209, -0.653616, 0.687604, -0.126370))) <= 0.0014;
}

void fragment() {
	vec2 p = local_p.xz;
	bool basin = kind == 1;
	float age = TIME * (basin ? 0.21 : 0.57);
	vec2 current = vec2(0.044*sin(age), age);
	float rolling = grain_noise(p * vec2(3.3, 4.7) + current);
	float small = grain_noise(p * vec2(8.5, 10.7) + vec2(rolling * 1.33, age * 2.41));
	float crest = 0.0;
	float wake = 0.0;
	float inlet = 0.0;
	float edge = 0.0;
	float d = length(p-ring_source);
	if (!basin) {
		float t = surface_uv.x;
		float u = abs(surface_uv.y);
		float end = t + 0.026 * (small - 0.50) + u * u * 0.032;
		if (end > front || end < tail) { discard; }
		crest = smoothstep(front-0.060,front,end) + 0.34*(1.0-smoothstep(tail,tail+0.054,end));
		float flowline = cos((adjust_level ? 50.0 : 10.0)*t-11.1*TIME+3.7*small+1.97*u);
		wake = (0.27+0.42*small) * smoothstep(0.82,1.0,flowline) * flow;
		edge = smoothstep(0.53, 0.99, u);
	} else {
		edge = smoothstep(mix(0.53,0.62,flow), 0.86, surface_uv.x);
		if (waves >= 0.0) {
			float age_at_p = 1.49 * waves - d;
			float mask = smoothstep(-0.02,0.03,age_at_p)*(1.0-smoothstep(0.01,0.72,age_at_p));
			wake = mask * sin(44.0*age_at_p);
			inlet = (1.0-smoothstep(0.0,0.28,d))*min(4.0*waves,1.0)*(1.0-smoothstep(.98,1.36,waves));
		}
	}
	float a = p.x*17.0 + p.y*9.0 + rolling*4.0 + age*3.0;
	float b = p.y*29.0 - p.x*5.0 + small*2.1 + age*6.0;
	vec2 grad = vec2(cos(a)*0.78-cos(b)*0.34,cos(a)*0.31+cos(b)*0.57);
	grad *= basin ? .032 : 0.073;
	if (basin) { grad += (p-ring_source) / max(d,0.001) * wake * 0.16; }
	NORMAL = normalize(NORMAL - view_x * grad.x - view_z * grad.y);
	if (dot(NORMAL,VIEW)<0.0) { NORMAL = -NORMAL; }
	float rim = pow(1.0-abs(clamp(dot(NORMAL,VIEW), -1.0, 1.0)),3.0);

	// A deep jade heart, honey-coloured shallows and two scales of soft,
	// moving reflections. Keep the colour with the water on mobile too.
	float reed = grain_noise(p*vec2(5.7,1.3) + 1.55*grad + rolling*0.45);
	float sky = smoothstep(0.23,0.83,0.46*reed + 0.36*rolling + 0.18*small);
	vec3 deep = mix(vec3(0.012,0.101,0.116),vec3(0.046,0.284,0.255),sky);
	vec3 milk = mix(vec3(0.067,0.272,0.203),vec3(0.37,0.427,0.177),0.5*small+0.5*reed);
	vec3 water = mix(deep, milk, edge * (0.51+0.23*small));
	if (season == 2) { water *= vec3(1.12,0.98,0.89); }
	if (season == 3) { water *= vec3(0.82,0.93,1.08); }
	water = mix(water,vec3(.27,.39,.40),rim*.33+.09*sky);
	water = mix(water,vec3(0.018,0.069,0.056),smoothstep(.69,.98,edge)*.66);
	float spark = smoothstep(0.85,1.01,0.54*sin(b)*cos(a)+small*.57);
	float gleam = clamp(.52*max(0.0,wake)+spark*.63+.86*crest + inlet*.47,0.0,0.96);

	vec2 arm = vec2(cos(skiff.z),-sin(skiff.z));
	vec2 at = p - skiff.xy;
	float inside_x = abs(dot(at,arm));
	float inside_z = abs(dot(at,vec2(-arm.y,arm.x)));
	// Use the full moving paper hull at the bend and the pool seam.
	if (dot(at,at) < 0.126 && in_paper(skiff_local * vec4(local_p,1.0))) { discard; }
	float under = 1.0-smoothstep(.45,1.1,length(vec2(inside_x*4.5,inside_z*3.0)));
	if (basin) {
		under = max(under, 1.0-smoothstep(.67,1.32,length((p-pier)*vec2(4.1,3.9))));
	}
	water = mix(water,vec3(0.44,0.74,0.65),gleam);
	ALBEDO = mix(in_canopy(water,world_p),water,.42)*(1.0-.72*under);
	EMISSION = (vec3(0.004,0.026,0.032) + vec3(.45,.66,.61)*gleam*.31)*(1.0-.89*under);
	ROUGHNESS = 0.76;
	SPECULAR = 0.0;
}
