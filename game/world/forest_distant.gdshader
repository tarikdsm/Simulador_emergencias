shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;

#include "forest_cutout.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normals : filter_linear_mipmap, repeat_disable;
uniform float begin_distance = 650.;
uniform float end_distance = 6500.;
// Projected mip size, opacity cut, lower and upper crown irradiance.
uniform vec4 canopy = vec4(.55, .36, .65, 1.07);
// RGB tint range and brightness at long range.
uniform vec4 far_color = vec4(.32, .0, -.27, 1.);

const vec2 TILE = vec2(1. / 16., 1. / 12.);
varying vec2 view_uv;
varying flat vec2 neighbour;
varying flat vec2 blend;
varying flat vec2 axis;
varying flat vec2 coverage;
varying flat vec3 tint;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float d = distance(base, CAMERA_POSITION_WORLD) / INSTANCE_CUSTOM.z;
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	vec3 center = base + vec3(0., .5 * height, 0.);
	NORMAL = vec3(0., 1., 0.);
	if (d < begin_distance * FADE_IN || d >= end_distance) {
		VERTEX = center;
	} else {
		vec3 eye = normalize(CAMERA_POSITION_WORLD - center);
		vec3 right = normalize(vec3(eye.z + .000001, 0., -eye.x));
		vec3 up = cross(eye, right);
		// A scaled tree has a different apparent pitch from the normalized
		// geometry in the atlas. Project both of its axes onto the card.
		vec2 elevation = vec2(height * length(eye.xz), width * eye.y);
		VERTEX = center + 1.52 * ((UV.x - .5) * right * width + (.5 - UV.y) * up * length(elevation));
		axis = MODEL_MATRIX[0].xz / width;
		float yaw = atan(dot(eye.xz, axis), dot(eye.xz, vec2(-axis.y, axis.x)) + .000001);
		float col = fract(yaw / TAU) * 8.;
		float row = clamp(1. + atan(elevation.y, elevation.x) * (8. / PI), 0., 5.);
		float kind = INSTANCE_CUSTOM.x;
		vec2 tile = vec2(mod(kind, 2.) * 8. + floor(col), floor(kind * .5) * 6. + floor(row));
		view_uv = (tile + UV) * TILE;
		neighbour = vec2(col >= 7. ? -7. : 1., row >= 5. ? 0. : 1.) * TILE;
		blend = smoothstep(vec2(.08), vec2(.92), fract(vec2(col, row)));
		coverage = vec2(smoothstep(.90, 1., d / end_distance), lod_blend(d / begin_distance));
		float variation = INSTANCE_CUSTOM.w - .5;
		vec3 hue = vec3(.32, .0, -.27);
		float gain = INSTANCE_CUSTOM.y;
		// Keep the same hues as the detailed mesh through the LOD crossfade.
		// Tiny canopies need less direct light after their normals average out.
		if (far_color.w < 1.) {
			float distance_mix = smoothstep(begin_distance, 1750., d);
			hue = mix(hue, far_color.rgb, distance_mix);
			gain *= mix(1., far_color.w, distance_mix);
		}
		tint = (vec3(1., .98, 1.) + hue * variation) * gain;
	}
}

// Orient the baked normals with the same yaw as the 3D branches. Keep the
// light response under changing weather instead of storing a sunlit colour.
void fragment() {
	vec2 p = view_uv;
	vec2 x = vec2(neighbour.x, 0.);
	vec2 y = vec2(0., neighbour.y);
	vec4 weights = vec4(vec2(1. - blend.x, blend.x) * (1. - blend.y),
			vec2(1. - blend.x, blend.x) * blend.y);
	// Limit mip footprints to one view, including the smallest visible trees.
	vec2 dx = clamp(dFdx(view_uv) * canopy.x, -TILE * .125, TILE * .125);
	vec2 dy = clamp(dFdy(view_uv) * canopy.x, -TILE * .125, TILE * .125);
	vec4 a = textureGrad(atlas, p, dx, dy);
	vec4 b = textureGrad(atlas, p + x, dx, dy);
	vec4 c = textureGrad(atlas, p + y, dx, dy);
	vec4 e = textureGrad(atlas, p + x + y, dx, dy);
	weights *= vec4(a.a, b.a, c.a, e.a);
	float opacity = dot(weights, vec4(1.));
	ALPHA = opacity * lod_mask(FRAGCOORD.xy, coverage);
	ALPHA_SCISSOR_THRESHOLD = canopy.y;
	weights /= max(.001, opacity);
	vec3 albedo = a.rgb * weights.x + b.rgb * weights.y + c.rgb * weights.z + e.rgb * weights.w;
	vec3 n = textureGrad(normals, p, dx, dy).rgb * weights.x
			+ textureGrad(normals, p + x, dx, dy).rgb * weights.y
			+ textureGrad(normals, p + y, dx, dy).rgb * weights.z
			+ textureGrad(normals, p + x + y, dx, dy).rgb * weights.w;
	n = 2. * n - 1.;
	n.xz = mat2(axis, vec2(-axis.y, axis.x)) * n.xz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	// Keep the lower canopy in shade when many leaf normals share a mip texel.
	ALBEDO = albedo * tint * mix(canopy.z, canopy.w, smoothstep(.35, .69, 1. - UV.y));
	ROUGHNESS = .93;
	BACKLIGHT = ALBEDO * .32;
}
