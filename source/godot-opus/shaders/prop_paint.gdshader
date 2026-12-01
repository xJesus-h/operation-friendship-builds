// Props painted with a crop of the cutscene: world-space triplanar (no UVs needed), mirrored tiling,
// toon-lit but mostly carrying the painting's own baked light (like the walls).
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_enable;
uniform float scale = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
vec2 mirror_uv(vec2 uv) { return abs(fract(uv * 0.5) * 2.0 - 1.0); }
void fragment() {
	vec3 b = pow(abs(wnrm), vec3(4.0));
	b /= (b.x + b.y + b.z);
	vec3 p = wpos * scale;
	vec3 c = texture(paint, mirror_uv(p.zy)).rgb * b.x + texture(paint, mirror_uv(p.xz)).rgb * b.y + texture(paint, mirror_uv(p.xy)).rgb * b.z;
	c *= tint.rgb;
	ALBEDO = c * 0.75;
	EMISSION = c * 0.3;
}
