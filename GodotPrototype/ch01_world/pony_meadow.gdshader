shader_type spatial;
render_mode specular_disabled;
uniform sampler2D turf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	vec2 at = UV;
	vec3 grass = texture(turf, at*.31).rgb;
	vec3 earth = texture(soil, at*.33).rgb;
	float patch = texture(turf, at*.067+vec2(.18,.47)).g;
	float wheel = smoothstep(.07, .91, COLOR.r + (patch-.32)*.44);
	grass *= mix(vec3(.74,.82,.66), vec3(.99,.99,.84), COLOR.g);
	ALBEDO = mix(grass, earth*vec3(.85,.72,.57), wheel*.91);
	ROUGHNESS = 1.;
}
