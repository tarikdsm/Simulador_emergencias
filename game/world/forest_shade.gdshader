shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, world_vertex_coords;

// Reuse each distant tree's single quad. Reconstruct the ground from depth so
// the soft footprint follows slopes and stays attached across terrain LODs.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float shadow_limit = 430.;
varying vec3 base;
varying vec2 extent;
varying float shade;
varying float fade;

void vertex() {
	base = MODEL_MATRIX[3].xyz;
	float d = distance(base, CAMERA_POSITION_WORLD);
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	float canopy = INSTANCE_CUSTOM.x == 1. ? .26 : .4;
	extent = vec2(width * canopy, height);
	shade = (1. - smoothstep(1800., 3600., d)) * smoothstep(4., 11., d);
	fade = smoothstep(.75, 1.1, d / shadow_limit);
	if (shade > .0) {
		// Near a trunk the sun already casts a dynamic shadow. Cover only
		// the small contact patch to avoid shading the entire windshield.
		float extended = step(.0001, fade);
		float size = mix(1.6 * extent.x, 1.5 * height + 2. * extent.x, extended);
		VERTEX = base - vec3(.17, .0, .19) * height * extended
			+ size * ((UV.x - .5) * INV_VIEW_MATRIX[0].xyz + (.5 - UV.y) * INV_VIEW_MATRIX[1].xyz);
	} else {
		VERTEX = base;
	}
}

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, .0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2. - 1.;
	#else
		vec3 ndc = vec3(SCREEN_UV * 2. - 1., depth);
	#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.);
	vec3 relative = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.)).xyz - base;
	float contact = 1. - smoothstep(.0, .60, length(relative.xz) / extent.x);
	vec2 projected = relative.xz + vec2(.34, .38) * extent.y;
	float crown = 1. - smoothstep(.28, 1.13, length(projected) / extent.x);
	float vertical = 1. - smoothstep(.21, .50, abs(relative.y) / extent.y);
	ALBEDO = vec3(.012, .016, .022);
	ALPHA = max(.40 * contact, .56 * fade * crown) * vertical * shade;
}
