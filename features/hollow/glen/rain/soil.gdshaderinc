// Isotropic, local-space value noise. Unlike a folded UV projection this
// retains the same scale on the face, shoulder and top of the earth skirt.
float soil_hash(vec3 p) {
	p = fract(p * vec3(.1031,.1030,.0973));
	p += vec3(dot(p,p.yxz+33.33));
	return fract((p.x+p.y)*p.z);
}

float soil_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	float a = mix(mix(soil_hash(i),soil_hash(i+vec3(1,0,0)),f.x),
		mix(soil_hash(i+vec3(0,1,0)),soil_hash(i+vec3(1,1,0)),f.x),f.y);
	float b = mix(mix(soil_hash(i+vec3(0,0,1)),soil_hash(i+vec3(1,0,1)),f.x),
		mix(soil_hash(i+vec3(0,1,1)),soil_hash(i+vec3(1,1,1)),f.x),f.y);
	return mix(a,b,f.z);
}
