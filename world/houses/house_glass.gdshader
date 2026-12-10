shader_type spatial;
// Окна домов конструктора (10.12): стекло с отражением неба и настоящая комната за ним.
// Комнаты — сферические фото интерьеров Poly Haven (CC0), 16 штук в атласе 4×4. За стеклом строится коробка
// комнаты (ширина, высота этажа, глубина), луч взгляда упирается в её стену/пол/потолок, а цвет берётся из фото
// комнаты по направлению из её середины — комната «стоит» за окном и сдвигается, когда идёшь мимо.
// Рама рисуется здесь же (как HouseBuilder.frame_parts): вблизи её закрывает объёмная рама, издали она остаётся.
// UV — точка на стекле в метрах (x — от середины окна вправо, y — вверх от низа окна).
// UV2.x — номер комнаты (0–15), UV2.y — случайное 0…1 (шторы, тюль, жалюзи, свет вечером).
// COLOR: r — ширина окна / 4 м, g — высота / 4 м, b — низ окна над полом комнаты / 2 м, a — 1 у витрин.
// CUSTOM0: rgb — цвет рамы (линейный), a — вид рамы + глубина комнаты / 100.
render_mode cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D rooms : source_color, filter_linear_mipmap, repeat_disable;
uniform float interior_k = 0.12;         // яркость комнаты днём (свет внутри тусклее улицы)
uniform float night = 0.0;               // 0 день … 1 ночь — горят окна
uniform float floor_h = 2.8;
uniform float balc_sill = 0.85;          // высота глухой части балконного блока

varying vec3 wpos;
varying vec3 wn;
varying vec4 fr;

float h11(float x) { return fract(sin(x * 91.7) * 43758.5453); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	fr = CUSTOM0;
}

float rect(vec2 q, vec4 r, float aa) {
	vec2 a = smoothstep(r.xy - aa, r.xy + aa, q);
	vec2 b = vec2(1.0) - smoothstep(r.zw - aa, r.zw + aa, q);
	return a.x * a.y * b.x * b.y;
}

// x — рама, y — глухая вставка (низ балконного блока, низ стеклянной двери)
vec2 frame_mask(vec2 q, float w, float h, int ft, float aa) {
	float fw = 0.065;
	float mw = 0.09;
	float m = 0.0;
	float inf = 0.0;
	m = max(m, rect(q, vec4(-1.0, -1.0, fw, h + 1.0), aa));
	m = max(m, rect(q, vec4(w - fw, -1.0, w + 1.0, h + 1.0), aa));
	m = max(m, rect(q, vec4(-1.0, -1.0, w + 1.0, fw), aa));
	m = max(m, rect(q, vec4(-1.0, h - fw, w + 1.0, h + 1.0), aa));
	if (ft == 0) {
		m = max(m, rect(q, vec4(w * 0.5 - mw * 0.5, fw, w * 0.5 + mw * 0.5, h - fw), aa));
	} else if (ft == 1) {
		m = max(m, rect(q, vec4(w / 3.0 - mw * 0.5, fw, w / 3.0 + mw * 0.5, h - fw), aa));
		m = max(m, rect(q, vec4(w * 2.0 / 3.0 - mw * 0.5, fw, w * 2.0 / 3.0 + mw * 0.5, h - fw), aa));
	} else if (ft == 2) {
		float ty = h - min(0.42, h * 0.27);
		m = max(m, rect(q, vec4(fw, ty - 0.04, w - fw, ty + 0.04), aa));
		m = max(m, rect(q, vec4(w * 0.5 - mw * 0.5, fw, w * 0.5 + mw * 0.5, h - fw), aa));
	} else if (ft == 3) {
		if (h > 1.7) m = max(m, rect(q, vec4(fw, h - 0.44, w - fw, h - 0.36), aa));
	} else if (ft == 4) {
		float ty = h - 0.45;
		m = max(m, rect(q, vec4(fw, ty - 0.04, w - fw, ty + 0.04), aa));
		int np = max(1, int(round(w / 1.5)));
		for (int i = 1; i < 8; i++) {
			if (i >= np) break;
			float xm = w * float(i) / float(np);
			m = max(m, rect(q, vec4(xm - 0.035, fw, xm + 0.035, h - fw), aa));
		}
	} else if (ft == 5 || ft == 6) {
		float dw = 0.72;
		float xm = ft == 5 ? dw : w - dw;
		m = max(m, rect(q, vec4(xm - mw * 0.5, fw, xm + mw * 0.5, h - fw), aa));
		float wa = ft == 5 ? xm + mw * 0.5 : fw;
		float wb = ft == 5 ? w - fw : xm - mw * 0.5;
		m = max(m, rect(q, vec4(wa, balc_sill - 0.04, wb, balc_sill + 0.04), aa));
		if (wb - wa > 1.1) {
			float xw = (wa + wb) * 0.5;
			m = max(m, rect(q, vec4(xw - mw * 0.5, balc_sill + 0.04, xw + mw * 0.5, h - fw), aa));
		}
		inf = max(inf, rect(q, vec4(wa, -1.0, wb, balc_sill), aa));
		float da = ft == 5 ? fw : w - dw;
		inf = max(inf, rect(q, vec4(da, -1.0, da + dw - 0.11, 0.4), aa));
	} else if (ft == 7) {
		m = max(m, rect(q, vec4(fw, h - 0.44, w - fw, h - 0.36), aa));
		m = max(m, rect(q, vec4(-1.0, -1.0, w + 1.0, 0.28), aa));
		if (w > 1.4) m = max(m, rect(q, vec4(w * 0.5 - 0.04, fw, w * 0.5 + 0.04, h - fw), aa));
	} else if (ft == 8) {
		int nq = max(2, int(round(w / 0.68)));
		for (int i = 1; i < 12; i++) {
			if (i >= nq) break;
			float xm = w * float(i) / float(nq);
			m = max(m, rect(q, vec4(xm - 0.035, fw, xm + 0.035, h - fw), aa));
		}
	}
	return vec2(m, inf * (1.0 - m));
}

