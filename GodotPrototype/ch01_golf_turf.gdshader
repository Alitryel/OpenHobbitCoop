shader_type spatial;
render_mode cull_disabled;
uniform sampler2D sward : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	vec3 grass = texture(sward, UV).rgb;
	float lightness = dot(grass, vec3(0.26,0.61,0.13));
	vec3 blade = mix(vec3(lightness),grass,0.38);
	ALBEDO = clamp(blade*vec3(1.25,1.02,0.79) + vec3(0.055,0.057,0.027),vec3(0.0),vec3(1.0))*COLOR.rgb;
	ROUGHNESS = 0.97;
}
