shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D pickup_star : source_color, filter_linear_mipmap;
varying float strength;
varying float phase;

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Original Courage5 GlowOnDist and GlowOffDist at the level's 0.017 scale.
	strength = 1.0 - smoothstep(17.0, 34.0, length(center));
	phase = dot(MODEL_MATRIX[3].xz, vec2(1.7, 0.9));
	POSITION = PROJECTION_MATRIX * vec4(center + vec3(VERTEX.xy, 0.18), 1.0);
}

void fragment() {
	vec2 offset = (UV - 0.5) * vec2(2.7, 1.72);
	float halo = exp(-7.0 * dot(offset, offset)) * (1.0 - smoothstep(0.65, 1.0, length(offset)));
	vec2 star_uv = (UV - vec2(0.47,0.32)) * 3.5 + 0.5;
	float star = 0.0;
	if (all(greaterThanEqual(star_uv,vec2(0.0))) && all(lessThanEqual(star_uv,vec2(1.0)))) {
		star = texture(pickup_star, star_uv).a * pow(max(0.0, cos(TIME * 3.1 + phase)), 8.0);
	}
	float intensity = max(halo, star);
	if (intensity < 0.001) { discard; }
	ALBEDO = (vec3(0.55, 0.009, 0.018) * halo + vec3(0.98, 0.58, 0.52) * star) / intensity;
	ALPHA = strength * intensity;
}
