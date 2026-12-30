shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec3 p0;
uniform vec3 p1;
uniform vec3 p2;
uniform vec3 p3;
uniform vec3 p4;
uniform vec3 p5;
uniform vec3 p6;
uniform vec3 p7;
uniform vec3 p8;
uniform vec3 p9;
uniform int segments = 1;
uniform float opening = 0.0;
varying vec3 world_p;
varying vec2 fibre_uv;

void vertex() {
	// The unbent mesh stores lateral and vertical offsets in XY and its
	// longitudinal parameter in Z. Use the same cubics as standing().
	float raw = clamp(VERTEX.z, 0.0, 1.0);
	float u = min(raw, opening);
	float scaled = u * float(segments);
	int part = min(int(floor(scaled)), segments - 1);
	float t = scaled - float(part);
	vec3 a = p0;
	vec3 b = p1;
	vec3 c = p2;
	vec3 d = p3;
	if (part == 1) {
		a = p3; b = p4; c = p5; d = p6;
	} else if (part == 2) {
		a = p6; b = p7; c = p8; d = p9;
	}
	float s = 1.0 - t;
	vec3 centre = s*s*s*a + 3.0*s*s*t*b + 3.0*s*t*t*c + t*t*t*d;
	vec3 deriv = 3.0*s*s*(b-a) + 6.0*s*t*(c-b) + 3.0*t*t*(d-c);
	float speed = max(length(deriv) * float(segments), 0.02);
	vec3 along = normalize(deriv + vec3(0.000001, 0.0, 0.0));
	vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), along));
	vec3 up = cross(along, across);
	float tip = smoothstep(0.0, 0.045, max(opening - raw, 0.0));
	VERTEX = centre + (across * VERTEX.x + up * VERTEX.y) * tip;
	vec3 n = vec3(NORMAL.xy, NORMAL.z / speed);
	NORMAL = normalize(across*n.x + up*n.y + along*n.z);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	fibre_uv = UV;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float line = 0.5 + 0.5 * sin(fibre_uv.x * 37.6991 + 1.3 * sin(fibre_uv.y * 31.0));
	float detail = 1.0 - smoothstep(0.035, 0.17, length(fwidth(fibre_uv)));
	vec3 straw = COLOR.rgb * (0.96 + 0.07 * line * detail);
	ALBEDO = in_canopy(straw, world_p);
	BACKLIGHT = ALBEDO * vec3(0.85, 0.76, 0.53) * 0.08;
	ROUGHNESS = 0.71;
	SPECULAR = 0.25;
}
