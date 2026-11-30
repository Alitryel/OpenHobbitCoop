shader_type spatial;
render_mode cull_disabled;

uniform sampler2D leaf_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 distances;
uniform float rate;
uniform float phase_count;
uniform float max_roll;
uniform float base_roll;
uniform float max_pitch;
uniform vec3 crown_center;
uniform vec3 crown_extent;
varying float canopy_fill;

void vertex() {
	vec2 offset = UV2;
	vec3 old_right = vec3(NORMAL.z, 0.0, -NORMAL.x);
	vec3 center = VERTEX - old_right * offset.x - vec3(0.0, offset.y, 0.0);
	vec3 world_center = (MODEL_MATRIX * vec4(center,1.0)).xyz;
	vec3 cam_delta = MAIN_CAM_INV_VIEW_MATRIX[3].xyz - world_center;
	float wake = 1.0 - smoothstep(distances.x, distances.y, length(cam_delta));
	vec3 to_eye = normalize(inverse(mat3(MODEL_MATRIX)) * cam_delta);
	vec3 right = normalize(vec3(to_eye.z,0.0,-to_eye.x) + vec3(0.00001,0.0,0.0));
	vec3 horizontal = vec3(-right.z,0.0,right.x);
	float pitch = clamp(asin(clamp(to_eye.y,-1.0,1.0)), -max_pitch, max_pitch);
	vec3 up = vec3(0.0,cos(pitch),0.0) - horizontal*sin(pitch);
	float group = mod(floor(abs(dot(center,vec3(11.13,21.91,14.35)))), max(phase_count,1.0));
	float roll = base_roll + max_roll*sin(TIME*rate*6.28318 + group*6.28318/max(phase_count,1.0))*wake;
	vec2 rolled = mat2(vec2(cos(roll),sin(roll)),vec2(-sin(roll),cos(roll)))*offset;
	VERTEX = center + right * rolled.x + up * rolled.y;
	vec3 radial = (center - crown_center) / max(crown_extent, vec3(0.1));
	NORMAL = normalize(vec3(radial.x, 0.67 + radial.y * 0.55, radial.z) + 0.13 * horizontal);
	canopy_fill = smoothstep(0.08, 1.0, length(radial * vec3(0.8, 0.55, 0.8)) + radial.y * 0.35);
}

void fragment() {
	vec4 leaf = texture(leaf_atlas, UV);
	ALBEDO = leaf.rgb * mix(vec3(0.70, 0.78, 0.73), vec3(1.05, 1.04, 0.98), canopy_fill);
	SPECULAR = 0.16;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.27;
	ROUGHNESS = 1.0;
}
