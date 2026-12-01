// Cartoon flame: y-axis billboard, scrolling noise shape, hard cel colour bands (red / orange / yellow).
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, shadows_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform float seed = 0.0;
void vertex() {
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = cross(right, vec3(0.0, 1.0, 0.0));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sx, 0.0), vec4(0.0, sy, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);            // 0 = base
	float t = TIME * 2.2 + seed * 7.3;
	float n = vnoise(vec2(uv.x * 4.0 + seed, uv.y * 3.5 - t)) * 0.6 + vnoise(vec2(uv.x * 9.0, uv.y * 7.0 - t * 1.6)) * 0.4;
	float width = mix(0.48, 0.04, uv.y);
	float shape = 1.0 - abs(uv.x - 0.5) / width - uv.y * 0.35 + (n - 0.5) * 1.1 * uv.y;
	if (shape < 0.0) discard;
	vec3 col = vec3(0.85, 0.16, 0.03);
	col = mix(col, vec3(1.0, 0.52, 0.08), step(0.28, shape));
	col = mix(col, vec3(1.0, 0.9, 0.45), step(0.55, shape));
	ALBEDO = col;
	ALPHA = 0.95;
}
