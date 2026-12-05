shader_type spatial;
render_mode cull_disabled;
// Мелкие детали вблизи: окна, двери, сетка, столбики. Видны с двух сторон, вырезы по альфе.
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
	city_fragment(v_layer, v_mode, v_uv, v_t, v_b, v_xz, COLOR, FRONT_FACING, a, al, n, r, m, o);
	ALBEDO = a;
	ALPHA = al;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	NORMAL = n;
	ROUGHNESS = r;
	METALLIC = m;
	AO = o;
	AO_LIGHT_AFFECT = 0.25;
}
