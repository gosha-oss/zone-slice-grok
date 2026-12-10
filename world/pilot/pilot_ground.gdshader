// Покрытия площади (пилот центра): плиты, мелкая плитка с полосами, брусчатка, газон и клумбы.
// UV модели — метры в плоскости площади (x вдоль фасада Обласної ради, y от неё).
// Рисунок кладки считается здесь: каждая плита/камень берёт свой кусок фото-текстуры,
// свой оттенок и наклон, швы темнее и чуть ниже. Тень (AO) и грязь — из цвета вершин (R, G).
shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform int pattern = 0;            // 0 плиты, 1 мелкая плитка, 2 брусчатка, 3 сплошная текстура
uniform sampler2D a_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D b_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D b_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D b_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint_a : source_color = vec3(1.0);   // множитель основного камня
uniform vec3 tint_b : source_color = vec3(1.0);   // множитель второго (красного) камня
uniform float tex_m = 1.2;          // сколько метров на одну плитку текстуры
uniform vec2 unit = vec2(0.75, 0.75);
uniform float joint = 0.006;        // половина ширины шва, м
uniform vec3 joint_col : source_color = vec3(0.30, 0.29, 0.27);
uniform vec2 band_per = vec2(0.0);  // шаг сетки полос (0 — без полос)
uniform float band_w = 0.75;
uniform float center_sq = 0.0;      // красный квадрат в середине поля (мелкая плитка)
uniform float red_rand = 0.0;       // доля случайных красных плит вне полос
uniform float tone_var = 0.08;      // разброс яркости между плитами
uniform float hue_var = 0.0;        // разброс оттенка между камнями: от холодного серого к тёплому розово-бурому
uniform vec3 warm_col : source_color = vec3(1.10, 0.98, 0.88);
uniform vec3 cool_col : source_color = vec3(0.92, 0.97, 1.05);
uniform float gum_k = 0.0035;       // доля ячеек 11 см с жвачкой или пятнышком
uniform float stain = 0.0;          // доля камней темнее (затёртые, в масле) и светлее (новые, после ремонта)
uniform float rough = 0.78;
uniform float nrm_k = 0.9;
uniform float bevel = 0.25;         // скругление краёв (брусчатка — сильно)
uniform float tilt = 0.0;           // перекос отдельных камней
uniform float dirt = 0.45;
uniform vec3 dirt_col : source_color = vec3(0.26, 0.24, 0.21);
uniform float macro = 0.12;         // крупные пятна тона (газон, асфальт)
uniform float use_vcol = 1.0;
uniform float wet = 0.0;            // мокрое (чаша фонтана, край воды)

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
vec2 h22(vec2 p) { float n = h21(p); return vec2(n, h21(p + n + 17.3)); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int k = 0; k < 4; k++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; } return s; }

varying vec4 vcol;
void vertex() { vcol = COLOR; }

