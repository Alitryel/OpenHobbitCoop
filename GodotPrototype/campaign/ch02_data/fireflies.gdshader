shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float flight_time;
varying float glow;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.283185;
	float tempo = 0.43 + INSTANCE_CUSTOM.y * 0.47;
	float t = flight_time * tempo + phase;
	vec3 drift = vec3(sin(t) * 0.48 + cos(t * 1.63) * 0.18,
		sin(t * 1.26 + phase) * 0.23, cos(t * 0.89) * 0.56);
	vec3 centre = (MODELVIEW_MATRIX * vec4(drift, 1.0)).xyz;
	float blink = 0.5 + 0.5 * sin(t * 2.21 + phase);
	glow = smoothstep(0.20, 0.87, blink);
	POSITION = PROJECTION_MATRIX * vec4(centre + vec3(VERTEX.xy, 0.0) * (0.72 + 0.28 * glow), 1.0);
}

void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.06, 0.26, radius);
	float halo = pow(max(1.0 - radius, 0.0), 3.0);
	ALBEDO = mix(vec3(0.59, 0.82, 0.17), vec3(1.0, 0.96, 0.60), core);
	ALPHA = (core + 0.38 * halo) * glow;
}

