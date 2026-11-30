shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D vertex_colors : source_color, repeat_disable, filter_nearest;
uniform int placement;
varying vec4 native_color;
void vertex() {
	native_color = texelFetch(vertex_colors, ivec2(int(round(UV2.x)), placement), 0);
}
void fragment() {
	vec3 clifftop = texture(grass, UV).rgb;
	vec3 cliffside = texture(rock, UV).rgb;
	vec3 baked = mix(clifftop, cliffside, native_color.a) * native_color.rgb;
	// The vertex light already includes the sky bounced into the shaded cliff.
	// Retain part of that diffuse fill when the modern sun also casts a shadow.
	ALBEDO = baked * 0.86;
	EMISSION = baked * 0.27;
	ROUGHNESS = 0.97;
	SPECULAR = 0.15;
}
