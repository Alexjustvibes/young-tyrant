shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
// The egg from the inside: a membrane lit from behind, with blood vessels at four depths in it, and daylight wherever
// it is broken. What the membrane holds seeps from the breaks: it wells up, runs down, and strings across the holes.
// Pictures from blender/scripts/build_egg_textures.py: ahead is the middle, distance from it is 2 sin(angle / 2).
uniform sampler2D inside : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D depths : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D goo : filter_linear_mipmap, repeat_disable;
uniform sampler2D breaks : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 holes[8];        // where light soaks in: direction, size
uniform int hole_count = 0;
uniform float open = 0.0;     // how far it has broken, 0 to 1
uniform float glow = 0.0;
uniform vec4 splash[12];      // strings that have dropped into it: where, how wide, how much
uniform vec3 ooze = vec3(-1.0);  // seconds since each push began
varying vec3 dir;

void vertex() { dir = VERTEX; }

float since(float push) { return push < 1.5 ? ooze.x : (push < 2.5 ? ooze.y : ooze.z); }

// how thick the goo stands at a place now, 0 to 1
float thick(vec2 uv) {
	vec4 g = texture(goo, uv);
	float age = since(floor(g.a * 4.0 + .5)) - g.g * 9.0;
	float cut = .58 * (1.0 - exp(-max(age, 0.0) * .8));              // what has just come is full; behind it the trail draws in
	float h = max(0.0, (g.r - cut) / (1.0 - cut)) * smoothstep(0.0, .30, age);
	return h;
}

void fragment() {
	vec3 d = normalize(dir);
	vec2 q = vec2(d.z, d.y) / sqrt(max(.02, (1.0 + d.x) * .5));      // equal-area: ahead is +x
	vec2 uv = vec2(q.x, -q.y) / 3.46 + .5;
	vec4 b = texture(breaks, uv);
	float e = 2.2 / 2048.0;
	float h = thick(uv);
	vec2 slope = vec2(thick(uv + vec2(e, 0.0)) - thick(uv - vec2(e, 0.0)), thick(uv + vec2(0.0, e)) - thick(uv - vec2(0.0, e)));
	for (int i = 0; i < 12; i++) {
		if (splash[i].w <= 0.0) continue;
		vec2 o = (q - splash[i].xy) / vec2(splash[i].z * 1.5, splash[i].z);        // each drop flattens out where it lands
		float swell = splash[i].w * .75 * exp(-dot(o, o));
		h = max(h, swell) + min(h, swell) * .5;
		slope += vec2(-o.x, o.y) * swell * e * 2.0 * 3.46 / splash[i].z;
	}
	vec3 gn = normalize(vec3(-slope * 2.6, 1.0));
	float wet = smoothstep(.02, .16, h);
	vec2 at = uv + gn.xy * .010 * wet;                               // it bends what lies behind it
	vec2 sway = .0011 * vec2(sin(TIME * .53), cos(TIME * .41));      // the deeper layers drift a little against the nearest
	vec4 v = texture(inside, at);
	float second = texture(inside, at + sway).g;
	vec4 deep = texture(depths, at + sway * 2.6);

	float soak = 0.0;
	for (int i = 0; i < hole_count; i++) soak += (.25 + 1.9 * holes[i].w) * smoothstep(0.0, .06, holes[i].w) * exp(-max(0.0, distance(d, holes[i].xyz) - holes[i].w) * 4.2);
	float far = smoothstep(.25, 1.25, length(q));
	float light = (glow * (1.0 - .72 * far) + soak * .42) * (.62 + .76 * v.b);
	vec3 amber = mix(vec3(.95, .270, .020), vec3(.60, .050, .011), clamp(far * .9 + (1.0 - v.b) * .35, 0.0, 1.0));
	amber = mix(amber, vec3(1.0, .42, .07), clamp(soak * .55, 0.0, .8));
	amber *= 1.0 + .30 * deep.b;
	vec3 col = amber * light;
	// from the back: shadows of far trees, great vessels out of focus, the second net, then the ones right in front of you
	col = mix(col, vec3(.52, .045, .012) * light, deep.g * .62);
	col = mix(col, vec3(.50, .030, .014) * light, deep.r * .58);
	col = mix(col, vec3(.46, .020, .014) * light, second * .74);
	col = mix(col, vec3(.385, .0105, .0125) * light, v.r * .95);

	// light: everything within the broken shape whose turn has come
	float grown = smoothstep(0.0, .035, open - b.g);
	float gap = (b.r - .5) * .20 + (1.0 - grown) * .16;   // more than the deepest value the picture can hold
	float px = max(fwidth(q.x) + fwidth(q.y), .0012) * .6;
	float lit = 1.0 - smoothstep(-px, px, gap);
	float hole = (b.b - .5) * .20;
	float lip = (1.0 - smoothstep(.004, .011, hole)) * grown;        // the broken thickness of the shell
	col = mix(col, vec3(.80, .50, .24) * (.35 + light), lip * .85);
	col += vec3(1.0, .42, .09) * exp(-max(gap, 0.0) * 60.0) * grown * .09;
	vec3 day = vec3(1.0, .90, .70) * 1.3;
	col = mix(col, day, lit);

	// the goo itself: clear as egg white, a little warm where it is deep, glinting towards the nearest hole
	vec2 to = vec2(0.0);
	for (int i = 0; i < hole_count; i++) {
		vec2 hq = vec2(holes[i].z, holes[i].y) / sqrt(max(.02, (1.0 + holes[i].x) * .5)) - q;
		to += hq * holes[i].w / (dot(hq, hq) + .03);
	}
	vec2 toward = vec2(to.x, -to.y) / (length(to) + .02);
	vec3 sun = normalize(vec3(toward * .9, .62));
	float steep = 1.0 - gn.z;
	vec3 body = col * mix(vec3(1.0), vec3(1.12, 1.0, .82), clamp(h * 1.1, 0.0, 1.0));      // over the membrane
	body += vec3(1.0, .62, .30) * (light * .50 + soak * .05) * h * (.35 + .9 * clamp(dot(gn.xy, -toward), 0.0, 1.0));   // light gathers on its far side
	vec3 string = day * mix(vec3(.99, .95, .86), vec3(.90, .72, .46), clamp(h * 1.05, 0.0, 1.0)) * (1.0 - .66 * smoothstep(.03, .5, steep));   // against the daylight
	body = mix(body, string, lit);
	float glint = pow(max(0.0, dot(gn, normalize(sun + vec3(0.0, 0.0, 1.0)))), 120.0);
	body *= 1.0 - .46 * smoothstep(.10, .55, steep) * (1.0 - lit);     // a darker outline, as on any clear drop
	body += vec3(1.0, .95, .84) * glint * (.35 + 1.0 * clamp(soak * 1.6 + light, 0.0, 1.0));
	ALBEDO = mix(col, body, wet);
}
