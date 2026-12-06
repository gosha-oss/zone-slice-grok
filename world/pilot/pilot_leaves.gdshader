// Листва деревьев пилота: карточки-ветки с вырезкой (альфа-отсечение), видны с двух сторон,
// свет насквозь (как у настоящих листьев на солнце), лёгкое качание ветром — тем сильнее, чем выше.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D leaf : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(0.92, 0.98, 0.86);
uniform float cut = 0.45;
uniform float wind = 1.0;
uniform vec3 back_col : source_color = vec3(0.55, 0.65, 0.22);

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y - 2.5, 0.0);
	float t = TIME * 1.3 + wp.x * 0.35 + wp.z * 0.27;
	VERTEX.x += sin(t) * 0.035 * h * wind;
	VERTEX.z += cos(t * 0.8) * 0.03 * h * wind;
	VERTEX.y += sin(t * 2.3 + VERTEX.x * 3.0) * 0.012 * h * wind;
}

void fragment() {
	vec4 c = texture(leaf, UV);
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ROUGHNESS = 0.65;
	SPECULAR = 0.35;
	BACKLIGHT = back_col * 0.6;
	// одна сторона нормали на обе стороны карточки: крона светится как объём, без тёмных «изнанок»
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
