shader_type spatial;
render_mode cull_disabled;

#include "res://features/hollow/bank/soil.gdshaderinc"

varying vec3 site;

void vertex() {
	site = VERTEX;
}

void fragment() {
	// Smoothly lose the fine nap once the surface is less than a pixel.
	vec2 p = site.xz + site.y * vec2(.27, .48);
	float width = max(length(dFdx(p)), length(dFdy(p)));
	float bed = bank_noise(p * 36.0);
	float seed = bank_noise(p * 119.0 + bed * 1.6);
	float silk = mix(.5, bank_noise(p * vec2(263., 386.) + seed * 1.4),
			1. - smoothstep(.0013, .008, width));
	float light = .24*bed + .44*seed + .32*silk;
	float soft = step(.05, COLOR.a);
	float tip = smoothstep(.58, 1., COLOR.a);
	float sheen = smoothstep(.53,.89,light) * soft;
	vec3 nap = mix(COLOR.rgb, vec3(.263,.29,.055), .46*sheen + .13*tip);
	vec3 stone = mix(COLOR.rgb, vec3(.328,.208,.121),seed*.29);
	ALBEDO = mix(stone,nap,soft)*(.69+.62*light);
	ROUGHNESS = mix(.83,.958,soft);
	SPECULAR = .09;
	EMISSION = soft * (vec3(.018,.019,.002)+vec3(.064,.045,.008)*(tip+sheen));
	BACKLIGHT = ALBEDO * (.12 + .55*tip) * soft;
}
