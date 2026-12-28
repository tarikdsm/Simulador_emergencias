// Matching coverage across neighbouring LODs without transparent passes.
// Overlap is inside the old draw range so the CPU tile budget stays fixed.
const float FADE_IN = .76;
const vec2 TILE = vec2(1. / 16., 1. / 12.);
const float FRAME = 1.52;

// A tree can grow towards a gap in the canopy. Keep its two horizontal
// radii in sync in the branch mesh, the distant projection and its shadow.
vec2 crown_shape(vec4 state) {
	vec2 seed = fract(state.w * vec2(7.61, 13.83) + state.z * vec2(2.75, .36));
	return .82 + .46 * seed;
}

vec2 tree_angle(vec3 ray) {
	float yaw = atan(ray.x, ray.z + .000001);
	float pitch = atan(ray.y, length(ray.xz));
	return vec2(fract(yaw / TAU) * 8., clamp(1. + pitch * (8. / PI), 0., 5.));
}

vec2 tree_page(float kind, vec2 angle) {
	return vec2(mod(kind, 2.) * 8., floor(kind * .5) * 6.) + vec2(mod(angle.x, 8.), angle.y);
}

float lod_blend(float distance_ratio) {
	return smoothstep(FADE_IN, 1., distance_ratio);
}

float lod_mask(vec2 pixel, vec2 bounds) {
	// Balance each 2 x 2 block and randomize its phase. Adjacent levels
	// still select complementary pixels even when TAA is off in the cabin.
	vec2 block = fract(floor(pixel * .5) * vec2(.1031, .1223));
	block += dot(block, block.yx + 21.17);
	float phase = fract((block.x + block.y) * block.y);
	float value = fract(phase + dot(mod(floor(pixel), 2.), vec2(.5, .75)));
	return step(bounds.x, value) * (1. - step(bounds.y, value));
}
