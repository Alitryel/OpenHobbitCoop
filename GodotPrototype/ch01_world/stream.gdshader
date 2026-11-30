shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D foam : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D edge : hint_default_white, repeat_disable, filter_linear_mipmap;
uniform vec2 scroll;
uniform float opacity = 1.0;

void fragment() {
	vec4 flowing = texture(foam, UV + scroll * TIME);
	ALBEDO = flowing.rgb;
	ALPHA = flowing.a * texture(edge, UV2).r * opacity;
}
