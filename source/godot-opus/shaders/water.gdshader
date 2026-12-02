// Flood water: dark teal, moving ripples, cel-banded highlights, brighter at grazing angles
// (fake reflection — the compatibility renderer has no screen-space reflections).
shader_type spatial;
render_mode blend_mix, diffuse_toon, specular_toon, cull_disabled, depth_draw_opaque;
#include "res://shaders/noise.gdshaderinc"
uniform vec4 deep : source_color = vec4(0.075, 0.09, 0.065, 0.92);
uniform vec4 shallow : source_color = vec4(0.11, 0.13, 0.09, 0.92);
uniform vec4 glint : source_color = vec4(0.85, 0.9, 0.82, 1.0);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float w = sin(p.x * 3.1 + t * 1.4) * 0.45 + sin(p.y * 4.3 - t * 1.1) * 0.35 + vnoise(p * 2.0 + vec2(t * 0.3, -t * 0.2)) * 0.6;
	vec3 n = normalize(vec3(cos(p.x * 3.1 + t * 1.4) * 0.18 + (vnoise(p * 3.0 + t * 0.4) - 0.5) * 0.25, 1.0,
		cos(p.y * 4.3 - t * 1.1) * 0.16 + (vnoise(p * 3.0 - t * 0.35) - 0.5) * 0.25));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep.rgb, shallow.rgb, step(0.55, w * 0.5 + 0.5));          // two-tone cel water
	float rings = step(0.93, sin(w * 7.0 - t * 2.0) * 0.5 + 0.5);              // moving ripple lines
	EMISSION = glint.rgb * (rings * 0.07 + step(0.6, fres) * 0.18);
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
	ALPHA = mix(deep.a, 0.97, fres);
}
