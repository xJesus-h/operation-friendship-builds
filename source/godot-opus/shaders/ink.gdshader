// Comic ink pass (matches the original painted cutscene): full-screen quad, depth-based edge lines.
// Works in the Compatibility renderer (Windows + web). Drawn last (render_priority 127).
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float thickness = 1.0;
uniform float strength = 0.9;
uniform vec3 ink = vec3(0.03, 0.035, 0.05);
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }
float lin(vec2 uv, mat4 ip) {
	float d = texture(depth_tex, uv).r;
	vec4 v = ip * vec4(uv * 2.0 - 1.0, d * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}
void fragment() {
	vec2 px = thickness / VIEWPORT_SIZE;
	float c = lin(SCREEN_UV, INV_PROJECTION_MATRIX);
	float l = lin(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = lin(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = lin(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d = lin(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	// second-difference: catches silhouettes AND creases, ignores flat slopes
	float e = abs(l + r - 2.0 * c) + abs(u + d - 2.0 * c);
	float edge = smoothstep(0.035, 0.09, e / max(c, 0.1));
	float fade = 1.0 - smoothstep(14.0, 24.0, c);        // thin out in the distance
	ALBEDO = ink;
	ALPHA = edge * strength * fade;
}
