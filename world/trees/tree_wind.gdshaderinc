// Ветер для деревьев: общий для коры и листьев (чтобы листья не отрывались от веток).
// COLOR.g — сила (0 у земли … 1 на концах веток), COLOR.b — случайное число (фаза дрожания листа).
uniform float wind_strength = 1.0;
vec3 tree_wind(vec3 wp, float w, float rnd, float flutter) {
	float t = TIME;
	// всё дерево качается медленно, порывами; ветки — чуть быстрее, каждая в своей фазе
	float gust = 0.6 + 0.4 * sin(t * 0.31 + wp.x * 0.013 + wp.z * 0.011);
	float sway = sin(t * 0.85 + wp.x * 0.045 + wp.z * 0.035) * 0.6 + sin(t * 1.9 + wp.x * 0.21 + wp.y * 0.17) * 0.3;
	vec3 off = vec3(sway, 0.0, sway * 0.55) * 0.07 * w * w * gust;
	// листья дрожат мелко и быстро
	off += vec3(sin(t * 7.1 + rnd * 37.0), sin(t * 8.3 + rnd * 23.0) * 0.6, cos(t * 6.4 + rnd * 51.0)) * 0.009 * flutter * gust;
	return off * wind_strength;
}
