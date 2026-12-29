shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled;
// Пламя зажигалки, всегда лицом к камере.
uniform float power = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = floor(UV * 28.0) / 28.0 * 2.0 - 1.0;
	float up = 1.0 - (q.y * 0.5 + 0.5);
	float sway = sin(TIME * 9.0 + up * 5.0) * 0.16 * up + sin(TIME * 23.0) * 0.05 * up;
	float w = 0.42 * sin(pow(clamp(up, 0.0, 1.0), 0.6) * 3.1416);
	float body = 1.0 - smoothstep(w * 0.75, w + 0.02, abs(q.x - sway));
	ALBEDO = mix(vec3(1.0, 0.85, 0.45), vec3(1.0, 0.3, 0.03), up) * body * power;
}
