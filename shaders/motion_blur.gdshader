shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
// Motion Blur уровня FREEDOM: по глубине находит, где точка была в прошлом кадре, и размывает вдоль пути.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform mat4 now_vp;
uniform mat4 old_vp;
uniform float shutter = 1.0;      // во сколько раз след длиннее пути за кадр
uniform vec3 beast;               // сущность в мире и её сдвиг за кадр
uniform vec3 beast_step;
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
vec2 spot(mat4 m, vec3 w) {
	vec4 c = m * vec4(w, 1.0);
	return c.xy / max(c.w, 0.05) * 0.5;
}
void fragment() {
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, z) * 2.0 - 1.0, 1.0);
	v /= v.w;
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	vec3 b = w - beast;
	bool on_it = abs(b.x) < 5.3 && b.y > 0.15 && b.y < 7.6 && abs(b.z) < 4.6;
	vec3 was = on_it ? w - beast_step : w;
	vec2 go = (spot(now_vp, w) - spot(old_vp, was)) * shutter;
	go *= smoothstep(0.7, 1.3, -v.z);              // свои руки остаются чёткими
	go *= min(1.0, 0.09 / max(length(go), 0.0001));
	if (length(go * VIEWPORT_SIZE) < 0.6) discard;   // стоит - кадр остаётся нетронутым
	float jitter = fract(52.98 * fract(dot(floor(FRAGCOORD.xy), vec2(0.0671, 0.00584)))) - 0.5;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		sum += texture(screen, SCREEN_UV + go * ((float(i) + 0.5 + jitter) / 12.0 - 0.5)).rgb;
	}
	ALBEDO = sum / 12.0;
}
