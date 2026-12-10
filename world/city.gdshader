shader_type spatial;
// Город: земля, дома, дороги, заборы — одна сетка на квадрат, текстуры из листов textures/city.
#include "res://world/city.gdshaderinc"

void vertex() {
	int l; int m; vec2 u; vec3 t; vec3 b; vec2 xz;
	city_vertex(VERTEX, NORMAL, UV, UV2, MODEL_MATRIX, MODELVIEW_MATRIX, l, m, u, t, b, xz);
	v_layer = l; v_mode = m; v_uv = u; v_t = t; v_b = b; v_xz = xz;
}

void fragment() {
	vec3 a = vec3(0.5);
	float al = 1.0;
	vec3 n = NORMAL;
	float r = 0.9;
	float m = 0.0;
	float o = 1.0;
	vec3 tt = v_t;
	vec3 bb = v_b;
	int md = v_mode;
	if (md == 8) {
		// плитка вдоль дорожки: оси картинки на экране — по производным точки и UV
		vec3 dp1 = dFdx(VERTEX);
		vec3 dp2 = dFdy(VERTEX);
		vec2 du1 = dFdx(v_uv);
		vec2 du2 = dFdy(v_uv);
		vec3 n0 = normalize(NORMAL);
		vec3 p2 = cross(dp2, n0);
		vec3 p1 = cross(n0, dp1);
		vec3 T = p2 * du1.x + p1 * du2.x;
		vec3 B = p2 * du1.y + p1 * du2.y;
		float im = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
		tt = T * im;
		bb = -B * im;
		md = 1;
	}
	city_fragment(v_layer, md, v_uv, tt, bb, v_xz, COLOR, FRONT_FACING, a, al, n, r, m, o);
	ALBEDO = a;
	NORMAL = n;
	ROUGHNESS = r;
	METALLIC = m;
	AO = o;
	AO_LIGHT_AFFECT = 0.25;
}
