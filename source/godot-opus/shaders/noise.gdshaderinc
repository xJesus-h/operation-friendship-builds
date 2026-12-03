// Shared value noise for the V5 shaders.
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
// three-octave value noise for grime / stains
float fbm(vec2 p) { return vnoise(p) * 0.55 + vnoise(p * 2.3 + 17.0) * 0.3 + vnoise(p * 5.1 + 41.0) * 0.15; }
