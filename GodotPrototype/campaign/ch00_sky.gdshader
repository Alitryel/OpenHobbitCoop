shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform int layer;
uniform sampler2D diffuse_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dome_cloud : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cloud_mask : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float uv_speed = 0.0;
varying float elevation;

void vertex() {
	// CH00 sets OffsetScale to zero. Only the eye direction affects the sky,
	// including the first frame after cuts that switch between gameplay cameras.
	vec3 view_direction = mat3(VIEW_MATRIX) * VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(view_direction, 1.0);
	POSITION.z = mix(CLIP_SPACE_FAR, 1.0, 0.000001) * POSITION.w;
	elevation = normalize(VERTEX).y;
}

void fragment() {
	vec3 fog_color = texture(dome_cloud, vec2(0.3,0.45)).rgb * 0.38;
	float visibility = smoothstep(-0.075, 0.19, elevation);
	vec4 paint = texture(diffuse_map, UV);
	vec3 color = fog_color;
	float opacity = 1.0;
	if (layer == 1) {
		// The dome's planar first UV looks up the painted background. The
		// cylindrical second UV drives the repeating clouds and their soft mask.
		vec2 moving = UV2 + vec2(0.0, TIME * uv_speed);
		vec3 clouds = texture(dome_cloud, moving).rgb;
		float coverage = texture(cloud_mask, UV2).r;
		color = mix(fog_color, mix(paint.rgb, clouds, coverage), visibility);
	} else if (layer == 2) {
		color = mix(fog_color, paint.rgb, visibility);
	} else if (layer == 3) {
		vec4 clouds = texture(diffuse_map, UV + vec2(0.0, TIME * uv_speed));
		color = clouds.rgb;
		opacity = clouds.a * texture(cloud_mask, UV).r * visibility;
	}
	// The authored cloud textures and the distant mountain carry the sky's colour.
	// The scene's blue depth fog is applied to geometry below this backdrop.
	ALBEDO = color * 0.62;
	ALPHA = opacity;
}
