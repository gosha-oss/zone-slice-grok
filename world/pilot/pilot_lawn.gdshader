shader_type spatial;
// Объёмный газон «ворсом»: поверхность газона рисуется много раз тонкими слоями (MultiMesh, INSTANCE_ID — номер слоя),
// в каждом слое видно сечение травинок на этой высоте. Травинки считаются в шейдере: ячейка ~5,5 мм — одна травинка
// со своим местом, поворотом, высотой, оттенком, наклоном и иногда сухим кончиком; к верху лист сужается в острие.
// is_base = true — нижний слой (земля газона под травой): вблизи тёмная «подложка» из сухих травинок и земли,
// вдали — фото газона, чтобы на 40 м, где слои пропадают, ничего не прыгало.
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D blades : filter_linear_mipmap, repeat_enable;
uniform sampler2D lawn_far : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool is_base = false;
uniform int shells = 24;
uniform float height = 0.065;         // высота подстриженной травы, м
uniform float tile_m = 0.5;
uniform float far_tex_m = 2.4;      // (старое, не используется)
uniform float ph_m = 0.8;           // фото газона: сколько метров на один кадр фото
uniform float lean_amt = 0.035;       // на сколько сдвигается кончик травинки (м) — трава подстрижена и чуть лежит
uniform float blade_cell = 0.0055;    // одна травинка на квадрат ~5,5 мм (≈ 33 тыс. на м²)
uniform vec3 far_tint = vec3(1.10, 1.13, 0.80);   // фото снято в пасмурный день — на солнце газон светлее и теплее
uniform float wind = 1.0;
uniform vec2 mow_dir = vec2(0.7563, 0.6542);   // полосы от косилки: вдоль фасада, через 1,6 м трава лежит то туда, то обратно
uniform float mow_w = 1.6;
uniform float mow_k = 0.0;            // сила полос косилки (в городе косят триммером — полос нет)
uniform vec4 beds[8];                 // клумбы: центр x, z, полуоси вдоль фасада и поперёк — трава до края клумбы ровно
uniform int beds_n = 0;
uniform float bed_e = 4.444;
uniform vec4 wear[32];                // x, z, радиус, сила — вытоптано у лавок, урн, стволов
uniform int wear_n = 0;
varying vec3 wp;
varying float kk;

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

float wear_at(vec2 p) {
	float w = 0.0;
	for (int i = 0; i < wear_n; i++) {
		float d = length(p - wear[i].xy) / max(0.01, wear[i].z);
		w = max(w, wear[i].w * (1.0 - smoothstep(0.35, 1.0, d)));
	}
	return w;
}

