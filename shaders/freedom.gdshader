shader_type spatial;
render_mode unshaded, fog_disabled;
// Пол FREEDOM: камень и красные надписи. Видно только то, что освещает сам игрок или зажигалка.
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D signs : source_color, filter_nearest_mipmap, repeat_enable;
uniform float tile = 5.0;            // размер текстуры в метрах
uniform float sign_tile = 6.0;       // размер полотна с надписями
uniform float pixels = 205.0;
uniform vec3 me = vec3(0.0, -99.0, 0.0);
uniform float reach = 7.5;           // докуда достаёт свечение игрока
uniform vec3 lighter = vec3(0.0, 0.4, -302.0);
uniform float flame = 1.0;
varying vec3 p;
void vertex() {
	p = VERTEX;
}
float lit(vec3 from, float range) {
	float d = length(from - p);
	float a = max(1.0 - d / range, 0.0);
	return a * a;
}
vec3 crisp(sampler2D t, vec2 uv) {
	vec2 a = dFdx(uv) * pixels;
	vec2 b = dFdy(uv) * pixels;
	float lod = floor(log2(max(min(length(a), length(b)), 1.0)) + 0.5);
	float m = max(pixels / exp2(lod), 1.0);
	return textureLod(t, (floor(uv * m) + 0.5) / m, lod + log2(max(float(textureSize(t, 0).x) / pixels, 1.0))).rgb;
}
void fragment() {
	vec3 base = crisp(tex, p.xz / tile) * 3.0;
	vec2 s = p.xz / sign_tile + vec2(0.45, 0.0);
	s.x = floor(s.x) + fract(s.x) * 0.965;          // без светлой полосы у края картинки
	vec3 red = crisp(signs, s);
	float mine = lit(me, reach);
	float fire = lit(lighter, 9.0) * flame;
	vec3 light = vec3(0.75, 0.8, 1.0) * mine * 1.1 + vec3(1.0, 0.55, 0.2) * fire * 3.0;
	ALBEDO = (base + 0.01) * light + red * (mine * 4.0 + fire * 2.0);
}
