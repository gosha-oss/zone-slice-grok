shader_type spatial;
// Мелочь газона из настоящей геометрии с цветом в вершинах: пучки недокошенной травы у края, головки клевера,
// одуванчики, «пушки». COLOR.rgb — цвет (sRGB), COLOR.a — 0 у земли … 1 на кончике (качается ветром).
render_mode cull_disabled, depth_draw_opaque;

uniform float rough = 0.8;
uniform float spec = 0.35;
uniform float wind = 1.0;
uniform float sway_m = 0.012;
varying vec3 col;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	float k = COLOR.a * COLOR.a;
	VERTEX.xz += vec2(sin(t * 1.9 + wp.x * 2.3 + wp.z), cos(t * 1.5 + wp.z * 2.1 + wp.x * 0.7)) * sway_m * k * wind;
	col = pow(COLOR.rgb, vec3(2.2)) * mix(0.88, 1.12, INSTANCE_CUSTOM.x);
}

void fragment() {
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = col * 0.35;
}
