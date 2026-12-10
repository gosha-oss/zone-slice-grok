// Общий код материала города. Слой и способ берутся из UV (x — номер слоя, y — способ):
// 0 — просто цвет вершины, 1 — плитка, 2 — серая плитка с перекраской по маске,
// 3 — карточка (окно, дверь, панель забора: UV2 от 0 до 1), 4 — земля (смесь четырёх слоёв по весам в цвете вершины),
// 5 — плитка с вырезом (сетка, штакетник), 6 — плитка по своим координатам UV2 (в повторах картинки):
// панели дома по сетке панелей, кора по кругу ствола; у этого способа альфа цвета вершины — побелка (0 = белое).
// 7 — асфальт с разбитыми кусками: основа — слой из UV, разбитый асфальт (A02) проступает по альфе цвета вершины
// с рваным краем; в ямах альфа = 1.
// 8 — плитка вдоль дорожки: UV2 — метры вдоль оси дорожки и поперёк (ряды плитки идут по дорожке, а не по сторонам
// света); оси для рельефа считает фрагментный шейдер по производным. Дальше как способ 1.
// Плитка ложится по миру: верх — по осям X/Z, стены — вдоль стены, скаты — вдоль ската.

uniform sampler2DArray alb_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nrm_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 scales[56];
uniform float lums[56];
uniform float plain_gain = 0.448;     // как раньше: цвет вершины × 0.7 (sRGB)
uniform float tex_gain = 0.55;    // свет сцены настроен под тёмные цвета вершин, поэтому фото-текстуры приглушаем
uniform float normal_strength = 1.0;
uniform float macro_amount = 0.45;    // крупные пятна, чтобы плитка не повторялась на глаз
uniform float cellvar[56];            // 1 — слой из отдельных плит: у каждой свой тон, часть зеркально; 2 — ещё и свой кусок картинки (панели: стыки прячутся в швах)
// слои земли (номера из world/city_tex.gd): трава A10, вытоптанная земля A11, песок A06, хвоя A12
const int G_GRASS = 9;
const int G_EARTH = 10;
const int G_SAND = 5;
const int G_NEEDLES = 11;
const int G_BROKEN = 1;       // A02 — асфальт разбитый

varying vec2 v_uv;
varying flat int v_layer;
varying flat int v_mode;
varying vec3 v_t;
varying vec3 v_b;
varying vec2 v_xz;

vec3 srgb_to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Godot не даёт писать varying в своих функциях, поэтому всё — через out, а присваивает vertex().
void city_vertex(vec3 vtx, vec3 nrm, vec2 uv, vec2 uv2, mat4 model, mat4 modelview,
		out int o_layer, out int o_mode, out vec2 o_uv, out vec3 o_t, out vec3 o_b, out vec2 o_xz) {
	o_layer = int(uv.x + 0.5);
	o_mode = int(uv.y + 0.5);
	// мировая точка по модулю 48 м: на краях квадратов плитка не рвётся (48 делится на все размеры плиток)
	vec3 p = vtx + mod(model[3].xyz, vec3(48.0));
	vec3 t;
	vec3 b;
	if (o_mode == 8) {
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 0.0, -1.0);
		o_uv = uv2;
	} else if (o_mode == 4 || (o_mode != 3 && abs(nrm.y) > 0.85)) {
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 0.0, -1.0);
		o_uv = p.xz;
	} else {
		vec3 c = cross(vec3(0.0, 1.0, 0.0), nrm);
		t = length(c) > 0.001 ? normalize(c) : vec3(1.0, 0.0, 0.0);
		b = cross(nrm, t);
		o_uv = (o_mode == 3 || o_mode == 6) ? uv2 : vec2(dot(p, t), -dot(p, b));
	}
	o_xz = p.xz;
	o_t = (modelview * vec4(t, 0.0)).xyz;
	o_b = (modelview * vec4(b, 0.0)).xyz;
}

