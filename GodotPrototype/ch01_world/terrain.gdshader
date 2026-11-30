shader_type spatial;
render_mode cull_disabled;

uniform sampler2D base_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blend_map : filter_linear, repeat_disable;

uniform bool mill_bank = false;
varying vec3 ground_position;

void vertex() {
	ground_position = VERTEX;
}

void fragment() {
	float blend_weight = texture(blend_map, UV2).r;
	vec3 base = texture(base_texture, UV).rgb;
	vec3 detail = texture(detail_texture, UV).rgb;
	vec3 ground = mix(base, detail, blend_weight);
	if (mill_bank) {
		// All pond-bed chunks share level coordinates, including the dry strip
		// at the lily pond's rim. Sample the bank sediment in metres so the
		// original enlarged blue cobbles do not show through the shallows.
		float main_level = -35.10;
		float level = mix(-20.48, main_level, smoothstep(31., 49., -ground_position.z));
		vec2 bed_uv = ground_position.xz * .48;
		vec3 silt = texture(detail_texture, bed_uv).rgb;
		vec3 rock = texture(base_texture, bed_uv * 1.64).rgb;
		float grain = clamp(dot(rock, vec3(.22,.56,.22)) * 3.3, 0., 1.);
		vec3 gravel = mix(vec3(.15,.15,.116), vec3(.38,.37,.28), grain);
		float dry = smoothstep(-.60, .48, ground_position.y-level);
		vec3 wet_bank = mix(gravel, silt*vec3(.64,.70,.64), .52);
		vec3 bank = mix(wet_bank, detail, dry);
		ground = mix(bank, detail, blend_weight);
		// Preserve the established mill-stream sediment where the two banks meet.
		float reach = smoothstep(-175.,-142.,ground_position.z)*(1.-smoothstep(-118.,-108.,ground_position.z));
		reach *= smoothstep(-108.,-91.,ground_position.x)*(1.-smoothstep(12.,32.,ground_position.x));
		float river_level = mix(-35.12,-35.31,clamp((ground_position.x+55.)/60.,0.,1.));
		float exposed = smoothstep(-.40,.76,ground_position.y-river_level);
		vec3 mineral = mix(vec3(.075,.101,.085),vec3(.29,.32,.25),clamp(dot(base,vec3(.22,.56,.22))*4.,0.,1.));
		vec3 river = mix(mineral,detail*vec3(.71,.76,.67),.16+.80*exposed);
		ground = mix(ground,mix(river,detail,blend_weight),reach);
		// The mill's bevelled shoreline uses metres for both tangled roots
		// and sand grain. The original UVs run vertically down this cut bank.
		float near_mill = smoothstep(-55.,-48.,ground_position.x)*(1.-smoothstep(-31.,-25.5,ground_position.x));
		near_mill *= smoothstep(-128.5,-126.5,ground_position.z)*(1.-smoothstep(-123.2,-121.3,ground_position.z));
		vec2 shore_uv = ground_position.xz*.46+vec2(ground_position.y*.16,0.);
		vec3 sediment = texture(detail_texture,shore_uv).rgb;
		vec3 grit = texture(base_texture,shore_uv*1.32).rgb;
		float damp = 1.-smoothstep(-35.37,-34.53,ground_position.y+.14*(grit.r-.5));
		vec3 soil = mix(sediment*vec3(.88,.89,.84),sediment*vec3(.44,.49,.39),damp);
		ground = mix(ground,mix(soil,grit*vec3(.82,.74,.63),.14+.18*damp),near_mill);
	}
	ALBEDO = ground * COLOR.rgb;
	// Recover small-scale relief from the two original diffuse maps. Derivatives
	// of the existing sample avoid another normal texture read or UV seam.
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 nx = cross(dy, NORMAL), ny = cross(NORMAL, dx);
	float det = dot(dx, nx);
	float height = dot(ground, vec3(0.27, 0.52, 0.21));
	vec3 relief = (dFdx(height) * nx + dFdy(height) * ny) * sign(det) / max(abs(det), 0.000001);
	float close = 1.0 - smoothstep(6.0, 28.0, -VERTEX.z);
	NORMAL = normalize(NORMAL - clamp(relief, vec3(-3.0), vec3(3.0)) * close * 0.092);
	ROUGHNESS = 0.94;
	SPECULAR = 0.18;
}
