shader_type spatial;
// Объёмный газон «ворсом»: поверхность газона рисуется много раз тонкими слоями (MultiMesh, INSTANCE_ID — номер слоя),
// в каждом слое видно сечение травинок на этой высоте. Травинки считаются в шейдере: ячейка ~5,5 мм — одна травинка
// со своим местом, поворотом, высотой, наклоном и иногда сухим кончиком; к верху лист сужается в острие.
// Слой 0 (или is_base = true) — земля газона под травой: вблизи тёмная «подложка», дальше — фото газона.
// Карта газона (sobornaya_lawn_map.png, 4 см/пикс): R — вытоптано, G — до края газона (м), B — кочки,
// A — 0,5 обычная трава, ниже — проплешина, выше — куртина клевера.
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D lawn_far : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawn_map : filter_linear, repeat_disable;
uniform vec2 map_o;                    // мир (x, z) угла карты
uniform vec2 map_u = vec2(0.7563, 0.6542);   // ось s площади (вдоль фасада)
uniform vec2 map_n = vec2(-0.6542, 0.7563);  // ось d (от фасада)
uniform vec2 map_size = vec2(99.0, 37.8);    // размер карты, м
uniform float relief_amp = 0.05;       // кочки и просадки до ± этого, м
uniform vec2 sq_o;                     // мир (x, z) начала осей площади (s = 0, d = 0)
uniform vec4 slopes[4];                // газоны-откосы вне карты: s0, s1, d0, d1 — для них «до края» считается здесь
uniform int slopes_n = 0;
uniform bool is_base = false;
uniform int shells = 24;
uniform float height = 0.075;          // высота самых высоких слоёв, м (обычная трава ~6,5 см, у краёв выше)
uniform float ph_m = 0.8;              // фото газона: сколько метров на один кадр фото
uniform float lean_amt = 0.035;        // на сколько сдвигается кончик травинки (м) — трава подстрижена и чуть лежит
uniform float blade_cell = 0.0055;     // одна травинка на квадрат ~5,5 мм (≈ 33 тыс. на м²)
uniform vec3 far_tint = vec3(1.45, 1.30, 0.80);   // фото снято в пасмурный день — на солнце газон светлее и теплее
uniform float wind = 1.0;
uniform vec2 mow_dir = vec2(0.7563, 0.6542);
uniform vec4 beds[8];                  // клумбы: центр x, z, полуоси вдоль фасада и поперёк
uniform int beds_n = 0;
uniform float bed_e = 4.444;
varying vec3 wp;
varying float kk;
varying float vbase;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float h12(vec2 p) {   // хэш без синуса (точнее на больших координатах)
	p = mod(p, 4096.0);
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(vec2(c, s), vec2(-s, c)); }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

vec2 map_uv(vec2 p) {
	vec2 r = p - map_o;
	return vec2(dot(r, map_u), dot(r, map_n)) / map_size;
}
vec4 map_at(vec2 p) {
	vec2 uv = map_uv(p);
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {   // вне карты — откосы: обычная трава, край по прямоугольнику
		vec2 r = p - sq_o;
		float s = dot(r, map_u), d = dot(r, map_n);
		float e = 1.0;
		for (int i = 0; i < slopes_n; i++) {
			vec4 b = slopes[i];
			if (s > b.x - 0.5 && s < b.y + 0.5 && d > b.z - 0.5 && d < b.w + 0.5)
				e = min(e, max(0.0, min(min(s - b.x, b.y - s), min(d - b.z, b.w - d))));
		}
		// как на карте: кочки ±, редкие проплешины и пятна клевера — по шуму (откос не «ковёр»)
		float bump = 0.5 + (vnoise(p * 0.9 + 3.1) - 0.5) * 0.45 + (vnoise(p * 3.3 + 8.2) - 0.5) * 0.2;
		float a = 0.5 - 0.3 * smoothstep(0.78, 0.95, vnoise(p * 0.42 + 5.5)) + 0.35 * smoothstep(0.72, 0.92, vnoise(p * 0.6 + 13.0));
		float wr = 0.35 * smoothstep(0.8, 0.97, vnoise(p * 0.3 + 2.0));
		return vec4(wr, e, clamp(bump, 0.0, 1.0), clamp(a, 0.0, 1.0));
	}
	return textureLod(lawn_map, uv, 0.0);
}

