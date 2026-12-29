shader_type spatial;
render_mode unshaded, world_vertex_coords, cull_disabled, shadows_disabled, fog_disabled;
// Глаза Wraith тоже не проходит сквозь стены: всё, что вышло за проход, прижимается к стене.
uniform sampler2D open_cells : filter_nearest, repeat_disable;   // белое - проход
uniform sampler2D tex : source_color, filter_nearest_mipmap;
uniform vec3 origin;
uniform float cell = 1.3;
uniform float top = 2.35;
uniform float margin = 0.08;
uniform vec2 center;               // где стоит само тело
bool is_open(vec2 c) {
	ivec2 i = ivec2(c);
	ivec2 s = textureSize(open_cells, 0);
	if (i.x < 0 || i.y < 0 || i.x >= s.x || i.y >= s.y) return false;
	return texelFetch(open_cells, i, 0).r > 0.5;
}
// границы прохода вдоль оси d от клетки c, не дальше двух клеток
vec2 span(vec2 c, vec2 d) {
	float hi = 0.5;
	float lo = -0.5;
	if (is_open(c + d)) { hi = 1.5; if (is_open(c + d * 2.0)) hi = 2.5; }
	if (is_open(c - d)) { lo = -1.5; if (is_open(c - d * 2.0)) lo = -2.5; }
	return (vec2(lo, hi) + dot(c, d)) * cell + vec2(margin, -margin);
}
void vertex() {
	vec3 w = VERTEX - origin;
	vec2 c = floor((center - origin.xz) / cell + 0.5);
	vec2 r = span(c, vec2(1.0, 0.0));
	w.x = clamp(w.x, r.x, r.y);
	c.x = floor(w.x / cell + 0.5);
	r = span(c, vec2(0.0, 1.0));
	w.z = clamp(w.z, r.x, r.y);
	w.y = clamp(w.y, 0.01, top);
	VERTEX = w + origin;
}
void fragment() {
	ALBEDO = texture(tex, UV).rgb * 0.8;
}
