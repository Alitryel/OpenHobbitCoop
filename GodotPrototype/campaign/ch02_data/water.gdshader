shader_type spatial;
render_mode cull_disabled;

uniform sampler2D base_map : source_color, repeat_enable;
uniform sampler2D reflected_sky : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D gloss_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 waves[4];
uniform float tile_size;
uniform float normal_strength;
uniform vec2 opacity;
varying vec2 surface_meters;

void vertex() {
	surface_meters = VERTEX.xz;
	for (int i = 0; i < 4; i++) {
		vec4 wave = waves[i];
		vec2 axis = vec2(sin(wave.y), cos(wave.y));
		float phase = TAU * (dot(surface_meters, axis) / wave.z - TIME / wave.w);
		VERTEX.y += wave.x * sin(phase);
	}
}

void fragment() {
	vec2 uv = surface_meters / tile_size;
	float grain = texture(gloss_map, uv + vec2(0.01,0.004)*TIME).r;
	float cross_grain = texture(gloss_map, uv.yx*1.57 - vec2(0.009,0.004)*TIME).r;
	vec2 slope = vec2(0.);
	for (int i = 0; i < 4; i++) {
		vec4 wave = waves[i];
		vec2 axis = vec2(sin(wave.y), cos(wave.y));
		float phase = TAU * (dot(surface_meters, axis) / wave.z - TIME / wave.w);
		slope += axis * wave.x * TAU / wave.z * cos(phase + (grain-0.5)*1.6);
	}
	// Smooth the filtered reflection separately from the displaced surface.
	// A sharp mirrored environment on each 85 cm triangle forms long bands.
	slope = slope*(normal_strength*0.16) + (vec2(grain,cross_grain)-0.5)*0.095;
	vec3 normal = normalize(mat3(VIEW_MATRIX * MODEL_MATRIX) * vec3(-slope.x, 1.0, -slope.y));
	float fresnel = pow(1.0-clamp(dot(VIEW,normal),0.0,1.0),2.5);
	vec3 bounce = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,normal),0.0)).xyz;
	vec2 lookup = 0.5 + 0.49 * bounce.xz / sqrt(max(1.0 + bounce.y,0.012));
	vec3 reflected = textureLod(reflected_sky,clamp(lookup,vec2(0.005),vec2(0.995)),3.2).rgb;
	float depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV,depth)*2.0-1.0;
	#else
		vec3 ndc = vec3(SCREEN_UV*2.0-1.0,depth);
	#endif
	vec4 bed = INV_PROJECTION_MATRIX * vec4(ndc,1.0);
	float path = max(0.0,(VERTEX.z-bed.z/max(bed.w,0.00001))/max(VIEW.z,0.10));
	float deep = 1.0-exp(-0.64*path);
	float reflection = 0.22+0.37*fresnel;
	vec3 body = mix(vec3(0.16,0.29,0.255),vec3(0.085,0.19,0.19),deep);
	ALBEDO = body * texture(base_map,uv).rgb * (0.95+0.12*grain) * (1.0-reflection);
	EMISSION = reflected * reflection + body * (0.09+0.06*grain);
	NORMAL = normal;
	ROUGHNESS = 0.31+0.11*grain;
	SPECULAR = 0.22;
	ALPHA = smoothstep(0.0,0.13,path) * mix(opacity.x,opacity.y,max(fresnel,deep*0.88));
}

