shader_type canvas_item;
render_mode unshaded, blend_disabled;

// A cylindrical volume of late-spring cumulus. This expensive pass runs
// once in the scenery tool, never on a player's device. RGB holds opacity,
// depth-weighted direct light and the fine sunward edges of each billow.
float hash31(vec3 p) {
	p = fract(p * vec3(.137, .117, .0973));
	p += dot(p, p.zxy + 17.83);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	const vec3 x = vec3(1.,0.,0.);
	const vec3 y = vec3(0.,1.,0.);
	const vec3 z = vec3(0.,0.,1.);
	return mix(mix(mix(hash31(i),hash31(i+x),f.x),mix(hash31(i+y),hash31(i+y+x),f.x),f.y),
		mix(mix(hash31(i+z),hash31(i+z+x),f.x),mix(hash31(i+z+y),hash31(i+z+y+x),f.x),f.y),f.z);
}
float curl(vec3 p) {
	return .58*n3(p)+.26*n3(2.21*p+vec3(3.1,5.2,-2.))+.12*n3(4.85*p+9.8)+.04*n3(10.4*p+5.9);
}
float bulb(vec3 p, vec3 c, vec3 size) {
	vec3 q = (p-c)/size;
	return (1.-length(q))*min(size.y, size.z);
}
float puff(vec3 p, float id) {
	float flip = (id<.5) ? -1. : 1.;
	p.x *= flip;
	float f = bulb(p,vec3(.0,.24,.0),vec3(2.94,.37,.88));
	f=max(f,bulb(p,vec3(-1.48,.49,-.19),vec3(.93,.52,.76)));
	f=max(f,bulb(p,vec3(-.67,.72,.04),vec3(.93,.78,1.03)));
	f=max(f,bulb(p,vec3(.14,1.04+id*.38,.42),vec3(1.04,1.02+id*.35,1.02)));
	f=max(f,bulb(p,vec3(1.1,.77,-.05),vec3(.91,.83,.94)));
	f=max(f,bulb(p,vec3(.35,.58,-.6),vec3(.68,.62,.6)));
	f=max(f,bulb(p,vec3(1.93,.51,.1),vec3(.81,.62,.86)));
	f=max(f,bulb(p,vec3(-2.64,.23,.0),vec3(.75,.26,.57)));
	return f;
}
float mass(vec3 p, float id) {
	vec3 q = p + vec3(18.18*id,-32.54*id,5.4*id);
	vec3 wobble = vec3(n3(q*1.55),n3(q*1.6+7.6),n3(q*1.7+5.3))-.5;
	float f = puff(p+wobble*vec3(.58,.36,.52),id);
	if(f < -.44) { return -.65; }
	return f + .52*(curl(3.25*q)-.52) + .11*(n3(13.7*q)-.46);
}
vec3 trace(vec2 uv, float id, float jitter) {
	if (abs(uv.x)>3.86 || uv.y>3.02 || uv.y<-.42) {return vec3(0.);}
	float acc=0., light=0., edge=0.;
	const vec3 sun=vec3(-.72,.65,-.19);
	for(int k=0;k<54;k++){
		vec3 p = vec3(uv,-1.78+.067*(float(k)+jitter));
		float v = mass(p,id);
		if(v<-.08) {continue;}
		float a = smoothstep(-.07,.135,v)*.37*(1.-acc);
		float s = mass(p+sun*.167,id);
		float rim = clamp((v-s)*4.8,.0,1.);
		float block = puff(p+sun*.54,id);
		float direct = .50+.22*smoothstep(-.2,1.7,p.y)+.27*rim-.31*smoothstep(-.14,.34,block);
		light+=a*clamp(direct,0.,1.);
		edge+=a*rim*rim;
		acc+=a;
		if(acc>.997) {break;}
	}
	return vec3(acc,light,edge);
}
vec3 layer(vec2 xy, float seed, float count, float height, float scale, float jitter){
	float u=xy.x*count+seed;
	float idx=mod(floor(u),count);
	float id=hash31(vec3(idx,seed,17.84));
	float width=scale*mix(.64,1.18,hash31(vec3(4.,idx,seed)));
	vec2 coord = vec2((fract(u)-.5)*8.42, (xy.y-height-.068*id)/width);
	coord.x /= .89+id*.18;
	coord.y += .03*coord.x;
	// Blend each receding edge into clear air inside its own sector.
	// The two lookup directions next to a cylindrical seam agree.
	float lateral = 1.-smoothstep(2.49,3.75,abs(coord.x));
	float vertical = smoothstep(-.42,-.19,coord.y)*(1.-smoothstep(2.84,3.02,coord.y));
	return trace(coord,id,jitter)*lateral*vertical;
}
uniform float longitude;
void fragment() {
	float jitter=hash31(vec3(FRAGCOORD.xy,42.1));
	vec2 q=vec2(longitude + UV.x*.125,UV.y*1.15-.06);
	vec3 back=layer(q,.24,18.,.087,.046,jitter);
	vec3 upper=layer(q,.63,8.,.366,.102,jitter);
	vec3 front=layer(q,.86,13.,.174,.074,jitter);
	vec3 m=back*(1.-upper.x)+upper;
	m=m*(1.-front.x)+front;
	float alpha=clamp(m.x,0.,1.);
	COLOR=vec4(alpha,clamp(m.y/max(.025,m.x),0.,1.),clamp(m.z/max(.025,m.x),0.,1.),1.);
}