void vertex() {
	kk = is_base ? 0.0 : float(INSTANCE_ID + 1) / float(shells);
	VERTEX.y += kk * height;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

// фото газона в двух масштабах (0,8 м и ~1,8 м, повёрнут), смесь меняется пятнами — повтор кадра не виден
float ph_w(vec2 p) { return smoothstep(0.35, 0.65, vnoise(p * 0.45 + 3.7)); }
vec3 photo(vec2 p) {
	vec3 a = texture(lawn_far, p / ph_m).rgb;
	vec3 b = texture(lawn_far, rot(0.9) * p / (ph_m * 2.3) + 0.37).rgb;
	return mix(a, b, ph_w(p)) * far_tint;
}
vec3 photo_lod(vec2 p, float lod) {
	vec3 a = textureLod(lawn_far, p / ph_m, lod).rgb;
	vec3 b = textureLod(lawn_far, rot(0.9) * p / (ph_m * 2.3) + 0.37, lod).rgb;
	return mix(a, b, ph_w(p)) * far_tint;
}

void fragment() {
	vec2 p = wp.xz;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float wr = wear_n > 0 ? wear_at(p) : 0.0;
	// поле роста: где трава гуще и выше (пятна по 1–3 м), где вытоптано
	float grow = mix(0.72, 1.12, vnoise(p * 0.55)) * mix(0.78, 1.12, vnoise(p * 6.0)) * (1.0 - 0.75 * wr);
	// крупные пятна тона на газоне (3–8 м): где гуще и темнее, где суше и светлее
	float macro = 1.0 + (vnoise(p * 0.13 + 11.0) - 0.5) * 0.22;
	float yel = smoothstep(0.62, 0.9, vnoise(p * 0.22 + 5.0)) * 0.30;
	if (is_base) {
		// подложка: тёмная зелень с бурыми сухими травинками и землёй, вытоптанное — земля
		vec3 thatch = lin(mix(vec3(0.17, 0.22, 0.08), vec3(0.27, 0.36, 0.12), vnoise(p * 9.0)));
		thatch = mix(thatch, lin(vec3(0.33, 0.27, 0.19)), wr * 0.8);
		float f = smoothstep(18.0, 42.0, dist);
		vec3 farc = photo(p) * macro;
		farc = mix(farc, lin(vec3(0.50, 0.52, 0.22)), yel);
		vec3 c = mix(thatch, farc * mix(1.0, 0.75, wr), f);
		ALBEDO = c * mix(0.55, 1.0, COLOR.r);
		ROUGHNESS = 0.95;
		SPECULAR = 0.2;
	} else {
		for (int i = 0; i < beds_n; i++) {
			vec2 dd = p - beds[i].xy;
			vec2 ld = vec2(dot(dd, mow_dir), dot(dd, vec2(-mow_dir.y, mow_dir.x)));
			float kb = pow(pow(abs(ld.x / beds[i].z), bed_e) + pow(abs(ld.y / beds[i].w), bed_e), 1.0 / bed_e);
			if (kb < 1.0) discard;   // трава ровно до земли клумбы, без голой полосы
		}
		// травинки считаются прямо в шейдере: сетка ячеек ~5,5 мм, в каждой — своя травинка (место, поворот, высота,
		// наклон, сухой кончик). Цвет травинки берётся из фото газона в точке её корня — пятна, клевер, тёмные
		// и светлые стебли распределены как на настоящем газоне; вдали, где травинка мельче пикселя, газон
		// плавно переходит в то же фото — без ряби и без «ковра».
		float t = TIME;
		float stripe = sign(fract(dot(p, vec2(-mow_dir.y, mow_dir.x)) / mow_w) - 0.5);
		vec2 comb = mow_dir * stripe * 0.9 * mow_k + vec2(vnoise(p * 0.8) - 0.5, vnoise(p * 0.8 + 17.3) - 0.5) * 1.6;
		vec2 sway = vec2(sin(t * 1.4 + p.x * 0.9 + p.y * 0.6), cos(t * 1.1 + p.y * 0.8)) * 0.3 * wind;
		float cell = blade_cell;
		vec2 q = p / cell - (comb * 0.8 + sway) * lean_amt * kk / cell;   // вся трава клонится по «причёске» и ветру
		vec2 fw = fwidth(p / cell);
		float px = max(fw.x, fw.y);
		vec2 ci = floor(q);
		float best = 0.0;
		vec2 bc = vec2(0.0);
		for (int dy = -1; dy <= 1; dy++) {
			for (int dx = -1; dx <= 1; dx++) {
				vec2 c = ci + vec2(float(dx), float(dy));
				vec4 r = vec4(h12(c), h12(c + 31.7), h12(c + 73.1), h12(c + 151.3));
				float hgt = (0.40 + 0.60 * r.w) * grow;
				if (kk > hgt) continue;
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
				float e = u * u + v * v;
				if (e < 1.0 && hgt > best) { best = hgt; bc = c + r.xy; }
			}
		}
		if (best <= 0.0) discard;
		float rel = kk / best;
		float sm = smoothstep(0.3, 1.2, px);
		vec2 root = bc * cell;
		vec3 cb = mix(photo_lod(root, 2.5), photo_lod(p, 5.5), 0.35);
		float dry = step(0.97, h12(bc + 3.3));
		cb = mix(cb, lin(vec3(0.60, 0.58, 0.38)), dry * smoothstep(0.6, 1.0, rel) * 0.7);   // сухие кончики
		cb *= mix(0.55, 1.10, pow(rel, 0.7));                                                // тень в гуще
		vec3 cf = photo(p) * mix(0.86, 1.0, rel);
		vec3 c = mix(cb, cf, sm) * macro;
		c = mix(c, lin(vec3(0.50, 0.52, 0.22)), yel);                                        // желтоватые пятна
		c = mix(c, lin(vec3(0.48, 0.45, 0.27)), wr * 0.6);                                   // вытоптанная — желтеет
		vec2 vd = normalize((wp - CAMERA_POSITION_WORLD).xz + vec2(0.0001));
		c *= 1.0 + 0.16 * mow_k * stripe * dot(mow_dir, vd);
		ALBEDO = c;
		ROUGHNESS = 0.75;
		SPECULAR = 0.4;
		BACKLIGHT = c * 0.3;
	}
}
