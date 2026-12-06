// Вода в чаше фонтана: тёмная, с бликами неба, рябь кругами от шара в центре и мелкая рябь от струй.
// UV — метры от центра фонтана.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec3 deep : source_color = vec3(0.06, 0.10, 0.11);
uniform vec3 shallow : source_color = vec3(0.20, 0.27, 0.26);
uniform float speed = 1.0;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV;
	float t = TIME * speed;
	float r = length(p);
	// круги от шара (вода стекает с него) — гаснут к краю
	float k = 14.0;
	float ring_d = cos(r * k - t * 5.0) * exp(-r * 0.7) * 0.10;
	vec2 dir = r > 1e-3 ? p / r : vec2(0.0);
	vec2 g = dir * ring_d;
	// мелкая рябь
	vec2 q = p * 6.0;
	float e = 0.05;
	float n0 = vnoise(q + vec2(t * 0.7, t * 0.4));
	float nx = vnoise(q + vec2(e, 0.0) + vec2(t * 0.7, t * 0.4));
	float ny = vnoise(q + vec2(0.0, e) + vec2(t * 0.7, t * 0.4));
	g += vec2(nx - n0, ny - n0) / e * 0.018;
	NORMAL_MAP = normalize(vec3(-g.x, g.y, 1.0)) * 0.5 + 0.5;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(shallow, deep, 0.6 + 0.4 * fres);
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	ALPHA = mix(0.82, 0.97, fres);
}
