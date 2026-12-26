shader_type spatial;
render_mode unshaded;
void fragment() {
	float edge = pow(1.0-max(0.,dot(NORMAL,VIEW)),2.);
	vec2 p = NORMAL.xy;
	vec3 color = mix(vec3(.32,.48,.14),vec3(.047,.16,.12),smoothstep(-.7,.4,p.y));
	color = mix(color,vec3(.54,.82,.9),smoothstep(.33,.84,p.y));
	color += vec3(.81,.94,.79)*edge;
	color += vec3(1.,.99,.79)*(1.-smoothstep(.084,.15,length(p-vec2(-.31,.41))));
	color += vec3(.85,.94,1.)*(1.-smoothstep(.026,.068,length(p-vec2(-.1,.52))));
	color += vec3(.62,.74,.27)*exp(-16.*length((p-vec2(.27,-.59))*vec2(.48,1.1)));
	ALBEDO = color;
	ALPHA = min(.97,.48+.5*edge+.45*smoothstep(.54,.94,color.g));
}
