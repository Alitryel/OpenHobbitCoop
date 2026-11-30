shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D first_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D second_texture : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

// The shipped D3D field is cooler than neutral Godot light. Preserve
// the local vertex-light variation beneath the level's nighttime balance.
uniform vec3 field_balance = vec3(0.77, 0.93, 1.45);
uniform sampler2D vertex_lights : repeat_disable, filter_nearest;
uniform int light_row = -1;
varying vec3 fixed_light;

void vertex() {
	fixed_light = COLOR.rgb;
	if (light_row >= 0) {
		fixed_light = texelFetch(vertex_lights, ivec2(int(round(CUSTOM0.x)), light_row), 0).rgb;
	}
}

void fragment() {
	vec3 base = texture(first_texture, UV).rgb;
	vec3 layer = texture(second_texture, UV2).rgb;
	ALBEDO = mix(base, layer, COLOR.a) * fixed_light * field_balance;
}
