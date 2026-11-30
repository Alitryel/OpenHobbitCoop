shader_type spatial;
render_mode cull_disabled;
uniform sampler2D first_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D second_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D vertex_lights : source_color, repeat_disable, filter_nearest;
uniform int light_row = -1;
void vertex() {
	if (light_row >= 0) {
		COLOR.rgb = texelFetch(vertex_lights, ivec2(int(round(CUSTOM0.x)), light_row), 0).rgb;
	}
}
void fragment() {
	vec3 first = texture(first_texture, UV).rgb;
	vec3 second = texture(second_texture, UV2).rgb;
	ALBEDO = mix(first, second, COLOR.a) * COLOR.rgb;
	ROUGHNESS = 1.0;
}
