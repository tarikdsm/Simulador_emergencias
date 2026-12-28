shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, world_vertex_coords;

#include "forest_cutout.gdshaderinc"

// Reuse each distant tree's single quad. Reconstruct the ground from depth so
// the soft footprint follows slopes and stays attached across terrain LODs.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float shadow_limit = 430.;
uniform vec2 offset = vec2(.34, .38);
uniform float strength = 1.;
// Width below the trunk, slope tolerance and opacity of the near-ground shade.
uniform vec3 contact_profile = vec3(.27, .21, .40);
uniform vec2 fade_distance = vec2(1800., 3600.);
varying vec3 base;
varying vec2 extent;
varying float shade;
varying float fade;
varying flat vec3 projection_u;
varying flat vec3 projection_v;
varying flat vec3 page;

// Project just the footprint onto each camera axis. A square enclosing the
// entire tree costs many unnecessary depth reads at low grazing angles.
vec2 bounds(vec3 axis, float radius, float height, float extended) {
	float horizontal = length(axis.xz);
	float trunk = contact_profile.x * radius * horizontal + contact_profile.y * height * abs(axis.y);
	float center = -dot(offset, axis.xz) * height * extended;
	float spread = extended * (1.13 * radius * horizontal + .5 * height * abs(axis.y));
	return vec2(min(-trunk, center - spread), max(trunk, center + spread));
}

void vertex() {
	base = MODEL_MATRIX[3].xyz;
	float d = distance(base, CAMERA_POSITION_WORLD);
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	float canopy = INSTANCE_CUSTOM.x == 1. ? .36 : (INSTANCE_CUSTOM.x == 0. ? .50 : .57);
	vec2 growth = crown_shape(INSTANCE_CUSTOM) * width;
	extent = vec2(max(growth.x, growth.y) * canopy, height);
	shade = (1. - smoothstep(fade_distance.x, fade_distance.y, d)) * smoothstep(4., 11., d);
	fade = smoothstep(.74, 1.02, d / shadow_limit);
	if (shade > .0) {
		// Near a trunk the sun already casts a dynamic shadow. Cover only
		// the small contact patch to avoid shading the entire windshield.
		float extended = step(.0001, fade);
		if (extended > .0) {
			// Reproject the actual species seen from the sun. The nearest
			// of 48 fixed views suffices for the soft edge of a distant shadow.
			vec2 axis = MODEL_MATRIX[0].xz / width;
			mat2 spin = mat2(axis, vec2(-axis.y, axis.x));
			vec3 ray = vec3(0., .56, 0.);
			ray.xz = (offset * spin) * height / growth;
			ray = normalize(ray);
			vec3 u = normalize(vec3(ray.z + .000001, 0., -ray.x));
			vec3 v = cross(u, ray);
			u.xz = spin * (u.xz / growth);
			v.xz = spin * (v.xz / growth);
			v.y /= height;
			projection_u = u / FRAME;
			projection_v = v / FRAME;
			page.xy = tree_page(INSTANCE_CUSTOM.x, round(tree_angle(ray)));
			page.z = clamp(log2(.175 * d / width), 1.58, 3.65);
		}
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		vec2 horizontal = bounds(right, extent.x, height, extended);
		vec2 vertical = bounds(up, extent.x, height, extended);
		VERTEX = base + 1.04 * (mix(horizontal.x, horizontal.y, UV.x) * right
				+ mix(vertical.y, vertical.x, UV.y) * up);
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
	float contact = (1. - smoothstep(.0, contact_profile.x, length(relative.xz) / extent.x))
			* (1. - smoothstep(.06, contact_profile.y, abs(relative.y) / extent.y));
	float crown = .0;
	if (fade > .0001) {
		vec3 point = relative - vec3(0., .5 * extent.y, 0.);
		vec2 uv = vec2(dot(point, projection_u), dot(point, projection_v));
		float edge = 1. - smoothstep(.405, .5, max(abs(uv.x), abs(uv.y)));
		float leaves = textureLod(atlas, (page.xy + uv + .5) * TILE, page.z).a;
		crown = edge * smoothstep(.035, .78, leaves);
	}
	float vertical = 1. - smoothstep(.23, .52, abs(relative.y) / extent.y);
	ALBEDO = vec3(.012, .016, .022);
	ALPHA = max(contact_profile.z * contact, .68 * fade * strength * crown) * vertical * shade;
}