vec3 unpack_n(vec2 rg) {
	vec2 xy = rg * 2.0 - 1.0;
	return vec3(xy * normal_strength, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

// крупное пятно: тот же слой, но очень мелко и со сдвигом
float hash12(vec2 q) {
	return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453);
}

float macro(int L, vec2 uv) {
	float m = dot(textureLod(alb_arr, vec3(uv * 0.093 + vec2(0.37, 0.61), float(L)), 5.0).rgb, vec3(0.3333));
	return mix(1.0, clamp(m / max(lums[L], 0.02), 0.72, 1.3), macro_amount);
}

void ground_add(int GL, float wi, vec2 f_uv, inout vec3 a, inout vec3 tn, inout vec3 o) {
	if (wi < 0.02) {
		return;
	}
	vec2 uv = f_uv / scales[GL];
	a += texture(alb_arr, vec3(uv, float(GL))).rgb * macro(GL, uv) * wi;
	tn += unpack_n(texture(nrm_arr, vec3(uv, float(GL))).rg) * wi;
	o += texture(orm_arr, vec3(uv, float(GL))).rgb * wi;
}

void city_fragment(int L, int mode, vec2 f_uv, vec3 f_t, vec3 f_b, vec2 f_xz, vec4 col, bool front,
		inout vec3 albedo, inout float alpha, inout vec3 normal, inout float rough, inout float metal, inout float ao) {
	if (mode == 0 || (mode != 4 && L > 55)) {
		albedo = srgb_to_lin(col.rgb) * plain_gain;
		rough = 0.92;
		return;
	}
	vec3 tn;
	vec3 o;
	if (mode == 4) {
		// земля: веса из цвета вершины + пятна, чтобы трава и вытоптанная земля шли кусками
		vec4 w = col;
		float n = dot(textureLod(alb_arr, vec3(f_xz * 0.011, float(G_EARTH)), 7.0).rgb, vec3(0.3333)) / max(lums[G_EARTH], 0.02);
		float pn = clamp((n - 1.0) * 3.0, -0.5, 0.5);
		w.x = max(0.0, w.x - pn * 0.5);
		w.y = max(0.0, w.y + pn * 0.5);
		w /= max(w.x + w.y + w.z + w.w, 0.001);
		vec3 a = vec3(0.0);
		tn = vec3(0.0);
		o = vec3(0.0);
		ground_add(G_GRASS, w.x, f_uv, a, tn, o);
		ground_add(G_EARTH, w.y, f_uv, a, tn, o);
		ground_add(G_SAND, w.z, f_uv, a, tn, o);
		ground_add(G_NEEDLES, w.w, f_uv, a, tn, o);
		albedo = a * tex_gain;
	} else {
		vec2 uv = (mode == 3 || mode == 6) ? f_uv : f_uv / scales[L];
		vec2 duvx = dFdx(uv);
		vec2 duvy = dFdy(uv);
		float tone = 1.0;
		float mir = 1.0;
		if (cellvar[L] > 0.5 && mode != 3) {
			// каждая плита своя: тон ±7 %, половина зеркально (стыки прячутся в швах панелей)
			vec2 cell = floor(uv);
			float h = hash12(cell);
			tone = 0.93 + 0.14 * fract(h * 7.31);
			if (h < 0.5) {
				uv.x = cell.x + 1.0 - (uv.x - cell.x);
				mir = -1.0;
			}
			if (cellvar[L] > 1.5) {
				uv += vec2(fract(h * 13.7), fract(h * 29.3));
			}
		}
		vec4 a = textureGrad(alb_arr, vec3(uv, float(L)), duvx, duvy);
		tn = unpack_n(textureGrad(nrm_arr, vec3(uv, float(L)), duvx, duvy).rg);
		tn.x *= mir;
		o = textureGrad(orm_arr, vec3(uv, float(L)), duvx, duvy).rgb;
		vec3 c = a.rgb;
		if (mode == 2) {
			// серая плитка: маска говорит, где краска; цвет вершины — цвет краски
			vec3 tint = srgb_to_lin(col.rgb);
			c = mix(c, c * tint / 0.75, a.a);
		} else {
			c *= col.rgb * 2.0;
		}
		if (mode == 1 || mode == 2 || mode == 6 || mode == 7) {
			c *= macro(L, uv) * tone;
		}
		if (mode == 7 && col.a > 0.01) {
			// альфа: 0..0.5 — разбитый кусок (асфальт темнее и грубее, редкие пятна крошки), ближе к 1 — яма (картинка ямы)
			float wear = clamp(col.a * 2.0, 0.0, 1.0);
			float pit = smoothstep(0.72, 0.95, col.a);
			vec2 uvd = f_xz / scales[G_BROKEN];
			float big = dot(textureLod(alb_arr, vec3(f_xz * 0.05 + vec2(0.21, 0.47), float(G_BROKEN)), 6.0).rgb, vec3(0.3333)) / max(lums[G_BROKEN], 0.02);
			float blot = wear * smoothstep(1.14, 1.26, big + (hash12(floor(f_xz * 2.0)) - 0.5) * 0.08);
			float k = max(pit, blot);
			c *= mix(1.0, 0.86, wear);
			o.g = mix(o.g, min(1.0, o.g + 0.08), wear);
			vec3 ad = texture(alb_arr, vec3(uvd, float(G_BROKEN))).rgb * macro(G_BROKEN, uvd);
			vec3 tnd = unpack_n(texture(nrm_arr, vec3(uvd, float(G_BROKEN))).rg);
			vec3 od = texture(orm_arr, vec3(uvd, float(G_BROKEN))).rgb;
			float lb = max(lums[G_BROKEN], 0.02);
			c = mix(c, ad * (lums[L] / lb) * 0.85 * col.rgb * 2.0, k);
			tn = normalize(mix(tn, tnd, k));
			o = mix(o, od, k);
		}
		if (mode == 6) {
			// побелка низа ствола: край рваный по рельефу коры, известь лежит на выступах
			float relief = dot(a.rgb, vec3(0.3333)) / max(lums[L], 0.02);
			float lime = smoothstep(0.38, 0.62, (1.0 - col.a) + (relief - 1.0) * 0.5 + (hash12(floor(uv * vec2(9.0, 5.0))) - 0.5) * 0.25);
			vec3 limec = vec3(0.74, 0.74, 0.70) * (0.6 + 0.4 * clamp(relief, 0.5, 1.5)) * (col.r * 2.0);
			c = mix(c, limec, lime * 0.88);
			o.g = mix(o.g, 0.95, lime);
		}
		albedo = c * tex_gain;
		if (mode == 3 || mode == 5) {
			alpha = a.a;
		}
	}
	vec3 t = front ? f_t : -f_t;
	normal = normalize(t * tn.x + f_b * tn.y + normal * tn.z);
	ao = o.r;
	rough = o.g;
	metal = o.b;
}
