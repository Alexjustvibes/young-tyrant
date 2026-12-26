shader_type spatial;
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
// Leaves, and the flat pictures that stand in for whole plants far away.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind_strength = 0.38;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float glow : hint_range(0.0, 1.0) = 0.5;     // sun through the leaf
uniform float shade = 1.0;                            // the pictures have no shadows of their own
instance uniform float edge = 0.0;                    // metres from the eye where the full model hands over to its picture
instance uniform float side = 1.0;                    // 1: shown nearer than edge   -1: shown beyond it
varying float show;
varying float away;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	away = distance(eye, o);
	float k = smoothstep(edge * 0.93, edge, away);
	show = side > 0.0 ? 1.0 - k : k;
	float phase = o.x * 0.37 + o.z * 0.29;
	float gust = sin(TIME * (1.2 + wind_strength * 0.8) + phase) * 0.65 + sin(TIME * (2.9 + wind_strength * 1.6) + phase * 2.1 + VERTEX.y * 1.7 + VERTEX.x) * 0.35;
	float size = length(MODEL_MATRIX[1].xyz);
	float b = COLOR.a * COLOR.a * (gust * 0.7 + 0.35 * wind_strength) * (0.03 + 0.20 * wind_strength) * min(size, 1.4);
	VERTEX += vec3(wind_dir.x, -0.25, wind_dir.y) * b;
	if (show <= 0.0) VERTEX = o;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	// small pictures lose their thin leaves: give some back
	vec2 px = fwidth(UV) * vec2(textureSize(albedo_tex, 0));
	float a = t.a * (1.0 + 0.28 * clamp(log2(max(px.x, px.y)), 0.0, 4.0));
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (a < 0.42 || (side > 0.0 ? grain >= show : grain < 1.0 - show)) discard;
	if (!FRONT_FACING) NORMAL = -NORMAL;                // the normals are the crown's, not the card's
	vec3 col = t.rgb * COLOR.rgb * shade * mix(1.0, 0.78, wetness);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.68, 0.44, fres * 0.5), 0.24, wetness);
	SPECULAR = mix(0.28, 0.58, wetness);
	BACKLIGHT = col * vec3(1.18, 1.12, 0.42) * (glow * 1.42 + fres * 0.16);
}
