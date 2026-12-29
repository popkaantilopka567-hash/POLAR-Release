shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Плоская PNG-картинка в мире: дерево, трава, дальний лес.
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float sway = 0.0;
uniform float pixels = 0.0;      // 0 - пиксели самой картинки, иначе крупнее
uniform sampler2D skin : source_color, filter_nearest_mipmap, repeat_enable;
uniform float near = 0.0;        // ближе к глазам не рисуется: листва не закрывает обзор
uniform float skin_on = 0.0;     // 1 - форма травы, а цвет из чужой текстуры
varying float hue;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	hue = 0.88 + 0.2 * fract(sin(dot(o.xz, vec2(12.9, 78.2))) * 4375.5);
	VERTEX.x += sin(TIME * 0.9 + o.x * 0.35 + o.z * 0.2) * sway * (1.0 - UV.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	if (length(VERTEX) < near) discard;
	vec2 uv = pixels > 0.0 ? (floor(UV * pixels) + 0.5) / pixels : UV;
	vec4 c = textureGrad(tex, uv, dFdx(UV), dFdy(UV));
	// вдалеке мип-уровни размывают альфу: компенсируем, чтобы картинка не таяла
	vec2 s = vec2(textureSize(tex, 0));
	float lod = max(0.0, 0.5 * log2(max(dot(dFdx(UV * s), dFdx(UV * s)), dot(dFdy(UV * s), dFdy(UV * s)))));
	float a = c.a * (1.0 + lod * 0.3);
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 col = c.rgb * tint;
	if (skin_on > 0.5) col = texture(skin, uv * 0.6 + hue).rgb;
	col = clamp((col * hue - 0.13) * 1.3 + 0.13, 0.0, 1.0);   // контраст
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
