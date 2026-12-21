shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform float opacity : hint_range(0.0, 1.0) = 0.0;
uniform float base_size : hint_range(2.0, 48.0) = 16.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);

varying float v_fade;
varying float v_dist;
varying float v_spin;

vec3 srgb_to_linear(vec3 c) {
	c = clamp(c, 0.0, 1.0);
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = wp.x * 1.37 + wp.z * 1.91 + wp.y * 2.73;
	float cycle = fract(TIME * 0.22 + fract(phase * 0.15915));

	// Ethereal rising & swirling wisp motion
	VERTEX.y += cycle * 0.95;
	VERTEX.x += sin(TIME * 1.45 + phase) * 0.24 + wind_dir.x * cycle * 0.55;
	VERTEX.z += cos(TIME * 1.25 + phase * 1.31) * 0.24 + wind_dir.y * cycle * 0.55;

	vec4 mv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v_dist = length(mv.xyz);
	v_fade = sin(cycle * PI);
	v_spin = phase + TIME * 0.8;

	POINT_SIZE = clamp(base_size / max(v_dist * 0.11, 0.55), 4.0, 26.0);
}

void fragment() {
	vec2 p = POINT_COORD * 2.0 - 1.0;
	float r2 = dot(p, p);
	float r = sqrt(r2);

	// Soft wispy curl + luminous core
	float ang = atan(p.y, p.x);
	float curl = 0.82 + 0.18 * sin(ang * 2.0 + v_spin + r * 3.5);
	float core = exp(-r2 * 5.2);
	float halo = smoothstep(1.0, 0.0, r) * curl;

	float dist_fade = smoothstep(0.35, 1.4, v_dist) * (1.0 - smoothstep(85.0, 165.0, v_dist));
	vec3 col = srgb_to_linear(COLOR.rgb);

	// Boost core slightly over 1.0 HDR so Godot Glow adds a gentle dreamy bloom
	ALBEDO = col * (1.05 + core * 0.65);
	ALPHA = clamp((halo * 0.44 + core * 0.62) * opacity * (0.30 + 0.70 * v_fade) * dist_fade, 0.0, 0.95);
}
