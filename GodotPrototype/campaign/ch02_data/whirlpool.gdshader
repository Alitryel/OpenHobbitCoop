shader_type spatial;
render_mode cull_disabled;

// The third RM_WHIRLPOOL sheet contains the complete funnel. UV.x follows
// a turn and UV.y its drop. Both original gloss copies carry constant 68/255
// opacity; blend their detail and the native foam without drawing three shells.
uniform sampler2D churn : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D gloss : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D bank_reflection : source_color, repeat_disable, filter_linear_mipmap;
varying vec2 from_drain;

void vertex() {
	from_drain = VERTEX.xz - vec2(19.7624, -312.46);
}

void fragment() {
	float r = length(from_drain);
	float throat = 1.0 - smoothstep(0.55, 14.0, r);
	float angle = atan(from_drain.y, from_drain.x);
	// Two constant angular rates keep the current stable at long runtimes.
	float spin = angle - 0.057 * TIME - r * 0.045;
	float inner_spin = angle - 0.20 * TIME - r * 0.10;
	vec2 field = vec2(cos(spin),sin(spin)) * (r * 0.16) + 0.17 * sin(r * 0.48 - TIME * 0.42);
	vec4 foam = texture(churn, field);
	vec2 inner = vec2(cos(inner_spin),sin(inner_spin)) * (r * 0.29);
	vec4 fine = texture(churn,inner + vec2(0.06 * TIME,-0.03 * TIME));
	vec4 sheen = texture(gloss, UV + vec2(-TIME * 0.033,TIME * 0.012));
	float breaking = smoothstep(0.18,0.74,mix(foam.a,fine.a,0.22+0.36*throat));
	float curl = 0.5 + 0.5 * sin(3.0 * angle - r * 0.87 - TIME * 0.92 + 3.5 * foam.a);
	float froth = breaking * (0.21 + 0.40 * curl + 0.24 * throat);
	vec3 reflected_ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, normalize(NORMAL)), 0.0)).xyz;
	vec2 lookup = 0.5 + 0.49 * reflected_ray.xz / sqrt(max(1.0 + reflected_ray.y, 0.012));
	vec3 reflected = textureLod(bank_reflection, clamp(lookup, vec2(0.005), vec2(0.995)), 3.0).rgb;
	vec3 body = mix(vec3(0.087,0.185,0.175), vec3(0.05,0.105,0.112), throat);
	body += 0.15 * sheen.rgb * sheen.a;
	ALBEDO = mix(body, vec3(0.56, 0.66, 0.64), froth);
	EMISSION = reflected * 0.14 + froth * vec3(0.075,0.093,0.089);
	ROUGHNESS = 0.35 + 0.22 * breaking;
	SPECULAR = 0.26;
}

