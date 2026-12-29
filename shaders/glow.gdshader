shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled;
// Далёкое свечение над зажигалкой: видно через всю темноту, вблизи гаснет.
uniform vec3 color : source_color = vec3(1.0, 0.55, 0.22);
varying float k;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	k = smoothstep(25.0, 110.0, length(MODELVIEW_MATRIX[3].xyz));
}
void fragment() {
	vec2 q = floor(UV * 48.0) / 48.0 * 2.0 - 1.0;
	float g = max(1.0 - length(q), 0.0);
	ALBEDO = color * (g * g * 0.5 + pow(g, 5.0) * 2.0) * k * (0.92 + 0.08 * sin(TIME * 7.0));
}
