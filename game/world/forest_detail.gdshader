shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "forest_cutout.gdshaderinc"

uniform sampler2D foliage : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 ranges = vec2(160., 650.);
uniform bool detailed = false;

varying vec3 tint;
varying vec3 smooth_normal;
varying flat vec2 coverage;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float d = distance(base, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	vec2 limits = ranges * INSTANCE_CUSTOM.z;
	// All shadows use the lighter 3D mesh, including shadows of detailed trees.
	bool active = detailed ? d < limits.x : ((IN_SHADOW_PASS || d >= FADE_IN * limits.x) && d < limits.y);
	coverage = vec2(0., 1.);
	if (!IN_SHADOW_PASS) {
		float near_blend = lod_blend(d / limits.x);
		coverage = detailed ? vec2(near_blend, 1.) : vec2(lod_blend(d / limits.y), near_blend);
	}
	if (!active) {
		VERTEX = vec3(0.);
	} else {
		float sway = sin(TIME * 1.53 + base.x * .093 + base.z * .047);
		float gust = sin(TIME * 2.77 + INSTANCE_CUSTOM.w * TAU);
		VERTEX.xz += vec2(.0046, .002) * (sway + .37 * gust) * VERTEX.y * VERTEX.y;
	}
	float variation = INSTANCE_CUSTOM.w - .5;
	float ambient = mix(.30, 1., smoothstep(.0, .8, VERTEX.y));
	if (UV.x > .75) {
		ambient = mix(.26, 1.22, smoothstep(0., .31, VERTEX.y));
	}
	tint = vec3(1. + .32 * variation, .98, 1. - .27 * variation) * INSTANCE_CUSTOM.y * COLOR.r * ambient;
	smooth_normal = MODELVIEW_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec4 sample_color = texture(foliage, UV);
	ALPHA = sample_color.a * lod_mask(FRAGCOORD.xy, coverage);
	ALPHA_SCISSOR_THRESHOLD = .32;
	ALBEDO = sample_color.rgb * tint;
	// Cards share their crown's rounded normals on both sides.
	NORMAL = normalize(smooth_normal);
	ROUGHNESS = .93;
	if (UV.x < .75) {
		BACKLIGHT = ALBEDO * .32;
	}
}
