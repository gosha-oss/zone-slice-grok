shader_type spatial;
// Кустики бегонии (MultiMesh): листья и цветки из атласа, блестящие листья, цветки чуть светятся на просвет.
// COLOR.r — тень внутри кустика, COLOR.g — 1 у цветка. Вдали кустики «садятся» в клумбу.
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float far = 38.0;
varying float flower;
varying float ao;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	VERTEX *= 1.0 - smoothstep(far * 0.6, far, dist);
	float t = TIME;
	VERTEX.xz += vec2(sin(t * 2.1 + wp.x * 3.1), cos(t * 1.7 + wp.z * 2.7)) * 0.004 * VERTEX.y / 0.15;
	flower = COLOR.g;
	ao = COLOR.r;
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ALBEDO = c.rgb * mix(0.45, 1.0, ao) * (flower > 0.5 ? 1.0 : 0.92);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = flower > 0.5 ? 0.7 : 0.38;
	SPECULAR = flower > 0.5 ? 0.3 : 0.55;
	BACKLIGHT = c.rgb * (flower > 0.5 ? 0.5 : 0.3);
}
