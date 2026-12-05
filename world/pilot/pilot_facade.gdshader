// Материал зданий пилота (высокий уровень): камень блоками, штукатурка, металл, дерево.
// UV — метры (по фасаду: u вдоль, v = высота), UV2 — запечённая в Blender тень (AO) для каменной оболочки.
// Блоки облицовки рисуются здесь: свой оттенок и свой кусок текстуры у каждого камня (повтор не виден),
// швы с фаской. Грязь: в углах и нишах (по AO), потёки дождя, пыль и сырость у земли.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear;
uniform bool use_tex = true;
uniform vec3 color : source_color = vec3(0.8);      // без текстуры — цвет; с текстурой — цвет перекраски
uniform float recolor = 0.0;                        // 0 — цвет текстуры, 1 — перекраска с сохранением рисунка
uniform float lum_avg = 0.5;                        // средняя яркость текстуры (для перекраски)
uniform float tex_meters = 2.0;                     // размер одной плитки текстуры, м
uniform vec2 block = vec2(0.0);                     // размер камня облицовки, м (0 — без блоков)
uniform float joint_w = 0.008;                      // ширина шва, м
uniform float block_var = 0.06;                     // разброс тона камней
uniform float roughness = 0.85;
uniform float rough_tex = 1.0;                      // доля шероховатости из текстуры
uniform float metallic = 0.0;
uniform float normal_strength = 1.0;
uniform bool use_ao = false;
uniform bool use_vcol = false;                     // цвет вершин: R — запечённая тень, G — грязь под окнами/карнизами
uniform float ao_strength = 1.0;
uniform vec3 dirt_color : source_color = vec3(0.30, 0.27, 0.22);
uniform float dirt_ao = 0.45;
uniform float dirt_streaks = 0.30;
uniform float dirt_ground = 0.45;
uniform float base_y = 0.0;                         // уровень земли у здания (мир), для грязи у низа
uniform float flip_v = 1.0;                         // glTF переворачивает v: высота = 1 - v

varying vec3 wpos;
varying vec3 wnrm;

float hash12(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec2 hash22(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.xx + p3.yz) * p3.zy); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int k = 0; k < 4; k++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; } return s; }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = vec2(UV.x, flip_v > 0.5 ? 1.0 - UV.y : UV.y);   // метры, y — вверх
	vec2 tuv = p / tex_meters;
	vec2 gx = dFdx(tuv); vec2 gy = dFdy(tuv);
	float jmask = 0.0; vec2 jn = vec2(0.0); float bvar = 0.0;
	if (block.x > 0.0) {
		float row = floor(p.y / block.y);
		float off = mod(row, 2.0) * 0.5 * block.x;
		float col = floor((p.x + off) / block.x);
		vec2 id = vec2(col, row);
		vec2 f = vec2(fract((p.x + off) / block.x) * block.x, fract(p.y / block.y) * block.y);
		float dx = min(f.x, block.x - f.x); float dy = min(f.y, block.y - f.y);
		float d = min(dx, dy);
		float aa = max(length(dFdx(p)), length(dFdy(p))) * 0.75;
		jmask = 1.0 - smoothstep(joint_w * 0.5 - aa, joint_w * 0.5 + aa, d);
		jmask *= 1.0 - smoothstep(joint_w * 0.8, joint_w * 3.0, aa);   // вдали шов не рябит
		float bev = 1.0 - smoothstep(joint_w * 0.5, joint_w * 2.5, d);
		if (dx < dy) { jn.x = (f.x < block.x * 0.5 ? -1.0 : 1.0) * bev; } else { jn.y = (f.y < block.y * 0.5 ? -1.0 : 1.0) * bev; }
		tuv += hash22(id) * 7.0;
		bvar = hash12(id + vec2(17.0, 3.0)) * 2.0 - 1.0;
	}
	vec3 alb = color;
	vec3 ormv = vec3(1.0, roughness, 0.0);
	vec3 nt = vec3(0.5, 0.5, 1.0);
	if (use_tex) {
		vec3 t = textureGrad(alb_tex, tuv, gx, gy).rgb;
		float lum = dot(t, vec3(0.299, 0.587, 0.114));
		alb = mix(t, color * (lum / max(lum_avg, 0.05)), recolor);
		ormv = textureGrad(orm_tex, tuv, gx, gy).rgb;
		nt = textureGrad(nrm_tex, tuv, gx, gy).rgb;
	}
	// оттенок камня
	alb *= 1.0 + bvar * block_var;
	alb.r *= 1.0 + bvar * block_var * 0.35;
	// шов: тёмный раствор
	alb = mix(alb, alb * 0.78, jmask);
	// нормаль: текстура + фаска у шва
	vec3 n = nt * 2.0 - 1.0;
	n.xy *= normal_strength;
	n.xy += jn * 0.55;
	n = normalize(n);
	// запечённая тень
	float ao = 1.0;
	float grime = 0.0;
	if (use_ao) { ao = texture(ao_tex, UV2).r; }
	if (use_vcol) { ao = COLOR.r; grime = COLOR.g; }
	// грязь
	float h = wpos.y - base_y;
	float vert = 1.0 - smoothstep(0.35, 0.7, abs(wnrm.y));
	float streak = smoothstep(0.52, 0.86, fbm(vec2(p.x * 2.6, h * 0.11))) * (0.45 + 0.55 * fbm(vec2(p.x * 0.4, h * 0.05)));
	float ground = (1.0 - smoothstep(0.0, 1.1 + 0.8 * fbm(vec2(p.x * 0.7, 3.0)), h)) * vert;
	float drip = smoothstep(0.35, 0.8, fbm(vec2(p.x * 5.0, h * 0.35))) * grime;      // потёки под подоконниками
	float dirt = dirt_ao * smoothstep(0.95, 0.40, ao) + dirt_streaks * streak * vert * (0.45 + 0.9 * grime)
		+ 0.55 * drip * vert + dirt_ground * ground;
	dirt = clamp(dirt, 0.0, 0.9);
	float lumc = dot(alb, vec3(0.299, 0.587, 0.114));
	alb = mix(alb, dirt_color * (0.55 + lumc * 0.7), dirt);
	ALBEDO = alb;
	ROUGHNESS = clamp(mix(roughness, ormv.g, rough_tex) + dirt * 0.08 + jmask * 0.1, 0.03, 1.0);
	METALLIC = metallic;
	NORMAL_MAP = n * 0.5 + 0.5;
	AO = mix(1.0, ao, ao_strength) * mix(1.0, ormv.r, 0.6);
	AO_LIGHT_AFFECT = 0.35;
}
