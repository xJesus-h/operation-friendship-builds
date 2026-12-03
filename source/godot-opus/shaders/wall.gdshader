// Walls / floor / ceiling: the cutscene's painted crops, graded darker and dirtied up with hard-edged
// (cel) grime: stain patches, dirt + waterline at the wall base, rust streaks from the top, soot on the ceiling.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform vec4 base : source_color = vec4(0.36, 0.55, 0.58, 1.0);
uniform float streaks = 1.0;
uniform float grade = 0.7;   // overall darkness of the painting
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
	vec3 c;
	vec2 st;
	bool flat_face = abs(wnrm.y) > 0.5;
	if (flat_face) {
		st = wpos.xz;
		c = texture(paint, mirror_uv(wpos.xz / 2.4)).rgb;              // floor / ceiling
	} else {
		st = vec2(abs(wnrm.x) > 0.5 ? wpos.z : wpos.x, wpos.y);
		float v = clamp(1.0 - wpos.y / 3.0, 0.0, 1.0);                  // whole wall height = whole crop
		c = texture(paint, vec2(mirror_uv(vec2(st.x / 2.2, 0.0)).x, v)).rgb;
	}
	c *= mix(1.0, 0.62, step(0.6, fbm(st * 0.8)));                     // big stain patches
	c *= mix(1.0, 0.82, step(0.62, fbm(st * 3.1 + 7.0)));              // small grime flecks
	c *= 0.9 + 0.1 * vnoise(st * 22.0);                                 // grit
	if (flat_face) {
		if (wnrm.y < 0.0) c *= mix(0.75, 0.5, step(0.5, fbm(st * 0.5 + 3.0)));   // soot on the ceiling
	} else {
		float h = wpos.y;
		float dirt = 1.0 - step(0.42 + fbm(vec2(st.x * 2.0, 1.0)) * 0.4, h);   // ragged dirt line at the base
		c = mix(c, c * vec3(0.42, 0.36, 0.28), dirt * 0.85);
		c *= 1.0 - 0.35 * step(0.3, h) * step(h, 0.36);                        // waterline band
		float lane = step(0.7, vnoise(vec2(st.x * 4.5, 3.0)));                 // rust streaks running down
		float len = 0.5 + vnoise(vec2(st.x * 9.0, 1.0)) * 1.6;
		c = mix(c, c * vec3(0.8, 0.45, 0.28), lane * step(3.0 - len, h) * streaks * 0.75);
	}
	c *= grade;
	ALBEDO = c;
	EMISSION = c * 0.32;            // the painting already has its light baked in
}
