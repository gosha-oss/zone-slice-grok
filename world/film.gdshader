shader_type canvas_item;
// «Плёнка» поверх 3D-кадра: мелкое зерно (сильнее в тенях и полутонах) и мягкое затемнение к углам.
uniform sampler2D scr : hint_screen_texture, filter_nearest;
uniform float grain = 0.03;
uniform float vignette = 0.2;

void fragment() {
	vec3 c = textureLod(scr, SCREEN_UV, 0.0).rgb;
	vec2 g = floor(FRAGCOORD.xy) + fract(TIME * 7.13) * vec2(97.3, 61.7);
	float n = fract(sin(dot(g, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c += n * grain * (1.0 - lum * 0.6);
	vec2 d = SCREEN_UV - 0.5;
	d.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	c *= 1.0 - vignette * smoothstep(0.35, 0.95, length(d) * 1.25);
	COLOR = vec4(c, 1.0);
}
