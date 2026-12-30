shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 grain;
void vertex(){
	grain = VERTEX * 860.;
}

float fine(vec3 p){
	vec3 a = fract(p*vec3(.0877,.1551,.1342));
	a += dot(a,a.yzx+35.98);
	return fract((a.x+a.y)*a.z);
}

void fragment(){
	vec3 n = normalize(NORMAL);
	float edge = 1.-max(0.,dot(VIEW,n));
	float rim = 0.34*edge+0.66*edge*edge;
	float key = smoothstep(-.76,.85,dot(normalize(vec3(-.42,.7,.49)),n));
	float sky = clamp(.47+.53*n.y, .0, 1.);
	float nap = fine(floor(grain*vec3(1.,.42,1.)+2.*sin(grain*.09)));
	float crisp = 1.-smoothstep(0.85,4.,length(fwidth(grain)));
	vec3 velvet = COLOR.rgb * mix(vec3(.273,.248,.30),vec3(1.056,.96,.92),key);
	velvet += vec3(.139,.058,.021)*pow(sky,4.);
	velvet *= 1.+.32*(nap-.5)*crisp;
	ALBEDO = velvet+vec3(.90,.52,.19)*rim*(.119+sky*.58+crisp*(nap-.5)*.28);
}
