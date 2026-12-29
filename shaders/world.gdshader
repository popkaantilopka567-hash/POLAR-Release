shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Текстура накладывается по мировым координатам (или по коробке, если box = true).
uniform sampler2D tex : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform float tile = 2.0;
uniform vec2 stretch = vec2(1.0);   // больше 1 - текстура растянута вдоль этой оси
uniform vec3 tint : source_color = vec3(1.0);
uniform float emit = 0.0;
uniform float pixels = 102.0;       // сколько пикселей в одном повторе текстуры
uniform float wash = 0.0;           // выцветание к серо-зелёному
uniform vec2 grade = vec2(1.3, 1.0);   // контраст и насыщенность
uniform bool box = false;
varying vec3 p;
varying vec3 n;
void vertex() {
	if (box) { p = VERTEX; n = NORMAL; }
	else { p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n = normalize(mat3(MODEL_MATRIX) * NORMAL); }
}
void fragment() {
	vec3 a = abs(n);
	vec2 uv = a.y > a.x && a.y > a.z ? p.xz : (a.x > a.z ? vec2(p.z, -p.y) : vec2(p.x, -p.y));
	uv = uv / (tile * stretch) + (box ? 0.5 : 0.0);
	vec3 c = textureGrad(tex, (floor(uv * pixels) + 0.5) / pixels, dFdx(uv), dFdy(uv)).rgb * tint;
	c = mix(c, dot(c, vec3(0.35, 0.5, 0.15)) * vec3(0.92, 1.06, 0.8), wash);
	c = max(mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, grade.y), vec3(0.0));
	c = clamp((c - 0.13) * grade.x + 0.13, 0.0, 1.0);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * emit;
}
