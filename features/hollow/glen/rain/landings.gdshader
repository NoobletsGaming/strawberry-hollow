shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://features/hollow/glen/land/field.gdshaderinc"

#include "res://features/hollow/glen/rain/soil.gdshaderinc"

uniform int season = 0;
uniform bool shaping = false;
uniform vec3 anchor = vec3(0.0);
uniform float growth = 1.0;
uniform float tide = 0.13;
varying vec2 shore_yz;
varying vec3 local_p;
varying vec3 world_p;
varying vec4 tint;
varying vec2 texcoord;
varying float kind;

void vertex() {
	// The sand travels with the bank as it rolls out. The wet line
	// follows the moving water, independent of the undeformed grain.
	local_p = VERTEX;
	if (shaping) { VERTEX = mix(anchor, VERTEX, growth); }
	shore_yz = VERTEX.yz;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR;
	texcoord = UV;
	kind = UV2.x;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 color = tint.rgb;
	float rough = 0.88;
	float sheen = 0.0;
	float bounce = 0.0;
	float pixel_size = length(fwidth(local_p));
	if (kind < 0.5) {
		// Bending highlights run the length of each curved willow slat.
		vec2 face = texcoord;
		if (kind > 0.13) {
			float theta = texcoord.x * 6.2831853;
			face = vec2(0.042 * cos(theta) + texcoord.x * 0.014, texcoord.y);
			face.x += 0.006 * sin(texcoord.y * 14.0 + theta * 3.0);
		}
		float warp = grain_noise(face * vec2(24.0, 4.0));
		float fibre = grain_noise(vec2(face.x * 87.0 + 0.93 * warp, face.y * 9.0));
		float fine = grain_noise(vec2(face.x * 138.0, face.y * 17.0) + warp);
		float detail = 1.0-smoothstep(.003,.010,length(fwidth(local_p)));
		float split = smoothstep(.51,.91,fibre)*smoothstep(.20,.69,fine);
		color *= 0.78 + 0.62 * fibre + 0.18 * (fine-.48)*detail + .17*warp-.34*split;
		if (kind>0.13) {
			float dry = smoothstep(.065,.13,abs(local_p.z - .03));
			float wet = 1.-smoothstep(-.008,.023,local_p.y+0.009*(warp-.5));
			color *= vec3(1.09,.99,.87)*(1.0-.26*wet)*(.96+.08*dry);
			rough -= wet*.21;
		}
	} else if (kind < 1.5) {
		vec2 whorl = texcoord * vec2(1.0, 1.16);
		float r = length(whorl);
		float grain = grain_noise(texcoord * 71.0);
		float ring = cos(r * 396.0 + grain * 1.9 + dot(whorl,vec2(22.,-13.)));
		float aa = 1.0-smoothstep(.003,.013,fwidth(r));
		float split = smoothstep(.013,.042,r)*(1.-smoothstep(.0003,.0018+fwidth(r),abs(whorl.x+.47*whorl.y+.002*grain)));
		color *= (1.01 + .18*ring*aa + .13*grain - .28*split*aa) * vec3(1.27,1.08,.78);
	} else if (kind < 2.5) {
		// Rooted little cushions, with yellower tips on the sunny side.
		// Grain stays attached throughout growth, including the steep
		// edge facing the helpers. Let the green tips gather in clumps.
		float tuft = soil_noise(local_p*16.0);
		float clump = soil_noise(local_p*42.0+vec3(.54,-.26,.34)*tuft);
		float tips = soil_noise(local_p*133.+vec3(.15,.67,-.59)*clump);
		float aa = 1.-smoothstep(.002,.011,pixel_size);
		float nap = smoothstep(.44,.9,tips)*aa;
		color *= .69+.48*tuft+.29*clump+.25*(tips-.51)*aa;
		color *= mix(vec3(.86,.92,.98),vec3(1.31,1.18,.87),clump*.63+nap*.37);
		bounce = .012+.056*nap;
		if (shaping) {
			sheen = smoothstep(-6.93,-6.53,shore_yz.y) *
				(1.-smoothstep(-.006,.083,shore_yz.x-tide+.048*(clump-.55)));
		}
		if (kind>2.12 && shaping) {
			// The same wandering centre as the original wet trace. Keep
			// the middle damp, shading out across several small leaflets.
			float t = texcoord.y;
			float core = .045*sin(9.*t)+.04*(tuft-.5);
			float width = .045+.059*sin(3.14159*t);
			float wick = (1.-smoothstep(width*.13,width+.05,abs(texcoord.x-core)+.024*(clump-.5)))
				*smoothstep(.04,.15,t)*(1.-smoothstep(.84,.96,t));
			float film = .57+.13*sin(local_p.z*19.+TIME*1.2+local_p.x*8.);
			sheen = max(sheen,wick*film);
			color = mix(color,color*vec3(.78,1.01,.91),wick);
			rough -= .095*wick;
		}
	} else if (kind < 3.5) {
		// The thread twists along each tie, including the stretched ties.
		float twist = sin(texcoord.x * 25.1327 + texcoord.y * 178.0);
		color *= 1.02 + 0.16 * twist;
		rough = 0.78;
	} else if (kind < 4.5) {
		// Folded sand. The pale grit breaks up in clusters rather than
		// marching across the mound in straight lines.
		vec2 bank = local_p.xz + local_p.y*vec2(.31, .58);
		float fold = grain_noise(bank * vec2(11.,15.));
		float curl = grain_noise(bank * 32.0 + vec2(1.3,-1.1)*fold);
		vec2 grit = (local_p.xz + local_p.y*vec2(-.43,.74))*116. + curl;
		float aa = 1.-smoothstep(.0015,.010,pixel_size);
		float grains = grain_noise(grit);
		float mica = smoothstep(.65,.89,grains)*aa;
		float clay = (1.-smoothstep(.10,.36,grains))*aa;
		color *= .77+.32*fold+.24*curl+.25*aa*(grains-.5);
		color *= vec3(1.12,1.05,.96) + vec3(.55,.58,.68)*mica - .22*clay;
		sheen = smoothstep(-6.89,-6.55,shore_yz.y) *
			(1.-smoothstep(-.009,.059,shore_yz.x-tide+.052*(curl-.5)));
		bounce = .027+.051*mica;
	}
	color *= mix(vec3(1.),vec3(.69,.72,.81),sheen);
	rough -= .29*sheen;
	vec3 season_tint = vec3(1.0);
	if (season == 1) { season_tint = vec3(1.05, 0.99, 0.86); }
	if (season == 2) { season_tint = vec3(1.15, 0.87, 0.68); }
	if (season == 3) { season_tint = vec3(0.81, 0.90, 0.92); }
	float lift = float(kind < 1.5 || abs(kind-3.0)<.05);
	ALBEDO = mix(in_canopy(color * season_tint, world_p),color*season_tint,.24*lift);
	EMISSION = color*vec3(.029,.021,.010)*lift + color*vec3(1.,.87,.57)*bounce;
	ROUGHNESS = rough;
	SPECULAR = 0.18+.21*sheen;
}
