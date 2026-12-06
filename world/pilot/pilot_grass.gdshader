shader_type spatial;
// Живая трава пучками (MultiMesh). INSTANCE_CUSTOM: x — полоса атласа (0 подстрижен, 1 длиннее), y — оттенок, z — фаза.
// Вдали пучки плавно опускаются в землю (far), освещение — как у земли (нормаль вверх), низ темнее.
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D tufts : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float far = 55.0;
uniform vec3 tint_a = vec3(0.64, 1.00, 0.50);     // свежая
uniform vec3 tint_b = vec3(0.80, 0.98, 0.58);     // посуше
uniform float wind = 1.0;
varying float band;
varying float shade;
varying float hue;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float top = 1.0 - UV.y;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float grow = 1.0 - smoothstep(far * 0.55, far, dist);
	VERTEX.y *= grow;
	float t = TIME;
	float ph = INSTANCE_CUSTOM.z * 6.28;
	vec2 sway = vec2(sin(t * 1.3 + wp.x * 0.35 + wp.z * 0.21 + ph), cos(t * 1.1 + wp.z * 0.3 + ph)) * 0.018 * top * wind;
	VERTEX.xz += (inverse(mat3(MODEL_MATRIX)) * vec3(sway.x, 0.0, sway.y)).xz;
	NORMAL = (inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	band = INSTANCE_CUSTOM.x;
	hue = INSTANCE_CUSTOM.y;
	shade = top;
}

void fragment() {
	vec2 uv = vec2(UV.x, (band > 0.5 ? 0.5 : 0.0) + clamp(UV.y, 0.01, 0.99) * 0.5);
	vec4 c = texture(tufts, uv);
	vec3 tint = mix(tint_a, tint_b, hue * 0.7);
	ALBEDO = c.rgb * tint * mix(0.55, 1.0, shade);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * tint * 0.25;
}
