shader_type spatial;
// Кустики бегонии и сорняки газона (MultiMesh): листья и цветки из атласа.
// COLOR.r — тень внутри кустика, COLOR.g — 1 у цветка. INSTANCE_CUSTOM.x = 1 — коралловые цветки
// (в атласе строка коралловых сразу под красными), .y — оттенок листвы, .z = 1 — сорт с бронзовыми листьями.
// Вдали кустики «садятся» в землю.
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float far = 38.0;
uniform float gloss = 0.5;
uniform vec3 mul = vec3(1.0);        // общий множитель цвета (сорняки чуть темнее фото листа — в траве они в тени травинок)
varying float flower;
varying float ao;
varying float coral;
varying float hue;
varying float bronze;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	VERTEX *= 1.0 - smoothstep(far * 0.75, far, dist);
	float t = TIME;
	VERTEX.xz += vec2(sin(t * 2.1 + wp.x * 3.1), cos(t * 1.7 + wp.z * 2.7)) * 0.004 * clamp(VERTEX.y / 0.15, 0.0, 1.0);
	flower = COLOR.g;
	ao = COLOR.r;
	coral = INSTANCE_CUSTOM.x;
	hue = INSTANCE_CUSTOM.y;
	bronze = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec2 uv = UV;
	if (flower > 0.5 && coral > 0.5) uv.y += 0.125;
	vec4 c = texture(atlas, uv);
	vec3 col = c.rgb;
	if (flower < 0.5) {
		col *= mix(vec3(0.92, 0.96, 0.88), vec3(1.05, 1.02, 0.95), hue);
		// бронзовый сорт: тот же рисунок листа, но красно-коричневый, темнее
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, l * vec3(1.55, 0.72, 0.52), bronze);
	} else if (coral < 0.5) {
		col *= mix(vec3(0.80, 0.66, 0.70), vec3(0.90, 0.78, 0.80), hue);   // красный глубже, не «чистый экранный»
	}
	ALBEDO = col * mul * mix(0.42, 1.0, ao);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = flower > 0.5 ? 0.7 : mix(0.88, 0.32, gloss);
	SPECULAR = flower > 0.5 ? 0.3 : mix(0.18, 0.6, gloss);
	BACKLIGHT = col * (flower > 0.5 ? 0.5 : 0.25);
}
