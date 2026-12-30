shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, shadows_disabled;

// The ordinary depth fog starts just past the bedroom door. Distant trees
// have their own layer of blue air, with the sun still catching their rims.
varying vec3 paint;
void vertex() {
	if (INSTANCE_CUSTOM.b>.5) {
		// The close sprays have full shape and colour of their own.
		float d=distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz);
		VERTEX*=smoothstep(14.,38.,d);
	}
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 sun = normalize(vec3(-.53,.78,.33));
	float direct = dot(n,sun)*.46 + .46;
	float spot = .5+.5*sin(2.53*p.x+1.28*p.z+cos(p.y*.34)) * cos(p.y*3.);
	float hue = INSTANCE_CUSTOM.r;
	float age = INSTANCE_CUSTOM.g;
	if(INSTANCE_CUSTOM.b>.5) {
		// The mass in shade is blue green. Only the small leaf fans
		// on top should catch the full yellow of the summer sun.
		direct += .085*COLOR.g-.042+.052*spot;
	}
	float heat = clamp(.39 * direct + .31 * COLOR.r + .21 * COLOR.g + .16 * spot - .098 * age, .0, 1.);
	vec3 shade = mix(vec3(.014,.055,.053), vec3(.023,.112,.147),age);
	vec3 green = mix(vec3(.039,.205,.096), vec3(.175,.341,.069),hue);
	vec3 leaf = mix(vec3(.49,.651,.057), vec3(.96,.74,.174), hue);
	paint = mix(shade,green,smoothstep(.165,.757,heat));
	paint = mix(paint,leaf,smoothstep(.655,1.05,heat));
	paint *= .74+.29*direct+.21*COLOR.b;
	paint *= mix(vec3(1.),vec3(1.04,1.05,.94),INSTANCE_CUSTOM.b);
	float air = smoothstep(30.,231.,distance(CAMERA_POSITION_WORLD,p));
	paint = mix(paint,vec3(.046,.175,.231),air*(.085+.41*age));
	paint += vec3(.015,.039,.05)*age;
	paint *= mix(.47,1.,smoothstep(.0,3.8,p.y));
}
void fragment() {
	ALBEDO=paint;
}
