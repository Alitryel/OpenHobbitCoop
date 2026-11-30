shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// Meridian draws these parallax meshes in its own sky pass. Keep the native
// silhouette, but put its fragments behind every piece of level geometry.
uniform sampler2D backdrop : source_color, repeat_enable, filter_linear_mipmap;
uniform bool transparent_layer = false;

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = CLIP_SPACE_FAR * POSITION.w;
}

void fragment() {
	vec4 texel = texture(backdrop, UV);
	ALBEDO = texel.rgb;
	ALPHA = transparent_layer ? texel.a : 1.0;
}

