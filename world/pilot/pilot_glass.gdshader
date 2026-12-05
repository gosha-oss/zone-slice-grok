// Стекло окон пилота: отражает небо (по Френелю), сквозь него видно комнату (карточка интерьера).
// Пыль и разводы — шум по метрам, у каждого окна чуть по-своему.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.16, 0.19, 0.20);
uniform float dirt = 0.35;

float hash12(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float n = vnoise(UV * 6.0) * 0.6 + vnoise(UV * 23.0) * 0.4;
	ALBEDO = tint + vec3(0.18, 0.17, 0.15) * n * dirt;
	ROUGHNESS = 0.04 + n * dirt * 0.28;
	METALLIC = 0.0;
	SPECULAR = 0.75;
	ALPHA = clamp(0.30 + fres * 0.62 + n * dirt * 0.15, 0.0, 0.96);
}
