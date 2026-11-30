shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D star : source_color, filter_linear_mipmap;
varying float pulse;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float phase = dot(MODEL_MATRIX[3].xz, vec2(.77, 1.29));
	pulse = pow(max(0., cos(TIME * 2.7 + phase)), 5.);
	POSITION = PROJECTION_MATRIX * vec4(center + vec3(VERTEX.xy * (.57 + .43 * pulse), .04), 1.);
}

void fragment() {
	float glint = texture(star, UV).a;
	float center = exp(-125. * dot(UV-.5, UV-.5));
	ALBEDO = vec3(1., .84, .53);
	ALPHA = glint * (.13 + .78 * pulse) + .25 * center;
}