vec3 room_color(vec3 dir, float id, float rot, float lod) {
	float lon = atan(dir.x, -dir.z) / 6.2831853 + 0.5 + rot;
	float lat = acos(clamp(dir.y, -1.0, 1.0)) / 3.1415927;
	float col = mod(id, 4.0);
	float row = floor(id / 4.0);
	vec2 uv = vec2((col + clamp(fract(lon), 0.002, 0.998)) / 4.0, (row + clamp(lat, 0.004, 0.996)) / 4.0);
	return textureLod(rooms, uv, lod).rgb;
}

void fragment() {
	float w = COLOR.r * 4.0;
	float h = COLOR.g * 4.0;
	float sill = COLOR.b * 2.0;
	bool shop = COLOR.a > 0.5;
	int ft = int(floor(fr.a + 0.001));
	float D0 = fract(fr.a + 0.001) * 100.0;
	vec3 fcol = fr.rgb;
	float id = floor(UV2.x + 0.5);
	float sd = UV2.y;
	vec2 q = vec2(UV.x + w * 0.5, UV.y);
	float aa = max(fwidth(q.x), fwidth(q.y)) * 0.75 + 0.002;
	vec2 fm = frame_mask(q, w, h, ft, aa);

	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 n = normalize(wn);
	vec3 rt = normalize(cross(up, n));
	vec3 r = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 rd = vec3(dot(r, rt), dot(r, up), dot(r, n));
	rd.z = min(rd.z, -0.02);
	float fh = shop ? max(h + sill + 0.5, 3.4) : max(floor_h, h + sill + 0.35);
	float hw = max(w * 0.5 + 0.9, 1.6) * (shop ? 1.8 : 1.0);
	float D = max(D0, 0.6) * (0.85 + 0.3 * h11(sd * 13.0));
	vec3 o = vec3(UV.x, UV.y, 0.0);
	vec3 bmin = vec3(-hw, -sill, -D);
	vec3 bmax = vec3(hw, fh - sill, 0.0);
	float tx = ((rd.x > 0.0 ? bmax.x : bmin.x) - o.x) / (abs(rd.x) < 1e-4 ? 1e-4 : rd.x);
	float ty = ((rd.y > 0.0 ? bmax.y : bmin.y) - o.y) / (abs(rd.y) < 1e-4 ? 1e-4 : rd.y);
	float tz = (bmin.z - o.z) / rd.z;
	float t = min(min(abs(tx), abs(ty)), tz);
	vec3 hit = o + rd * t;
	vec3 cam = vec3(0.0, -sill + 1.45, -D * 0.45);
	vec3 dir = normalize(hit - cam);
	// мип по расстоянию: издали комната мягче (без мерцания мелких деталей)
	float lod = clamp(log2(max(length(wpos - CAMERA_POSITION_WORLD), 1.0) / 3.0), 0.0, 7.0) + 0.6;
	vec3 room = room_color(dir, id, h11(sd * 7.0) * 0.5 - 0.25, lod);
	room *= mix(1.15, 0.65, clamp(-hit.z / D, 0.0, 1.0));
	// шторы, тюль, жалюзи (у витрин — нет)
	float k = h11(sd * 3.1);
	vec2 qn = vec2(q.x / max(w, 0.3), q.y / max(h, 0.3));
	vec3 cur_col = vec3(0.55 + 0.4 * h11(sd * 5.0), 0.45 + 0.4 * h11(sd * 6.0), 0.35 + 0.4 * h11(sd * 8.0));
	float folds = 0.75 + 0.25 * sin(q.x * 38.0 + sd * 20.0);
	if (!shop) {
		if (k < 0.35) {
			room = mix(room, vec3(0.62, 0.62, 0.60) * (0.8 + 0.2 * folds), 0.55 * folds);
		}
		if (k > 0.25 && k < 0.7) {
			float side = 0.18 + 0.12 * h11(sd * 9.0);
			float cm = step(qn.x, side) + step(1.0 - side, qn.x);
			room = mix(room, cur_col * 0.45 * folds, clamp(cm, 0.0, 1.0));
		}
		if (k >= 0.82) {
			float down = 0.35 + 0.65 * h11(sd * 4.0);
			float slat = 0.6 + 0.4 * smoothstep(0.2, 0.5, fract(q.y * 22.0));
			if (qn.y > 1.0 - down) room = vec3(0.55, 0.54, 0.50) * slat * 0.9;
		}
	}
	float lit = step(shop ? 0.25 : 0.45, h11(sd * 17.0)) * night;
	vec3 lamp = vec3(1.0, 0.78, 0.5) * 1.6;
	vec3 emis = room * interior_k * (1.0 - night * 0.85) + room * lamp * lit * 0.55;
	float ndv = clamp(dot(-r, n), 0.0, 1.0);
	float fres = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
	float solid = clamp(fm.x + fm.y, 0.0, 1.0);
	ALBEDO = mix(vec3(0.025), fcol * (fm.y > 0.5 ? 0.92 : 1.0), solid);
	ROUGHNESS = mix(0.06 + 0.06 * h11(sd * 23.0), 0.42, solid);
	METALLIC = 0.0;
	SPECULAR = mix(0.6, 0.4, solid);
	EMISSION = emis * (1.0 - fres) * (1.0 - solid);
}
