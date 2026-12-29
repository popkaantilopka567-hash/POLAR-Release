shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
// Синее небо, пиксельные облака и солнце.
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 haze : source_color = vec3(0.7, 0.85, 0.95);
varying vec3 dir;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 7.0) * 0.27 + noise(p * 4.3 + 3.0) * 0.15 + noise(p * 8.7) * 0.08;
}
void vertex() { dir = VERTEX; }
void fragment() {
	vec3 d = normalize(dir);
	float up = max(d.y, 0.0);
	vec3 c = mix(haze, vec3(0.13, 0.36, 0.82), pow(smoothstep(0.0, 0.75, up), 0.65));
	// солнце: квадратный диск с ореолом
	vec3 s = normalize(sun_dir);
	vec3 sx = normalize(cross(vec3(0.0, 1.0, 0.0), s));
	vec3 sy = cross(s, sx);
	vec2 q = vec2(dot(d, sx), dot(d, sy));
	float front = step(0.0, dot(d, s));
	vec2 qp = (floor(q * 110.0) + 0.5) / 110.0;
	float r = length(qp);
	c += front * vec3(1.0, 0.85, 0.5) * 0.4 * exp(-r * 7.0);
	c = mix(c, vec3(1.0, 0.97, 0.78), front * step(r, 0.062));
	// облака на плоскости над головой
	if (d.y > 0.02) {
		vec2 uv = d.xz / (d.y + 0.18) * 1.5 + vec2(TIME * 0.006, TIME * 0.002);
		uv = (floor(uv * 34.0) + 0.5) / 34.0;
		float n = fbm(uv);
		float a = smoothstep(0.5, 0.62, n) * smoothstep(0.03, 0.22, d.y);
		a = floor(a * 4.0 + 0.5) / 4.0;
		float under = fbm(uv + vec2(0.12, 0.1));
		vec3 cloud = mix(vec3(0.72, 0.8, 0.9), vec3(1.0), smoothstep(0.66, 0.48, under));
		c = mix(c, cloud, a * 0.92);
	}
	ALBEDO = c;
}
