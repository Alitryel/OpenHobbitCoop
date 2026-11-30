shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
uniform sampler2D star : source_color,filter_linear_mipmap;
uniform sampler2D flare : source_color,filter_linear_mipmap;
uniform sampler2D ring : source_color,filter_linear_mipmap;
uniform bool treasure = true;
uniform float strength = 1.;
varying float local_time;

void vertex() {
	vec3 center=MODELVIEW_MATRIX[3].xyz;
	local_time=TIME+dot(MODEL_MATRIX[3].xz,vec2(.14,.18));
	// Keep the opaque original item in front of the additive billboard.
	POSITION=PROJECTION_MATRIX*vec4(center+vec3(VERTEX.xy,-.16),1.);
}

vec2 turned(vec2 p,float angle) {
	float c=cos(angle),s=sin(angle);
	return vec2(c*p.x-s*p.y,s*p.x+c*p.y)+.5;
}

void fragment() {
	vec2 p=UV-.5;
	// QUESTITEMGLOW rotates its native flare and star over three seconds;
	// the third sprite's expanding 50-to-150-unit ring repeats every 20 frames.
	float u=fract(local_time/3.);
	float cycle=fract(1.5*local_time);
	float a=texture(star,turned(p,-3.14159*u)).r;
	float b=texture(flare,turned(p,6.28319*u)).r;
	float rim=texture(ring,p/(.5+cycle)+.5).r*max(0.,.6785-pow(abs(2.*cycle-1.),2.));
	float halo=exp(-35.*dot(p,p))*(1.-smoothstep(.36,.50,length(p)));
	// Cyan-white plume sampled on the original PC at the mill and the stick chest.
	vec3 glow=vec3(.13,.83,.94)*halo*.95+vec3(.24,.93,1.)*(a*1.35+b*.72)+vec3(.22,.82,.80)*rim*.24;
	vec3 core=vec3(1.,1.,.94)*exp(-280.*dot(p,p))*.80;
	ALBEDO=treasure ? glow+core : vec3(.73,1.,1.)*(b*.68+halo*.31);
	ALPHA=strength;
}
