shader_type spatial;
// Листья деревьев: атлас 4×4 (лицо листа — тёмная клетка, изнанка — светлая клетка в UV2),
// затенение внутри кроны (цвет вершин R), просвет на солнце, ветер. Двусторонние, без сортировки (вырез по альфе).
render_mode cull_disabled, depth_draw_opaque;
#include "res://world/trees/tree_wind.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint = vec3(1.0);
uniform float translucency = 0.55;
uniform float ao_floor = 0.30;
uniform float cut = 0.45;
varying vec2 under;
varying float rnd;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 off = tree_wind(wp, COLOR.g, COLOR.b, 1.0);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(off, 0.0)).xyz;
	under = UV2;
	rnd = COLOR.b;
}

void fragment() {
	vec2 uv = FRONT_FACING ? UV : under;
	vec4 a = texture(atlas, uv);
	float ao = mix(ao_floor, 1.0, COLOR.r);
	vec3 c = a.rgb * tint * (0.90 + 0.20 * rnd);
	ALBEDO = c * ao;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ROUGHNESS = FRONT_FACING ? 0.50 : 0.78;
	SPECULAR = FRONT_FACING ? 0.45 : 0.25;
	BACKLIGHT = c * translucency * (0.4 + 0.6 * ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
}
