shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Красит только мех: морда, грудь и ладони остаются белыми.
uniform sampler2D tex : source_color, filter_nearest_mipmap;
uniform float glow = 0.0;        // слабое собственное свечение в темноте
uniform float pixels = 160.0;
uniform vec3 fur : source_color = vec3(0.5);
bool inside(vec2 u, vec4 r) { return u.x >= r.x && u.y >= r.y && u.x <= r.z && u.y <= r.w; }
void fragment() {
	vec2 uv = (floor(UV * pixels) + 0.5) / pixels;
	vec3 c = textureGrad(tex, uv, dFdx(UV), dFdy(UV)).rgb;
	vec2 u = uv * 320.0;
	bool skin = inside(u, vec4(0, 90, 108, 228)) || inside(u, vec4(110, 170, 196, 274)) || inside(u, vec4(116, 106, 139, 129)) || inside(u, vec4(250, 170, 320, 256));
	if (!skin) c = clamp(dot(c, vec3(0.333)) * 2.1, 0.0, 1.0) * (fur + 0.015);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * (0.05 + glow);
}
