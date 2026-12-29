shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Запечённая тень: силуэт картинки, а без картинки - круглое пятно.
uniform sampler2D tex : filter_nearest, repeat_disable;
uniform bool blob = false;
uniform float dark = 0.68;
void fragment() {
	float a;
	if (blob) {
		vec2 q = (floor(UV * 16.0) + 0.5) / 16.0 - 0.5;
		a = 1.0 - smoothstep(0.22, 0.5, length(q));
	} else {
		a = step(0.4, texture(tex, UV).a);
	}
	ALBEDO = vec3(0.0);
	ALPHA = a * dark;
}
