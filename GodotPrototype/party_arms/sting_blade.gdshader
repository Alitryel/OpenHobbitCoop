shader_type spatial;

uniform sampler2D original_paint : source_color, filter_linear_mipmap, repeat_enable;
uniform float threat : hint_range(0.0, 1.0) = 0.0;
uniform float blade_scale = 1.0;
varying float blade;

void vertex() {
	// The native mesh's guard sits at Y = 0.16. Keep the grip and pommel unlit.
	blade = smoothstep(0.16 * blade_scale, 0.31 * blade_scale, VERTEX.y);
}

void fragment() {
	vec3 paint = texture(original_paint, UV).rgb;
	float gleam = blade * threat;
	ALBEDO = mix(paint, paint * vec3(0.53, 0.9, 1.25), gleam);
	EMISSION = vec3(0.055, 0.39, 0.92) * gleam * (0.68 + 0.72 * paint.r);
	ROUGHNESS = 0.88;
}

