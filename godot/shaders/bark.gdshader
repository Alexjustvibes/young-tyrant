shader_type spatial;
render_mode world_vertex_coords, diffuse_burley, specular_schlick_ggx;
// Trunks, roots, dead wood and stone. The picture's alpha is its height.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float relief = 0.03;
uniform float moss = 0.0;                              // on what faces up
uniform float wind_strength = 0.38;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
instance uniform float edge = 0.0;
instance uniform float side = 1.0;
varying float show;
varying float away;
varying vec3 up;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	away = distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, o);
	show = edge > 0.0 ? 1.0 - smoothstep(edge * 0.93, edge, away) : 1.0;
	float phase = o.x * 0.37 + o.z * 0.29;
	float gust = sin(TIME * (1.2 + wind_strength * 0.8) + phase) * 0.65 + sin(TIME * (2.9 + wind_strength * 1.6) + phase * 2.1 + VERTEX.y * 1.7 + VERTEX.x) * 0.35;
	float b = COLOR.a * COLOR.a * (gust * 0.7 + 0.35 * wind_strength) * (0.03 + 0.20 * wind_strength) * min(length(MODEL_MATRIX[1].xyz), 1.4);
	VERTEX += vec3(wind_dir.x, -0.25, wind_dir.y) * b;
	up = NORMAL;
	if (show <= 0.0) VERTEX = o;
}

void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (grain >= show) discard;
	vec4 t = texture(albedo_tex, UV);
	vec3 col = t.rgb * tint * COLOR.rgb;
	float m = moss * smoothstep(0.30, 0.85, normalize(up).y + (t.a - 0.5) * 0.7);
	col = mix(col, vec3(0.075, 0.125, 0.030) * (0.5 + t.a), m);
	float near = 1.0 - smoothstep(9.0, 22.0, length(VERTEX));
	if (near > 0.0) {                                   // the height, turned into slopes
		float h = t.a * relief * near;
		vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - g);
	}
	ALBEDO = col * mix(1.0, 0.58, wetness);
	ROUGHNESS = mix(0.90, 0.34, wetness);
	SPECULAR = mix(0.26, 0.52, wetness);
}
