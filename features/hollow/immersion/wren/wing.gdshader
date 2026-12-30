shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Flight amount, downstroke, stroke phase and side. At rest the shared
// folded geometry is unchanged. Each bird sets these on its own wing mesh.
instance uniform vec4 wing_pose = vec4(0.0);
varying vec2 vane;

// Very fine, short strokes grow out from the shoulder. Keep their
// coordinates on the folded wing so a downstroke opens the same marks.
float fibre(vec2 p) {
	vec3 a = fract(p.xyx*vec3(.1031,.11369,.13787));
	a += dot(a,a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}

float barbs(vec2 p) {
	vec2 uv = fract(p);
	vec2 cell = floor(p);
	vec2 t = uv*uv*(3.-2.*uv);
	float a = mix(fibre(cell),fibre(cell+vec2(1.,0.)),t.x);
	float b = mix(fibre(cell+vec2(0.,1.)),fibre(cell+vec2(1.)),t.x);
	return mix(a,b,t.y)-.5;
}

float smooth_slope(float a, float b, float x) {
	float t = clamp((x-a)/(b-a), 0.0, 1.0);
	return 6.0*t*(1.0-t)/(b-a);
}

void vertex() {
	float flight = wing_pose.x;
	float down = wing_pose.y;
	float side = wing_pose.w;
	float z = VERTEX.z;
	float curve = VERTEX.y + .168*z + .061*z*z - .11*abs(VERTEX.x);
	vane = vec2(19.*z,137.*curve);
	float outer = smoothstep(0.02, 0.70, z);
	float tip = smoothstep(0.34, 0.80, z);
	float expansion = flight * outer * (0.23 + 1.15*down);
	float expansion_d = flight * smooth_slope(0.02, 0.70, z) * (0.23 + 1.15*down);
	float tip2 = tip*tip;
	float tip_d = 2.0*tip*smooth_slope(0.34, 0.80, z);
	float chord = VERTEX.y + 0.20*z - 0.015;
	// The tips trail the stroke, with a little sweep on the return.
	float lag = side * flight * (2.0*down-1.0) * 0.070;
	float sweep = flight * (0.016 + 0.025*(1.0-down));
	float drag = flight * (0.018 + 0.028*(1.0-down));
	VERTEX.x += tip2*lag;
	VERTEX.y += chord*expansion + tip2*sweep;
	VERTEX.z -= tip2*drag;

	// Inverse transpose of the deformation Jacobian keeps highlights on
	// the curved vanes rather than stretching their original normals.
	float dy_dz = 0.20*expansion + chord*expansion_d + tip_d*sweep;
	float ny = NORMAL.y / (1.0+expansion);
	NORMAL = normalize(vec3(NORMAL.x, ny,
		(NORMAL.z - tip_d*lag*NORMAL.x - dy_dz*ny)/(1.0-tip_d*drag)));
}

void fragment() {
	vec3 c = mix(COLOR.rgb/12.92, pow((COLOR.rgb+0.055)/1.055,vec3(2.4)),
		step(vec3(0.04045),COLOR.rgb));
	// Fuse the strokes before they become a flicker at walking distance.
	float footprint = max(length(dFdx(vane)),length(dFdy(vane)));
	float on_screen = 1.-smoothstep(.36,1.68,footprint);
	float grain = barbs(vane)*on_screen;
	float rim = 1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float glow = rim*rim;
	ALBEDO = c*(1.+.18*grain);
	BACKLIGHT = c*vec3(.28,.23,.15);
	EMISSION = c*vec3(.097,.075,.046)*glow;
	ROUGHNESS = .82+.06*grain;
	SPECULAR = .30;
}
