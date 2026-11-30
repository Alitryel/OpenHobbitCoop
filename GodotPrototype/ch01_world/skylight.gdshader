shader_type sky;
uniform sampler2D original_skylight : source_color, filter_linear_mipmap, repeat_disable;

void sky() {
	vec3 direction = normalize(EYEDIR);
	// The PC texture is a mirror-ball view of the village's own sky.
	vec2 lookup = 0.5 + 0.487 * direction.xz / sqrt(1.0 + max(direction.y, 0.0));
	vec3 sky_color = texture(original_skylight, lookup).rgb;
	COLOR = mix(vec3(0.16, 0.18, 0.105), sky_color, smoothstep(-0.18, 0.03, direction.y));
}