void vertex() {
	bool base = is_base || INSTANCE_ID == 0;
	vbase = base ? 1.0 : 0.0;
	kk = base ? 0.0 : float(INSTANCE_ID) / float(shells);
	vec2 w0 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float rb = map_at(w0).b;
	VERTEX.y += kk * height + (rb - 0.5) * 2.0 * relief_amp;
	// наклон кочек — для света
	const float DE = 0.3;
	float hx = (map_at(w0 + vec2(DE, 0.0)).b - map_at(w0 - vec2(DE, 0.0)).b) * relief_amp / DE;
	float hz = (map_at(w0 + vec2(0.0, DE)).b - map_at(w0 - vec2(0.0, DE)).b) * relief_amp / DE;
	NORMAL = normalize(vec3(-hx, 1.0, -hz));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// фото газона в двух масштабах (0,8 м и ~1,8 м, повёрнут), смесь меняется пятнами — повтор кадра не виден
float ph_w(vec2 p) { return smoothstep(0.35, 0.65, vnoise(p * 0.45 + 3.7)); }
vec3 photo(vec2 p) {
	vec3 a = texture(lawn_far, p / ph_m).rgb;
	vec3 b = texture(lawn_far, rot(0.9) * p / (ph_m * 2.3) + 0.37).rgb;
	return mix(a, b, ph_w(p)) * far_tint;
}
vec3 photo_lod(vec2 p, float lod, float w) {
	vec3 a = textureLod(lawn_far, p / ph_m, lod).rgb;
	vec3 b = textureLod(lawn_far, rot(0.9) * p / (ph_m * 2.3) + 0.37, lod).rgb;
	return mix(a, b, w) * far_tint;
}

void fragment() {
	vec2 p = wp.xz;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	vec4 md = map_at(p);
	float wr = md.r;                       // вытоптано
	float edge = md.g;                     // до края газона, м
	float bare = clamp((0.5 - md.a) * 2.0, 0.0, 1.0);     // проплешина
	float clover = clamp((md.a - 0.5) * 2.0, 0.0, 1.0);   // куртина клевера: светлее, голубее, ниже
	// крупные пятна тона на газоне (3–8 м): где гуще и темнее, где суше и светлее
	float macro = (1.0 + (vnoise(p * 0.13 + 11.0) - 0.5) * 0.30) * (1.0 + (vnoise(p * 0.05 + 3.0) - 0.5) * 0.18);
	float yel = smoothstep(0.62, 0.9, vnoise(p * 0.22 + 5.0)) * 0.30;
	vec3 dry_far = mix(vec3(1.0), vec3(1.07, 1.0, 0.84), smoothstep(20.0, 80.0, dist));   // вдали суше и желтее
	vec3 clov = mix(vec3(1.0), vec3(1.0, 1.12, 1.4), clover * 0.8);
	vec3 soil = lin(vec3(0.30, 0.25, 0.18));
	// крупные пятна: где суше и светлее (4–12 м), где сочнее; трава летом в городе не «ковёр» — пёстрая
	float dryp = smoothstep(0.50, 0.85, vnoise(p * 0.08 + 21.0) * 0.65 + vnoise(p * 0.21 + 4.0) * 0.35);
	float lush = smoothstep(0.55, 0.9, vnoise(p * 0.11 + 9.0));
	// блеск травы под скользящим взглядом: издали газон светлее и серебристее
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float sheen = pow(1.0 - nv, 3.0);
	if (edge < 0.08) {
		for (int i = 0; i < beds_n; i++) {
			vec2 dd = p - beds[i].xy;
			vec2 ld = vec2(dot(dd, mow_dir), dot(dd, vec2(-mow_dir.y, mow_dir.x)));
			float kb = pow(pow(abs(ld.x / beds[i].z), bed_e) + pow(abs(ld.y / beds[i].w), bed_e), 1.0 / bed_e);
			if (kb < 1.0) discard;   // и земля газона, и трава — ровно до края клумбы (дальше канавка и земля клумбы)
		}
	}
	if (vbase > 0.5) {
		// подложка: тёмная зелень с бурыми сухими травинками и землёй; вытоптанное и проплешины — земля
		vec3 thatch = lin(mix(vec3(0.17, 0.22, 0.08), vec3(0.27, 0.36, 0.12), vnoise(p * 9.0)));
		thatch = mix(thatch, soil * mix(0.8, 1.15, vnoise(p * 23.0)), clamp(wr * 0.85 + bare * 0.7, 0.0, 1.0));
		float f = smoothstep(2.0, 8.0, dist);         // под слоями травы почти везде — то же фото (иначе квадраты с разным числом слоёв видны пятнами)
		vec3 farc = photo(p) * macro;
		farc = mix(farc, lin(vec3(0.50, 0.52, 0.22)), yel);
		farc = mix(farc, soil, clamp(wr * 0.55 + bare * 0.35, 0.0, 1.0));
		vec3 cc = mix(thatch, farc * clov, f) * dry_far;
		cc = mix(cc, lin(vec3(0.55, 0.52, 0.27)), dryp * 0.38 * f);
		cc *= mix(1.0, 0.85, lush * f);
		cc = mix(vec3(dot(cc, vec3(0.3, 0.59, 0.11))), cc, 0.86);
		cc = mix(cc, cc * 1.3 + lin(vec3(0.05, 0.06, 0.03)), sheen * 0.55 * f);
		ALBEDO = cc;
		ROUGHNESS = 0.95;
		SPECULAR = 0.2;
	} else {
		// поле роста: где гуще и выше (пятна по 1–3 м), у самого края — недокошено, на вытоптанном — коротко
		float edge_k = (1.0 - smoothstep(0.03, 0.22, edge)) * smoothstep(0.3, 0.7, vnoise(p * 3.1 + 7.0));
		float grow = mix(0.72, 1.12, vnoise(p * 0.55)) * mix(0.78, 1.12, vnoise(p * 6.0))
				* (1.0 - 0.75 * wr) * (1.0 - 0.45 * bare) * (1.0 - 0.25 * clover) * (1.0 + 0.22 * edge_k) * (0.065 / height);
		float t = TIME;
		vec2 comb = vec2(vnoise(p * 0.8) - 0.5, vnoise(p * 0.8 + 17.3) - 0.5) * 1.6;
		vec2 sway = vec2(sin(t * 1.4 + p.x * 0.9 + p.y * 0.6), cos(t * 1.1 + p.y * 0.8)) * 0.3 * wind;
		float cell = blade_cell;
		vec2 q = p / cell - (comb * 0.8 + sway) * lean_amt * kk / cell;   // вся трава клонится по «причёске» и ветру
		vec2 fw = fwidth(p / cell);
		float px = max(fw.x, fw.y);
		vec2 ci = floor(q);
		float best = 0.0;
		vec2 bc = vec2(0.0);
		float thin = bare * 0.85 + wr * 0.5;          // на проплешинах и тропинках травинок меньше
		for (int dy = -1; dy <= 1; dy++) {
			for (int dx = -1; dx <= 1; dx++) {
				vec2 c = ci + vec2(float(dx), float(dy));
				vec4 r = vec4(h12(c), h12(c + 31.7), h12(c + 73.1), h12(c + 151.3));
				float hgt = (0.40 + 0.60 * r.w) * grow;
				if (kk > hgt) continue;
				if (thin > 0.01 && h12(c + 2.2) < thin) continue;
				vec2 own = vec2(h12(c + 9.1) - 0.5, h12(c + 5.3) - 0.5) * 1.1 * kk;    // и каждая чуть в свою сторону
				vec2 ctr = c + r.xy + own;
				float ang = r.z * 3.14159;
				vec2 dir = vec2(cos(ang), sin(ang));
				vec2 d = q - ctr;
				float rel = kk / hgt;
				float L = max(0.34 * (1.0 - rel * 0.85), px);          // полуширина листа (поперёк взгляда сверху)
				float W = max(0.09, px * 0.9);                            // толщина
				float u = dot(d, dir) / L;
				float v = dot(d, vec2(-dir.y, dir.x)) / W;
				if (u * u + v * v < 1.0 && hgt > best) { best = hgt; bc = c + r.xy; }
			}
		}
		if (best <= 0.0) discard;
		float rel = kk / best;
		// травинка мельче пикселя — её личный цвет сливается в фото газона (без ряби)
		float sm = smoothstep(0.3, 1.2, px);
		float w = ph_w(p);
		vec2 root = bc * cell;
		vec3 cb = mix(photo_lod(root, 2.5, w), photo_lod(p, 5.5, w), 0.35);
		float dry = step(0.97, h12(bc + 3.3));
		cb = mix(cb, lin(vec3(0.60, 0.58, 0.38)), dry * smoothstep(0.6, 1.0, rel) * 0.7);   // сухие кончики
		cb *= mix(0.55, 1.10, pow(rel, 0.7));                                                // тень в гуще
		vec3 cf = photo(p) * mix(0.86, 1.0, rel);
		vec3 c = mix(cb, cf, sm) * macro;
		c = mix(c, lin(vec3(0.50, 0.52, 0.22)), yel);                                        // желтоватые пятна
		c = mix(c, lin(vec3(0.48, 0.45, 0.27)), wr * 0.6);                                   // вытоптанная — желтеет
		c = c * clov * dry_far;
		c = mix(c, lin(vec3(0.55, 0.52, 0.27)), dryp * 0.34);
		c *= mix(1.0, 0.86, lush);
		c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.86);
		c = mix(c, c * 1.3 + lin(vec3(0.05, 0.06, 0.03)), sheen * 0.55);
		ALBEDO = c;
		ROUGHNESS = mix(0.85, 0.6, rel);              // кончики листьев чуть блестят на солнце
		SPECULAR = 0.45;
		BACKLIGHT = c * 0.3;
	}
}
