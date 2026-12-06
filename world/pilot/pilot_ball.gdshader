// Шар фонтана: полированный красный гранит, по нему стекает тонкая плёнка воды (потёки сверху вниз).
// UV: x — по кругу (м), y — снизу вверх (м).
shader_type spatial;
render_mode cull_back;

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.78, 0.56, 0.50);
uniform float tex_m = 0.9;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV / tex_m;
	vec3 c = texture(alb, uv).rgb * tint;
	// плёнка воды: полосы вдоль меридианов, бегут вниз
	float film = vnoise(vec2(UV.x * 5.0, UV.y * 1.2 + TIME * 1.6));
	film = smoothstep(0.35, 0.75, film);
	ALBEDO = c * mix(0.85, 0.62, film);
	ROUGHNESS = mix(0.18, 0.04, film);
	SPECULAR = 0.6;
	vec3 n = texture(nrm, uv).rgb * 2.0 - 1.0;
	n.xy *= 0.25;
	n.xy += vec2(0.0, (film - 0.5) * 0.15);
	NORMAL_MAP = normalize(n) * 0.5 + 0.5;
}
