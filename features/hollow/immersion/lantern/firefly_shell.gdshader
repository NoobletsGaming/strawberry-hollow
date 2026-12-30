shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Cool canopy reflection on the upper facets and a trace of the warm
// underside in the curled edge of each hard wing case.
uniform vec3 tint : source_color = vec3(1.0);
uniform bool eye = false;
varying float trailing;

void vertex() {
	trailing = smoothstep(0.068,0.156,VERTEX.z);
}

void fragment() {
	vec3 albedo = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), COLOR.rgb))*tint;
	vec3 n = normalize(NORMAL);
	vec3 look = normalize(VIEW);
	float rim = pow(1.0-clamp(dot(look,n),0.0,1.0),2.45);
	vec3 sky = normalize((INV_VIEW_MATRIX*vec4(reflect(-look,n),0.0)).xyz);
	float up = smoothstep(-0.12,0.92,sky.y);
	vec3 shine = vec3(0.039,0.055,0.078)*(rim+0.57*up);
	ALBEDO = albedo;
	ROUGHNESS = eye ? 0.21 : 0.47;
	SPECULAR = eye ? 0.56 : 0.36;
	EMISSION = albedo*vec3(0.18,0.17,0.21) + shine + vec3(0.12,0.051,0.008)*trailing*trailing;
	if (eye) {
		float spot = pow(max(dot(normalize(vec3(-0.39,0.46,0.80)),n),0.0),52.0);
		EMISSION = 0.7*shine + vec3(0.68,0.81,0.89)*spot;
	}
}
