shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform float night_mix : hint_range(0.0, 1.0) = 0.0;
uniform float mote_alpha : hint_range(0.0, 1.0) = 0.8;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform vec3 day_color : source_color = vec3(1.0, 0.93, 0.72);
uniform vec3 firefly_color : source_color = vec3(0.86, 1.0, 0.42);

varying float v_pulse;
varying float v_fade;

void vertex() {
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	float s1 = fract(sin(dot(inst_pos.xz, vec2(19.19, 73.37))) * 29183.1);
	float s2 = fract(sin(dot(inst_pos.xy, vec2(41.7, 11.3))) * 19381.7);

	vec3 p = inst_pos;
	p.x += sin(TIME * (0.35 + s1 * 0.3) + s2 * 6.283) * 1.1 + wind_dir.x * TIME * 0.22;
	p.z += cos(TIME * (0.31 + s2 * 0.3) + s1 * 6.283) * 1.1 + wind_dir.y * TIME * 0.22;
	p.y += sin(TIME * (0.6 + s1 * 0.45) + s2 * 6.283) * 0.45;

	vec3 box = vec3(28.0, 6.5, 28.0);
	vec3 rel = mod(p - CAMERA_POSITION_WORLD + box * 0.5, box) - box * 0.5;
	vec3 world_base = CAMERA_POSITION_WORLD + rel;

	// Camera-facing billboard using INV_VIEW_MATRIX axes
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;

	float sz = mix(0.65, 1.15, night_mix) * (0.65 + s1 * 0.75);
	vec3 world_v = world_base + (cam_right * VERTEX.x + cam_up * VERTEX.y) * sz;
	VERTEX = world_v - inst_pos;

	float dist = length(CAMERA_POSITION_WORLD - world_base);
	float hdist = length(rel.xz);
	v_fade = smoothstep(0.7, 2.4, dist) * (1.0 - smoothstep(9.0, 14.0, hdist));

	// Gentle sunlit drift shimmer by day, distinct slow firefly blink pulse at dusk/night
	float blink = pow(0.5 + 0.5 * sin(TIME * (1.4 + s2 * 1.6) + s1 * 18.0), 3.0);
	v_pulse = mix(0.45 + 0.35 * sin(TIME * 0.9 + s1 * 12.0), 0.15 + 0.85 * blink, night_mix);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r2 = dot(uv, uv);
	float glow = exp(-r2 * 4.2) * smoothstep(1.0, 0.0, sqrt(r2));

	vec3 col = mix(day_color, firefly_color, night_mix);
	// HDR boost at night so fireflies softly bloom through Godot's Glow pass
	float hdr = mix(1.05, 2.35, night_mix);
	ALBEDO = col * hdr;
	ALPHA = clamp(glow * v_pulse * v_fade * mote_alpha * mix(0.42, 0.95, night_mix), 0.0, 1.0);
}
