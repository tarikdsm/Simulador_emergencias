// Matching coverage across neighbouring LODs without transparent passes.
// Overlap is inside the old draw range so the CPU tile budget stays fixed.
const float FADE_IN = .84;

float lod_blend(float distance_ratio) {
	return smoothstep(FADE_IN, 1., distance_ratio);
}

float lod_mask(vec2 pixel, vec2 bounds) {
	// Interleaved gradient noise, stable at each screen pixel.
	float value = fract(52.982 * fract(dot(floor(pixel), vec2(.06711056, .00583715))));
	return step(bounds.x, value) * (1. - step(bounds.y, value));
}
