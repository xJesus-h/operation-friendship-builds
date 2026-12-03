// Walls / floor / ceiling: flat cel colour (owner's art rule: flat fills, no photo/PBR textures).
// diffuse_toon gives the hard light/shadow band; a little emission keeps the fill readable in the dark.
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec4 base : source_color = vec4(0.36, 0.55, 0.58, 1.0);
uniform float streaks = 1.0;   // kept so existing callers still set it; no grime is drawn
void fragment() {
	ALBEDO = base.rgb;
	EMISSION = base.rgb * 0.25;
}
