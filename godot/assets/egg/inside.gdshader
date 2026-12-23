shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
// The egg from the inside: a membrane lit from behind, with its blood vessels, and daylight wherever it is broken.
// Pictures from blender/scripts/build_egg_textures.py: ahead is the middle, distance from it is 2 sin(angle / 2).
uniform sampler2D inside : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D breaks : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 holes[8];        // where light soaks in: direction, size
uniform int hole_count = 0;
uniform float open = 0.0;     // how far it has broken, 0 to 1
uniform float glow = 0.0;
varying vec3 dir;

void vertex() { dir = VERTEX; }

void fragment() {
	vec3 d = normalize(dir);
	vec2 q = vec2(d.z, d.y) / sqrt(max(.02, (1.0 + d.x) * .5));      // equal-area: ahead is +x
	vec2 uv = vec2(q.x, -q.y) / 3.46 + .5;
	vec4 v = texture(inside, uv);
	vec4 b = texture(breaks, uv);

	float soak = 0.0;
	for (int i = 0; i < hole_count; i++) soak += (.25 + 1.9 * holes[i].w) * smoothstep(0.0, .06, holes[i].w) * exp(-max(0.0, distance(d, holes[i].xyz) - holes[i].w) * 4.2);
	float far = smoothstep(.25, 1.25, length(q));
	float light = (glow * (1.0 - .72 * far) + soak * .42) * (.62 + .76 * v.b);
	vec3 amber = mix(vec3(.92, .235, .018), vec3(.62, .060, .012), clamp(far * .9 + (1.0 - v.b) * .35, 0.0, 1.0));
	amber = mix(amber, vec3(1.0, .42, .07), clamp(soak * .55, 0.0, .8));
	vec3 col = amber * light;
	col = mix(col, vec3(.50, .030, .014) * light, v.g * .50);        // out of focus, behind
	col = mix(col, vec3(.400, .0120, .0130) * light, v.r * .95);

	// light: everything within the broken shape whose turn has come
	float grown = smoothstep(0.0, .035, open - b.g);
	float gap = (b.r - .5) * .20 + (1.0 - grown) * .16;   // more than the deepest value the picture can hold
	float px = max(fwidth(q.x) + fwidth(q.y), .0012) * .6;
	float lit = 1.0 - smoothstep(-px, px, gap);
	float hole = (b.b - .5) * .20;
	float lip = (1.0 - smoothstep(.004, .011, hole)) * grown;        // the broken thickness of the shell
	col = mix(col, vec3(.80, .50, .24) * (.35 + light), lip * .85);
	col += vec3(1.0, .42, .09) * exp(-max(gap, 0.0) * 60.0) * grown * .09;
	ALBEDO = mix(col, vec3(1.0, .90, .70) * 1.3, lit);
}
