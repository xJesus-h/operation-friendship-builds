// Tired teal glow on the gate: dimmed, slow breathing plus random dropouts (per piece, from world z).
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec4 col : source_color = vec4(0.2, 0.95, 0.9, 1.0);
uniform float energy = 1.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz; }
void fragment() {
	float seed = wpos.z * 3.7 + wpos.y * 1.3;
	float f = 0.78 + 0.22 * sin(TIME * 2.3 + seed);
	float drop = step(0.92, fract(sin(floor(TIME * 8.0) + seed * 12.9898) * 43758.5453));
	ALBEDO = col.rgb * 0.3;
	EMISSION = col.rgb * energy * f * (1.0 - drop * 0.75);
}
