// Gate stone aged to sit in the facility: weathering patches, grit, soot/grime climbing from the
// floor and smoke-darkened tops. Toon lit, hard-stepped like the rest.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform vec4 base : source_color = vec4(0.56, 0.56, 0.55, 1.0);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 st = vec2(wpos.z + wpos.x * 0.7, wpos.y);
	float n = fbm(st * 2.5);
	vec3 c = base.rgb * mix(1.0, 0.84, step(0.6, fbm(st * 7.0 + 5.0)));   // small weathering pits
	c *= 0.84 + 0.16 * vnoise(st * 16.0);                         // grit
	float soot = 1.0 - step(0.35 + n * 0.9, wpos.y);               // grime climbing from the base
	c = mix(c, c * vec3(0.4, 0.37, 0.33), soot * 0.8);
	c *= 1.0 - 0.22 * step(2.6 + n * 0.3, wpos.y);                 // smoke-darkened lintel top
	ALBEDO = c;
}
