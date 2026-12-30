shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform vec2 water = vec2(0.13,0.13);
uniform int season = 0;
varying vec3 world_pos;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment(){
	if (dot(NORMAL,VIEW)<0.0) { NORMAL = -NORMAL; }
	vec3 q = local_pos;
	vec2 uv = q.xz+q.y*vec2(-.63,.87);
	// Fade each scale before it becomes smaller than a screen pixel.
	float footprint = length(fwidth(uv));
	float coarse = 1.0-smoothstep(.025,.075,footprint);
	float medium = 1.0-smoothstep(.008,.029,footprint);
	float fine = 1.0-smoothstep(.002,.011,footprint);
	float broad = mix(.5,grain_noise(uv*9.0),coarse);
	float grain = mix(.5,grain_noise(uv*31.0+1.24*broad),medium);
	float dust = mix(.5,grain_noise(uv*89.0+1.2*grain),fine);
	float shine = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.5);
	float level = UV.x<0.0 ? (q.x<0.0 ? water.x : water.y) : UV.x;
	float line = q.y-level+0.006*(grain-.5);
	float wet = 1.0-smoothstep(.006,.049,line);
	float glint = (1.0-smoothstep(.001,.006+fwidth(line),abs(line-.003)))*
		smoothstep(.26,.77,.60*broad+.40*grain);
	vec3 c = COLOR.rgb;
	vec3 bump = vec3(0.0);
	if (UV.y<0.5) {
		// Soft, wandering bedding and occasional pale mineral grains.
		float band = sin(uv.y*74.0+6.0*broad+2.2*grain);
		float mineral = smoothstep(.68,.90,dust)*fine;
		float rind = 1.0-smoothstep(.013,.16+fwidth(band)*.12,abs(band-.16));
		c *= .59+.44*broad+.35*grain+.064*band*medium+.21*(dust-.5);
		c += vec3(.083,.062,.054)*rind*medium*smoothstep(.38,.72,grain);
		c *= vec3(1.13,1.04,.93);
		c = mix(c,c*vec3(1.22,1.14,1.01),mineral*.60);
		c = mix(c,c*vec3(.52,.64,.70),wet);
		c += vec3(.032,.022,.015)*shine;
		bump = vec3(grain-.5,(broad-.5)*.38,dust-.5)*(.16*medium+.067*fine);
		SPECULAR = .13+.27*wet;
		ROUGHNESS = .91-wet*.54;
	} else {
		// Broad cushions, with a quieter velvety nap rather than glitter.
		float leaf = smoothstep(.50,.88,grain*.64 + dust*.36);
		float seed = smoothstep(.41,.74,broad*.42 + grain*.58);
		c *= .46+.60*broad+.46*grain+.33*(dust-.5);
		c += vec3(.11,.079,.019)*leaf*seed;
		c *= mix(vec3(.84,.90,.72),vec3(1.19,1.06,.79),seed);
		if (UV.y>1.5) { c*=vec3(1.24,1.15,.88); }
		if (season==2) { c *= vec3(1.23,.86,.69); }
		if (season==3) { c = mix(c,vec3(.24,.32,.25),.36); }
		c += vec3(.083,.060,.013)*shine*(.69+.64*grain);
		bump = vec3(grain-.5,(broad-.5)*.30,dust-.5)*(.33*medium+.097*fine);
		BACKLIGHT = c*vec3(.16,.13,.055);
		ROUGHNESS = .94;
		SPECULAR = .045;
	}
	// The normal is in view space. Keep the small texture perturbation tangent.
	vec3 view_bump = (VIEW_MATRIX*vec4(bump,0.0)).xyz;
	NORMAL = normalize(NORMAL+view_bump-NORMAL*dot(NORMAL,view_bump));
	ALBEDO = mix(in_canopy(c,world_pos),c,.29);
	ALBEDO += vec3(.019,.025,.018)*glint;
}
