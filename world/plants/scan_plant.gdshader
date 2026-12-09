shader_type spatial;
// Растения-фотосканы (Poly Haven, CC0): карточки и листья с вырезкой по альфе, нормали и шероховатость из скана.
// Своя доля: оттенок на экземпляр (INSTANCE_CUSTOM.x), ветер по высоте над землёй, нормали чуть к небу —
// чтобы мелкие растения светились так же, как газон вокруг (иначе карточки «вспыхивают» по краям).
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap;
uniform float alpha_cut = 0.4;
uniform vec3 tint = vec3(1.0);
uniform float tint_var = 0.12;
uniform float h_ref = 0.12;            // высота, на которой ветер качает в полную силу, м
uniform float sway_m = 0.012;
uniform float wind = 1.0;
uniform float up_normal = 0.45;        // насколько нормали тянуть к небу
uniform float spec = 0.35;
uniform float trans = 0.35;            // просвет листа против солнца
varying float vr;

void vertex() {
	vr = INSTANCE_CUSTOM.x;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = clamp(VERTEX.y / h_ref, 0.0, 1.0);
	k *= k;
	vec2 sw = vec2(sin(TIME * 1.9 + wp.x * 2.3 + wp.z), cos(TIME * 1.5 + wp.z * 2.1 + wp.x * 0.7)) * sway_m * k * wind;
	VERTEX.xz += sw;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), up_normal));
}

void fragment() {
	vec4 a = texture(alb, UV);
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	vec3 c = a.rgb * tint * mix(1.0 - tint_var, 1.0 + tint_var, vr);
	ALBEDO = c;
	NORMAL_MAP = texture(nrm, UV).rgb;
	vec3 o = texture(orm, UV).rgb;
	AO = o.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = o.g;
	SPECULAR = spec;
	BACKLIGHT = c * trans;
}
