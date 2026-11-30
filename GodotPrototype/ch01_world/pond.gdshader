shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D base_map : source_color, repeat_enable;
uniform sampler2D gloss_map : repeat_enable, filter_linear_mipmap;
uniform vec4 waves[4];
uniform bool join_river = false;
uniform sampler2D river_mask : repeat_disable, filter_linear;
uniform sampler2D bank_reflection : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 pond_origin;
uniform float pond_yaw;
uniform vec2 waterfall_mouth = vec2(1000.0);
uniform vec4 wakes[12];
uniform int wake_count = 0;
uniform float water_time = 0.0;
uniform float tile_size;
uniform float normal_strength;
uniform vec2 opacity;
uniform vec3 surface_tint = vec3(0.0);
varying vec2 surface_uv;
varying vec2 plane_position;

float wind_strength(vec2 at) {
	return mix(0.20, 0.76, 1.0 - smoothstep(1.2, 10.0, distance(at, waterfall_mouth)));
}

void vertex() {
	vec2 position = VERTEX.xz;
	float breeze = wind_strength(position);
	for (int i = 0; i < 4; i++) {
		vec4 wave = waves[i];
		vec2 axis = vec2(sin(wave.y), cos(wave.y));
		float phase = TAU * (dot(position, axis) / wave.z - water_time / wave.w);
		VERTEX.y += wave.x * sin(phase) * breeze;
	}
	for (int i = 0; i < wake_count; i++) {
		vec4 wake = wakes[i];
		float ridge = (length(position - wake.xy) - 0.20 - 1.14 * wake.z) / 0.18;
		VERTEX.y += wake.w * (1.0 - wake.z / 1.45) * exp(-ridge * ridge);
	}
	surface_uv = position / tile_size;
	plane_position = position;
}

void fragment() {
	// Re-evaluate the authored wave slopes per pixel; the PC simulation grid
	// alone is too coarse for a sky reflection close to the waterline.
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		vec4 wave = waves[i];
		vec2 axis = vec2(sin(wave.y), cos(wave.y));
		float phase = TAU * (dot(plane_position, axis) / wave.z - water_time / wave.w);
		slope += axis * wave.x * TAU / wave.z * cos(phase);
	}
	slope *= wind_strength(plane_position);
	for (int i = 0; i < wake_count; i++) {
		vec4 wake = wakes[i];
		vec2 delta = plane_position - wake.xy;
		float distance_to_source = max(length(delta), 0.001);
		float ridge = (distance_to_source - 0.20 - 1.14 * wake.z) / 0.18;
		slope += delta / distance_to_source * (-2.0 / 0.18) * ridge * exp(-ridge * ridge) * wake.w * (1.0 - wake.z / 1.45);
	}
	vec2 gloss_uv = surface_uv + vec2(0.0, TIME * 0.008);
	float gloss = texture(gloss_map, gloss_uv).r;
	vec2 step_uv = vec2(0.002, 0.0);
	slope += 0.059 * vec2(texture(gloss_map, gloss_uv + step_uv).r - gloss,
		texture(gloss_map, gloss_uv + step_uv.yx).r - gloss);
	vec3 normal = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(-slope.x * normal_strength, 1.0, -slope.y * normal_strength, 0.0)).xyz);
	float facing = clamp(abs(dot(VIEW, normal)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 2.6);
	vec3 base = texture(base_map, surface_uv).rgb;
	// The two original ponds are shallow. Attenuate the stony bed over
	// the submerged line of sight, leaving a fish close to the skin clear.
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 floor_view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float path = max(0.0, (VERTEX.z - floor_view.z / floor_view.w) / max(VIEW.z, 0.1));
	float immersed = 1.0 - exp(-path * 0.34);
	vec3 water_tint = surface_tint + vec3(0.105, 0.29, 0.245);
	NORMAL = normal;
	ALBEDO = water_tint * mix(vec3(0.74), base, 0.14) * (0.86 - immersed * 0.15);
	ROUGHNESS = mix(0.27, 0.37, gloss);
	METALLIC = 0.0;
	SPECULAR = 0.52;
	ALPHA = mix(opacity.x, opacity.y, max(fresnel, immersed)) * smoothstep(0.005, 0.11, path);
	if (join_river) {
		vec3 reflected = normalize((INV_VIEW_MATRIX*vec4(reflect(-VIEW,normal),0.)).xyz);
		vec2 horizon = vec2(atan(reflected.z,reflected.x)/TAU+.5,acos(clamp(reflected.y,-1.,1.))/PI);
		vec3 banks = textureLod(bank_reflection,horizon,2.1).rgb;
		float reflection = .24 + .61*fresnel;
		ALBEDO *= 1.-reflection;
		EMISSION = banks*reflection;
		ALPHA = (.24+.39*immersed+.30*fresnel)*smoothstep(.008,.18,path);
		float c=cos(pond_yaw), s=sin(pond_yaw);
		vec2 village = pond_origin + vec2(c*plane_position.x+s*plane_position.y,-s*plane_position.x+c*plane_position.y);
		vec2 mask_uv=(village + vec2(155.,157.))/vec2(96.,56.);
		float coverage=texture(river_mask,mask_uv).r;
		ALPHA *= 1.0 - smoothstep(.05,.92,coverage);
	}
}
