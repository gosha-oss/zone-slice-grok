shader_type sky;
// Небо: днём — панорама настоящего неба (HDRI, Poly Haven CC0) с облаками, ночью и в сумерках — своя заливка.
// Солнечный диск в панораме срезан (потолок clamp_max) — солнце светит игровая лампа; панорама повёрнута (rot),
// чтобы её светлое пятно вокруг солнца стояло там же, где игровое солнце. Диск солнца рисуется здесь по лампе.
uniform sampler2D hdri : filter_linear, repeat_enable;
uniform float rot = 0.0;
uniform float energy = 1.0;
uniform float clamp_max = 8.0;
uniform float day_k = 1.0;            // 1 — день (панорама), 0 — ночь (заливка)
uniform vec3 top_col = vec3(0.02, 0.03, 0.07);
uniform vec3 hor_col = vec3(0.05, 0.065, 0.11);
uniform vec3 gold_col = vec3(0.95, 0.60, 0.38);
uniform float golden = 0.0;           // тёплый горизонт на закате
uniform float ground_dark = 0.55;     // ниже горизонта (там город и земля) — темнее

void sky() {
	vec3 d = EYEDIR;
	float c = cos(rot), s = sin(rot);
	vec3 r = vec3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
	vec2 uv = vec2(atan(r.x, -r.z) / TAU + 0.5, acos(clamp(r.y, -1.0, 1.0)) / PI);
	vec3 h = min(texture(hdri, uv).rgb, vec3(clamp_max)) * energy;
	h *= mix(ground_dark, 1.0, smoothstep(-0.08, 0.02, d.y));
	// сумерки и ночь: тёплый горизонт к солнцу
	float t = clamp(d.y, 0.0, 1.0);
	vec3 p = mix(hor_col, top_col, pow(t, 0.5));
	float to_sun = LIGHT0_ENABLED ? max(dot(d, LIGHT0_DIRECTION), 0.0) : 0.0;
	h = mix(h, h * mix(vec3(1.0), gold_col * 1.6, golden * pow(to_sun, 3.0) * (1.0 - t)), golden);
	vec3 col = mix(p, h, day_k);
	// диск солнца
	if (LIGHT0_ENABLED && AT_CUBEMAP_PASS == false) {
		float sd = dot(d, LIGHT0_DIRECTION);
		float disc = smoothstep(cos(radians(0.55)), cos(radians(0.42)), sd);
		col += LIGHT0_COLOR * LIGHT0_ENERGY * disc * 40.0;
	}
	COLOR = col;
}
