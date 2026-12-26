// Coordinates are centimetres in the landing frame, even on instanced clumps.
uniform vec3 foot = vec3(-990.0);
float hash2(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(.1031,.1030,.0973));
	p3 += dot(p3, p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
float tuft(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash2(cell),hash2(cell+vec2(1,0)),f.x),
		mix(hash2(cell+vec2(0,1)),hash2(cell+vec2(1)),f.x),f.y);
}
float break_light(vec3 p, float time) {
	vec2 ray = p.xz + p.y * vec2(.49,-.65);
	float haze = tuft(ray*.047 + vec2(.027,.018)*time);
	float tips = tuft(ray*.148 + .052*sin(time*.86+ray*.15));
	float lace = .62*haze + .38*tips;
	return smoothstep(.342,.59,lace);
}
vec3 underwood(vec3 c, float sun) {
	return c * mix(vec3(.39,.56,.78),vec3(1.16,1.04,.89),sun);
}
