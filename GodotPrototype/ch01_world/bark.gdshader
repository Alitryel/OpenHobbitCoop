shader_type spatial;
render_mode cull_disabled;
uniform sampler2D bark : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D shade_masks : repeat_disable, filter_linear_mipmap;
uniform sampler2D grass_mask : repeat_disable, filter_linear;
varying vec2 root_uv;
void vertex() {
	root_uv = CUSTOM0.xy;
}
void fragment() {
	float grass = texture(grass_mask, root_uv).r;
	float shade = texture(shade_masks, UV2).r;
	vec3 wood = texture(bark, UV).rgb;
	vec3 moss = texture(turf, UV).rgb;
	ALBEDO = mix(wood, moss, grass) * mix(0.20, 1.12, shade);
	ROUGHNESS = 0.97;
	SPECULAR = 0.12;
}
