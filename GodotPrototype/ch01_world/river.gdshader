shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform sampler2D surface_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D bank_view : source_color, repeat_enable, filter_linear_mipmap;
uniform float water_time;
varying vec2 reach;

void vertex() {
	// The native river sections all share the level origin.
	reach = VERTEX.xz;
}

void fragment() {
	vec2 p = reach;
	float t = water_time;
	vec2 downstream = normalize(vec2(1.0, 0.17));
	vec2 across = vec2(-downstream.y, downstream.x);
	vec2 flow = vec2(dot(p, downstream), dot(p, across));
	// Crossing ripples break up long parallel highlights along the banks.
	float bend = sin(flow.y * 0.89 + flow.x * 0.22 - t * 0.51);
	float a = flow.x * 3.6 + flow.y * 1.15 + bend * 1.5 - t * 2.05;
	float b = flow.y * 3.1 - flow.x * 0.90 + sin(flow.x * 0.58 + t * 0.4) + t * 1.15;
	vec2 uv = flow * vec2(0.115, 0.27) - vec2(t * 0.035, 0.);
	float detail = texture(surface_detail, uv).r;
	vec2 fine = vec2(texture(surface_detail, uv + vec2(0.009, 0.)).r,
		texture(surface_detail, uv + vec2(0., 0.009)).r) - detail;
	vec2 slope = downstream * (0.032 * cos(a) + fine.x * 0.13) + across * (0.034 * cos(b) + fine.y * 0.12);
	// Water pushed off the paddles fans into the tailrace.
	vec2 from_wheel = p - vec2(-38.2, -128.5);
	float radius = max(length(from_wheel), 0.01);
	float churn = exp(-radius * 0.25);
	float ring = sin(radius * 7.5 - t * 4.3 + 0.9 * bend);
	slope += from_wheel / radius * ring * churn * 0.13;
	vec3 normal = normalize(mat3(VIEW_MATRIX) * vec3(-slope.x, 1.0, -slope.y));
	float fresnel = pow(1.0 - clamp(dot(normal, VIEW), 0., 1.), 2.9);
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 bed = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float path = max(0.0, (VERTEX.z - bed.z / bed.w) / max(VIEW.z, 0.10));
	float absorption = 1.0 - exp(-0.53 * path);
	float foam = churn * smoothstep(0.68, 1., ring * 0.53 + detail * 0.49);
	NORMAL = normal;
	ALBEDO = mix(vec3(0.126, 0.25, 0.202), vec3(0.062, 0.175, 0.163), absorption);
	ALBEDO = mix(ALBEDO, vec3(0.57, 0.65, 0.59), foam * 0.58);
	ROUGHNESS = 0.15 + 0.13 * detail + 0.12 * churn;
	// Box-project the view captured over the real wheel, in level space.
	// All eight adjacent chunks sample the same panorama and smooth fade.
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, normal), 0.)).xyz);
	vec3 surface = vec3(p.x, -35.10, p.y);
	vec3 safe_ray = mix(vec3(-1.), vec3(1.), step(vec3(0.), ray)) * max(abs(ray), vec3(0.001));
	vec3 face_dist = max((vec3(-65., -40., -153.) - surface) / safe_ray,
		(vec3(-7., -11., -109.) - surface) / safe_ray);
	float nearest = max(0., min(min(face_dist.x, face_dist.y), face_dist.z));
	vec3 bank_ray = normalize(surface + nearest * ray - vec3(-35.0, -34.85, -132.2));
	vec2 bank_uv = vec2(atan(bank_ray.z, bank_ray.x) / TAU + .5, .5 - asin(clamp(bank_ray.y,-1.,1.)) / PI);
	vec3 reflected = textureLod(bank_view,bank_uv,2.6 + detail).rgb;
	vec3 sky = mix(vec3(.20,.32,.30), vec3(.54,.64,.75), smoothstep(.02,.50,ray.y));
	float local_bank = 1. - smoothstep(17., 45., length((p-vec2(-35.,-132.2))*vec2(.83,1.35)));
	reflected = mix(sky,reflected,local_bank*.86);
	float amount = .15 + .50*fresnel;
	ALBEDO *= 1. - amount;
	EMISSION = reflected * amount;
	METALLIC = 0.;
	SPECULAR = 0.23;
	ALPHA = smoothstep(0., 0.18, path) * clamp(0.24 + 0.59 * absorption + 0.29 * fresnel, 0., 0.96);
}
