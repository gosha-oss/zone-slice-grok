shader_type spatial;
// Кора ствола и веток: плитка коры, затенение в кроне (цвет вершин R), ветер как у листьев.
#include "res://world/trees/tree_wind.gdshaderinc"

uniform sampler2D bark_alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bark_nrm : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float lime_h = 0.0;      // побелка низа ствола, м (0 — нет)
varying float hgt;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 off = tree_wind(wp, COLOR.g, COLOR.b, 0.0);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(off, 0.0)).xyz;
	hgt = VERTEX.y;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 c = texture(bark_alb, uv).rgb * tint;
	float lime = lime_h > 0.0 ? 1.0 - smoothstep(lime_h - 0.04, lime_h + 0.03, hgt) : 0.0;
	c = mix(c, vec3(0.86, 0.86, 0.83) * (0.75 + 0.25 * texture(bark_alb, uv * 1.7).r), lime * 0.9);
	float ao = mix(0.35, 1.0, COLOR.r);
	ALBEDO = c * ao;
	NORMAL_MAP = texture(bark_nrm, uv).rgb;
	NORMAL_MAP_DEPTH = 1.4;
	ROUGHNESS = 0.92;
	AO = ao;
}
