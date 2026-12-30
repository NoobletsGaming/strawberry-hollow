shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, diffuse_burley;

// Grain follows each moulding, including the inside return of the sash.
varying vec3 at;
void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
float line(float x) {
	return fract(sin(x * 3.5319) * 453.483);
}
float rings(float x) {
	float s = floor(x);
	float d = fract(x);
	return mix(line(s),line(s+1.),d*d*(3.-2.*d));
}
void fragment() {
	if(!FRONT_FACING) NORMAL = -NORMAL;
	float along = UV.x;
	float across = UV.y;
	float wave = 0.56*sin(52.*across+14.*along)+0.29*sin(150.*across+26.*along);
	float strand = 134.*across+wave+0.33*sin(along*31.+4.*wave);
	float latewood = rings(strand);
	float fine = mix(0.5,rings(strand*2.76),1.-smoothstep(.06,.86,fwidth(strand)));
	float broad = rings(strand*.35+sin(8.*along+across*6.));
	float fibres = mix(.55,rings(strand*4.26+.43*sin(along*17.)),1.-smoothstep(.05,.5,fwidth(strand)));
	float tone = .425+.43*latewood+.177*fine+.146*broad+.18*fibres;
	float warm = .5+.5*sin(21.*at.z+17.*at.x+1.34*sin(11.*at.z+2.6*at.y));
	// The open sash picks up sunlight in the gap between two trees.
	// A warm band across the grain narrows beneath the far stile.
	float splashes = smoothstep(.24,.81,warm+.28*sin(8.*at.z-28.*at.x));
	float sill = 1.-smoothstep(3.765,3.8,at.y);
	float stripe = 1.-smoothstep(.534,.58,abs(at.z+2.+.42*(4.99-at.x)));
	float bevel = smoothstep(.012,.13,at.x-4.735);
	float sun = (.18+.82*splashes)*stripe;
	vec3 pigment = COLOR.rgb * vec3(1.055,.79,.503)*tone;
	pigment *= .77+.18*bevel+.32*sun*sill;
	pigment *= 1.-.135*smoothstep(.0,.4,abs(at.z+2.))*(1.-smoothstep(4.87,5.,at.x));
	ALBEDO=pigment;
	BACKLIGHT=pigment*.21;
	EMISSION=pigment*(.175+.062*smoothstep(-.4,.7,NORMAL.y)+.52*sun*sill);
	ROUGHNESS=.46+.18*fine;
	SPECULAR=.22;
}
