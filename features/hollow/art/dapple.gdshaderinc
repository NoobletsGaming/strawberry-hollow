// Coherent across the turf, branches, small plants and the overhead clover.
// All the layers use the same local coordinate system in metres.
float seed2(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}

float broken(vec2 p){
	vec2 a=floor(p);
	vec2 t=fract(p);
	t=t*t*(3.-2.*t);
	return mix(mix(seed2(a),seed2(a+vec2(1.,0.)),t.x),
		       mix(seed2(a+vec2(0.,1.)),seed2(a+vec2(1.,1.)),t.x),t.y);
}

float pool(vec3 p){
	vec2 q=p.xz+p.y*vec2(.44,.61);
	float shadow=broken(q*3.7+vec2(.43,.72))*0.63+broken(q*11.4)*0.37;
	float s=length((q-vec2(.855,-.24))*vec2(1.,.44));
	float circle=1.-smoothstep(.048,1.35,s);
	float dapple=smoothstep(.48,.75,shadow+circle*.28);
	return clamp(dapple*.68+.36*circle,0.,1.);
}

float stain(vec3 p){
	return 1.-smoothstep(1.4,3.64,length((p.xz-vec2(.94,-.07))*vec2(.66,1.16)));
}

float plume(vec2 p,vec2 a,vec2 s){
	vec2 d=(p-a)/s;
	float q=max(0.,1.-dot(d,d));
	return q*q;
}

float twig_contact(vec2 p){
	vec2 a=vec2(.22,.70);
	vec2 b=vec2(1.49,-.17);
	float f=clamp(dot(p-a,b-a)/dot(b-a,b-a),0.,1.);
	float gap=length((p-a)-(b-a)*f);
	return 1.-smoothstep(.02,.16,gap);
}
