shader_type spatial;
// Объёмная трава города (10.12): сетка травы из квадрата города рисуется много раз тонкими слоями (MultiMesh,
// INSTANCE_CUSTOM.r — доля высоты слоя), в каждом слое — сечения травинок на этой высоте. Травинки считаются здесь:
// ячейка ~7 мм — одна травинка со своим местом, поворотом, высотой, наклоном, иногда сухая.
// Цвет травинок берётся из той же фото-травы, что и земля под ними (слой A10), поэтому вблизи трава объёмная,
// а вдали травинки плавно уходят в землю и остаётся фото — без границы.
// Сколько травы: веса земли из цвета вершины (те же, что у земли, с теми же пятнами вытоптанного).
render_mode cull_disabled, depth_draw_opaque;
#include "res://world/city.gdshaderinc"

uniform float height = 0.12;           // самые высокие травинки, м (городской газон косят нечасто)
uniform float blade_cell = 0.0072;     // одна травинка на квадрат ~7 мм (≈ 19 тыс. на м²)
uniform float lean_amt = 0.05;         // насколько клонится кончик, м
uniform float near_full = 10.0;        // до этого расстояния трава во всю высоту
uniform float far_end = 32.0;          // дальше травинок нет (только фото земли)
uniform float wind = 1.0;
varying vec3 wp;
varying float kk;
varying vec2 gxz;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float h12(vec2 p) {
	p = mod(p, 4096.0);
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	kk = INSTANCE_CUSTOM.r;              // доля высоты этого слоя (city_streamer: вблизи слоёв больше, дальше реже)
	vec3 p = VERTEX + mod(MODEL_MATRIX[3].xyz, vec3(48.0));
	gxz = p.xz;
	VERTEX.y += kk * height;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// фото травы земли в точке (как у земли: слой травы, крупные пятна)
vec3 grass_photo(vec2 g, float lod) {
	vec2 uv = g / scales[G_GRASS];
	return textureLod(alb_arr, vec3(uv, float(G_GRASS)), lod).rgb * macro(G_GRASS, uv) * tex_gain;
}

void fragment() {
	float dist = length(wp - CAMERA_POSITION_WORLD);
	if (dist > far_end) discard;
	// сколько здесь травы: как у земли — веса вершины плюс пятна вытоптанной земли
	vec4 w = COLOR;
	float n = dot(textureLod(alb_arr, vec3(gxz * 0.011, float(G_EARTH)), 7.0).rgb, vec3(0.3333)) / max(lums[G_EARTH], 0.02);
	float pn = clamp((n - 1.0) * 3.0, -0.5, 0.5);
	w.x = max(0.0, w.x - pn * 0.5);
	w.y = max(0.0, w.y + pn * 0.5);
	float gfrac = w.x / max(w.x + w.y + w.z + w.w, 0.001);
	float dens = smoothstep(0.15, 0.65, gfrac);           // доля ячеек, где растёт травинка
	// и только там, где на фото земли трава (зелёное), а не голая земля или проплешина
	vec3 earth = textureLod(alb_arr, vec3(gxz / scales[G_EARTH], float(G_EARTH)), 4.0).rgb;
	vec3 ph = mix(earth, textureLod(alb_arr, vec3(gxz / scales[G_GRASS], float(G_GRASS)), 4.0).rgb, gfrac);
	float green = ph.g / max(ph.r + ph.g + ph.b, 0.001);
	dens *= smoothstep(0.335, 0.37, green);
	if (dens < 0.02) discard;
	vec2 p = wp.xz;
	// рост: пятна гуще и выше (1–4 м), реже и ниже; к краю видимости травинки опускаются в землю
	float fade = 1.0 - smoothstep(near_full, far_end, dist);
	float grow = mix(0.55, 1.15, vnoise(p * 0.35 + 4.0)) * mix(0.75, 1.1, vnoise(p * 2.7)) * mix(0.6, 1.0, dens) * fade;
	if (kk > grow) discard;
	float t = TIME;
	vec2 comb = vec2(vnoise(p * 0.6) - 0.5, vnoise(p * 0.6 + 17.3) - 0.5) * 1.8;
	vec2 sway = vec2(sin(t * 1.3 + p.x * 0.7 + p.y * 0.5), cos(t * 1.05 + p.y * 0.6)) * 0.35 * wind;
	float cell = blade_cell;
	vec2 q = p / cell - (comb * 0.8 + sway) * lean_amt * kk / cell;
	vec2 fw = fwidth(p / cell);
	float px = max(fw.x, fw.y);
	// четыре ближайшие ячейки (а не девять): травинка короче ячейки, дальние почти не дотягиваются
	vec2 ci = floor(q - 0.5);
	float best = 0.0;
	vec2 bc = vec2(0.0);
	for (int dy = 0; dy <= 1; dy++) {
		for (int dx = 0; dx <= 1; dx++) {
			vec2 c = ci + vec2(float(dx), float(dy));
			if (h12(c + 2.2) > dens) continue;
			vec4 r = vec4(h12(c), h12(c + 31.7), h12(c + 73.1), h12(c + 151.3));
			float hgt = (0.30 + 0.70 * r.w * r.w) * grow;      // много низких, редкие высокие
			if (kk > hgt) continue;
			vec2 own = vec2(h12(c + 9.1) - 0.5, h12(c + 5.3) - 0.5) * 1.4 * kk;
			vec2 ctr = c + r.xy + own;
			float ang = r.z * 3.14159;
			vec2 dir = vec2(cos(ang), sin(ang));
			vec2 d = q - ctr;
			float rel = kk / hgt;
			float L = max(0.36 * (1.0 - rel * 0.85), px);
			float W = max(0.09, px * 0.9);
			float u = dot(d, dir) / L;
			float v = dot(d, vec2(-dir.y, dir.x)) / W;
			if (u * u + v * v < 1.0 && hgt > best) { best = hgt; bc = c + r.xy; }
		}
	}
	if (best <= 0.0) discard;
	float rel = kk / best;
	vec2 root = bc * cell;
	// цвет травинки — фото травы в её корне (размыто), вблизи у каждой свой оттенок
	vec2 groot = gxz + (root - p);
	vec3 cb = mix(grass_photo(groot, 3.0), grass_photo(gxz, 6.0), 0.35);
	// травинка зелёная или соломенная, не серая: яркость — от фото, цвет — из палитры травы
	float lb = dot(cb, vec3(0.3, 0.59, 0.11));
	vec3 pal = mix(lin(vec3(0.30, 0.40, 0.12)), lin(vec3(0.62, 0.62, 0.30)), smoothstep(0.0, 1.0, h12(bc + 1.9) * 0.6 + vnoise(p * 0.4) * 0.5));
	cb = mix(cb, pal * (lb / max(dot(pal, vec3(0.3, 0.59, 0.11)), 0.001)), 0.6);
	float hue = h12(bc + 7.7);
	cb *= mix(vec3(0.92, 1.0, 0.9), vec3(1.08, 1.04, 0.86), hue);
	float dry = step(0.94, h12(bc + 3.3));
	cb = mix(cb, lin(vec3(0.56, 0.52, 0.34)) * tex_gain * 1.4, dry * smoothstep(0.4, 1.0, rel) * 0.8);
	cb *= mix(0.38, 1.18, pow(rel, 0.8));                 // тень в гуще травы, кончики светлее
	float sm = smoothstep(0.3, 1.2, px);                  // травинка мельче пикселя — цвет как у фото земли
	vec3 c = mix(cb, grass_photo(gxz, 0.0) * mix(0.8, 1.0, rel), sm);
	ALBEDO = c;
	ROUGHNESS = mix(0.9, 0.65, rel);
	SPECULAR = 0.4;
	BACKLIGHT = c * 0.35;
	NORMAL = mix(NORMAL, normalize(VIEW * 0.3 + NORMAL), 0.3);
}
