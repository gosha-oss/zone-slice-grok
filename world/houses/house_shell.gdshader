shader_type spatial;
// Дома конструктора (10.12): стены, отделка, кровля, рамы — настоящие фотосканы Poly Haven (CC0).
// UV — координаты в «плитках» слоя (метры / размер скана), UV2.x — номер слоя (0–15 массив A 2K, 16–31 массив B 1K,
// 26 — плафон фонаря (ночью светится), 27 — вывеска из атласа (UV — прямо в атлас), 28–31 — гладкий цвет без текстуры: краска двери, алюминий, краска, пластик),
// UV2.y — высота над землёй у дома (м).
// COLOR.rgb — цвет дома (тонируемые слои) или множитель; COLOR.a — грязь: потёки под окнами и у карнизов
// (у вывески — 1, если она светится ночью).
render_mode cull_back, depth_draw_opaque;

uniform sampler2DArray tex_a_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_a_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_a_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_b_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_b_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_b_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tint_mean = 0.55;          // средняя яркость тонируемых слоёв (линейно) — делим на неё
uniform int tint_mask_a = 0;             // биты слоёв A, которые тонируются цветом дома
uniform int tint_mask_b = 0;
uniform float macro = 0.16;              // крупные пятна выцветания и грязи по миру
uniform float grime_h = 1.1;             // грязь у земли до этой высоты, м
uniform float streak_k = 1.0;
uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic;
uniform float night = 0.0;

varying vec3 wpos;
varying vec2 lay;
varying vec4 vcol;
varying vec3 wnrm;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lay = UV2;
	vcol = COLOR;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	int L = int(lay.x + 0.5);
	if (L == 26) {
		// плафон фонаря у входа: ночью тёплый свет
		ALBEDO = vcol.rgb;
		ROUGHNESS = 0.3;
		METALLIC = 0.0;
		EMISSION = vec3(1.0, 0.80, 0.55) * night * 6.0;
	} else if (L == 27) {
		// вывеска: картинка из атласа, ночью часть светится
		vec3 sc = texture(signs, UV).rgb;
		ALBEDO = sc;
		ROUGHNESS = 0.45;
		METALLIC = 0.0;
		EMISSION = sc * night * vcol.a * 1.4;
	} else {
		vec3 alb; vec3 nrm; vec3 arm;
		bool tinted;
		if (L >= 28) {                                   // гладкий цвет: 31 пластик рам, 30 крашеный металл, 29 алюминий, 28 краска двери
			alb = vcol.rgb;
			nrm = vec3(0.5, 0.5, 1.0);
			arm = L == 31 ? vec3(1.0, 0.32, 0.0) : (L == 30 ? vec3(1.0, 0.5, 0.55) : (L == 29 ? vec3(1.0, 0.3, 0.9) : vec3(1.0, 0.55, 0.0)));
			tinted = false;
			alb *= 0.96 + 0.08 * vnoise(wpos.xz * 9.0 + wpos.y * 7.0);
		} else if (L >= 16) {
			vec3 uvl = vec3(UV, float(L - 16));
			alb = texture(tex_b_alb, uvl).rgb;
			nrm = texture(tex_b_nrm, uvl).rgb;
			arm = texture(tex_b_arm, uvl).rgb;
			tinted = ((tint_mask_b >> (L - 16)) & 1) == 1;
		} else {
			vec3 uvl = vec3(UV, float(L));
			alb = texture(tex_a_alb, uvl).rgb;
			nrm = texture(tex_a_nrm, uvl).rgb;
			arm = texture(tex_a_arm, uvl).rgb;
			tinted = ((tint_mask_a >> L) & 1) == 1;
		}
		if (L < 28) {
			if (tinted) alb *= vcol.rgb / tint_mean;
			else alb *= vcol.rgb;
		}
		// крупные пятна: выцветание, потемнение — повтор скана не читается
		float m = vnoise(wpos.xz * 0.11 + wpos.y * 0.07) * 0.6 + vnoise(wpos.xz * 0.37 - wpos.y * 0.21) * 0.4;
		alb *= 1.0 + (m - 0.5) * 2.0 * macro;
		// потёки: вертикальные полосы, сила — из вершин (под окнами, под карнизом)
		float st = vcol.a * streak_k;
		if (st > 0.001) {
			float cols = vnoise(vec2((wpos.x + wpos.z) * 3.1, 0.5)) * 0.7 + vnoise(vec2((wpos.x - wpos.z) * 11.0, 2.0)) * 0.3;
			float s = smoothstep(0.35, 0.8, cols) * st;
			alb *= 1.0 - 0.32 * s;
		}
		// грязь у земли (брызги, пыль), только на стенах
		float gh = lay.y;
		float g = (1.0 - smoothstep(0.0, grime_h, gh)) * (0.6 + 0.4 * vnoise(wpos.xz * 2.3));
		alb *= 1.0 - 0.28 * g * step(0.5, 1.0 - abs(normalize(wnrm).y));
		ALBEDO = clamp(alb, 0.0, 1.0);
		NORMAL_MAP = nrm;
		NORMAL_MAP_DEPTH = 1.0;
		AO = arm.r;
		AO_LIGHT_AFFECT = 0.6;
		ROUGHNESS = clamp(arm.g + g * 0.08, 0.05, 1.0);
		METALLIC = arm.b;
	}
}
