// Walls / floor / ceiling: toon lit, flat colour with grime patches, a dark waterline band,
// rust streaks running down from the top and lighter paint scuffs. All hard-stepped (cel), no textures.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform vec4 base : source_color = vec4(0.36, 0.55, 0.58, 1.0);
uniform float streaks = 1.0;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_enable;   // crop of the cutscene frame
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
// mirrored tiling so the painted crop has no hard seams
vec2 mirror_uv(vec2 uv) { return abs(fract(uv * 0.5) * 2.0 - 1.0); }
void fragment() {
	vec3 paint_col;
	if (abs(wnrm.y) > 0.5) {
		paint_col = texture(paint, mirror_uv(wpos.xz / 2.4)).rgb;              // floor / ceiling
	} else {
		float u = (abs(wnrm.x) > 0.5 ? wpos.z : wpos.x) / 2.2;
		float v = clamp(1.0 - wpos.y / 3.0, 0.0, 1.0);                       // whole wall height = whole crop
		paint_col = texture(paint, vec2(mirror_uv(vec2(u, 0.0)).x, v)).rgb;
	}
	ALBEDO = paint_col * 0.8;
	EMISSION = paint_col * 0.32;            // the painting already has its light baked in
}
