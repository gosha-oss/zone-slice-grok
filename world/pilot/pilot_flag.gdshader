// Флаг на аттике: сине-жёлтое полотнище, видно с обеих сторон, лёгкая складка от ветра.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec3 top_col : source_color = vec3(0.0, 0.32, 0.65);
uniform vec3 bot_col : source_color = vec3(1.0, 0.82, 0.0);

void vertex() {
	float w = UV.x;
	VERTEX.z += sin(TIME * 2.3 + w * 7.0) * 0.07 * w;
}

void fragment() {
	ALBEDO = UV.y < 0.5 ? top_col : bot_col;
	ROUGHNESS = 0.9;
	float s = 0.85 + 0.15 * sin(UV.x * 18.0 + TIME * 2.3);
	ALBEDO *= s;
}