void fragment() {
	vec2 m = UV;                       // метры
	vec2 dx = dFdx(m), dy = dFdy(m);
	vec3 alb; vec3 nrm_t; float rgh; float ao_t = 1.0;
	float jmask = 0.0; vec2 bev = vec2(0.0); float isb = 0.0; float tone = 1.0;
	vec2 tuv = m / tex_m;
	if (pattern == 3) {
		alb = textureGrad(a_alb, tuv, dx / tex_m, dy / tex_m).rgb * tint_a;
		nrm_t = textureGrad(a_nrm, tuv, dx / tex_m, dy / tex_m).rgb;
		vec3 orm = textureGrad(a_orm, tuv, dx / tex_m, dy / tex_m).rgb;
		rgh = mix(rough, orm.g, 0.5); ao_t = orm.r;
	} else {
		vec2 g = m / unit;
		if (pattern == 2) g.x += 0.5 * mod(floor(g.y), 2.0);      // брусчатка рядами вразбежку
		vec2 id = floor(g); vec2 f = fract(g);
		vec2 r = h22(id);
		// полосы: целые ряды плит красным камнем
		if (band_per.x > 0.0) {
			vec2 bp = mod(id * unit + unit * 0.5, band_per);
			if (bp.x < band_w || bp.y < band_w) isb = 1.0;
			if (center_sq > 0.0) {
				vec2 c = abs(bp - (band_per + band_w) * 0.5);
				if (max(c.x, c.y) < center_sq * 0.5) isb = 1.0;
			}
		}
		if (r.x < red_rand) isb = 1.0;
		// свой кусок текстуры у каждой плиты
		vec2 ofs = r * 7.0;
		vec2 tg = tuv + ofs;
		vec3 a1 = textureGrad(a_alb, tg, dx / tex_m, dy / tex_m).rgb * tint_a;
		vec3 b1 = textureGrad(b_alb, tg, dx / tex_m, dy / tex_m).rgb * tint_b;
		vec3 na = textureGrad(a_nrm, tg, dx / tex_m, dy / tex_m).rgb;
		vec3 nb = textureGrad(b_nrm, tg, dx / tex_m, dy / tex_m).rgb;
		vec3 oa = textureGrad(a_orm, tg, dx / tex_m, dy / tex_m).rgb;
		vec3 ob = textureGrad(b_orm, tg, dx / tex_m, dy / tex_m).rgb;
		alb = mix(a1, b1, isb); nrm_t = mix(na, nb, isb); vec3 orm = mix(oa, ob, isb);
		rgh = mix(rough, orm.g, 0.4); ao_t = orm.r;
		tone = 1.0 + (r.y - 0.5) * 2.0 * tone_var;
		alb *= tone;
		vec2 r2 = h22(id + vec2(17.3, 5.9));
		alb *= mix(vec3(1.0), mix(cool_col, warm_col, r2.x), hue_var);
		if (r2.y < stain * 0.6) alb *= 0.72 + 0.12 * r.x;              // тёмные: затёртые, в масле
		else if (r2.y > 1.0 - stain * 0.4) alb *= 1.12;                  // светлые: заменённые недавно
		// шов: расстояние до края плиты в метрах, со сглаживанием по пикселю
		vec2 e = min(f, 1.0 - f) * unit;
		float ed = min(e.x, e.y);
		float aa = max(length(vec2(dFdx(ed), dFdy(ed))), 1e-4);
		jmask = 1.0 - smoothstep(joint - aa, joint + aa, ed);
		jmask *= 1.0 - smoothstep(joint * 0.8, joint * 3.0, aa);   // вдали швы растворяются, без ряби
		// скруглённые края: наклон нормали к шву
		vec2 c = (f - 0.5) * unit;
		vec2 edge_w = vec2(min(0.04, unit.x * 0.3), min(0.04, unit.y * 0.3));
		bev.x = sign(c.x) * smoothstep(unit.x * 0.5 - edge_w.x, unit.x * 0.5, abs(c.x));
		bev.y = sign(c.y) * smoothstep(unit.y * 0.5 - edge_w.y, unit.y * 0.5, abs(c.y));
		bev = bev * bevel + (r - 0.5) * tilt;
	}
	// крупные пятна тона
	float mn = fbm(m * 0.09);
	alb *= 1.0 + (mn - 0.5) * 2.0 * macro;
	// грязь: AO и потёки из цвета вершин + пятна
	float ao = mix(1.0, vcol.r, use_vcol);
	float grime = vcol.g * use_vcol;
	float spots = smoothstep(0.62, 0.78, fbm(m * 0.35 + 3.1));
	float gum = step(1.0 - gum_k, h21(floor(m * 9.0))) * (pattern < 3 ? 1.0 : 0.0);   // жвачка и окурки — тёмные точки
	float d = clamp(dirt * (0.55 * smoothstep(0.95, 0.35, ao) + 0.5 * grime + 0.35 * spots), 0.0, 0.9);
	alb = mix(alb, alb * dirt_col / 0.5, d * 0.6);
	alb = mix(alb, joint_col, jmask * 0.85);
	alb = mix(alb, vec3(0.08), gum * 0.6);
	alb = mix(alb, alb * 0.55, wet);
	ALBEDO = alb;
	vec3 nt = nrm_t * 2.0 - 1.0;
	nt.xy *= nrm_k;
	nt.xy += bev * vec2(1.0, -1.0);
	NORMAL_MAP = normalize(nt) * 0.5 + 0.5;
	ROUGHNESS = clamp(mix(rgh, 0.95, jmask * 0.5) - wet * 0.55 + d * 0.05, 0.08, 1.0);
	AO = ao * mix(1.0, ao_t, 0.6) * (1.0 - jmask * 0.35);
	AO_LIGHT_AFFECT = 0.35;
	SPECULAR = 0.4;
}
