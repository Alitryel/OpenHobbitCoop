shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D diffuse_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D gloss_mask : repeat_enable, filter_linear_mipmap;
uniform sampler2D environment_map : source_color, repeat_disable, filter_linear_mipmap;

void fragment() {
	ALBEDO = texture(diffuse_map, UV).rgb;
	vec3 reflected = reflect(-normalize(VIEW), normalize(NORMAL));
	vec2 sphere_uv = vec2(0.5) + vec2(reflected.x, -reflected.y)
		/ sqrt(max(8.0 * (1.0 + reflected.z), 0.0001));
	vec4 highlight = texture(environment_map, sphere_uv);
	EMISSION = highlight.rgb * highlight.a * texture(gloss_mask, UV).r;
	ROUGHNESS = 1.0;
}
