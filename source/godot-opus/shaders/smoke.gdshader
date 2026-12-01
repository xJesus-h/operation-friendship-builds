// Smoke puff: billboard, soft noise blob, dark grey, cel-stepped alpha. "fade" set per frame by the game.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float seed = 0.0;
uniform float fade = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 c = UV - 0.5;
	float n = vnoise(UV * 3.0 + vec2(seed, TIME * 0.2)) * 0.6 + vnoise(UV * 7.0 - TIME * 0.15) * 0.4;
	float d = length(c) * 2.0 + (n - 0.5) * 0.7;
	float a = step(d, 0.75) * 0.45 + step(d, 0.45) * 0.25;
	ALBEDO = mix(vec3(0.10, 0.10, 0.11), vec3(0.22, 0.2, 0.2), step(0.55, n));
	ALPHA = a * fade;
}
