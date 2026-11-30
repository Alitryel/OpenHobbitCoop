shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float strength = 0.31;
void fragment() {
	vec2 offset = (UV - 0.5) * 2.0;
	float squared_distance = dot(offset, offset);
	// A tight core between the feet meets a softer penumbra at the edges.
	float penumbra = pow(max(0.0, 1.0 - squared_distance), 2.4);
	ALBEDO = vec3(0.052, 0.040, 0.027);
	ALPHA = strength * penumbra;
}
