// SPDX-License-Identifier: GPL-3.0-only
// Fine material detail in part space. Skin grain remains fixed when the
// aircraft turns, and the mip chain averages it at orbit-camera distances.
shader_type spatial;
render_mode cull_disabled;

#include "res://aircraft/structure.gdshaderinc"
#include "res://aircraft/frame.gdshaderinc"
#include "res://aircraft/impact.gdshaderinc"
#include "res://aircraft/wing_markings.gdshaderinc"

instance uniform vec2 lining;
uniform sampler2D paint : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tone : source_color;
uniform float roughness;
uniform float metal;
uniform bool vertex_tint;
uniform int finish;
uniform float glow;
varying vec2 uv_detail;
varying vec3 axis;

void vertex() {
	// Tuck the two lower flanges of the glare shield inside the door skin.
	if (lining.x > .48 && abs(VERTEX.x) > .51 && VERTEX.y < .015) {
		VERTEX.x -= sign(VERTEX.x) * .018 * smoothstep(-.015,.086,-VERTEX.y);
	}
	vec3 rest = VERTEX;
	vec3 normal_rest = NORMAL;
	uv_detail = vec2(VERTEX.x + VERTEX.z * 0.68, VERTEX.y + VERTEX.z * 0.82);
	local = VERTEX - strike.xyz;
	crushed = 0.;
	if (mount.w > .5) {
		flex_wing(VERTEX, NORMAL);
	} else if (mount.w < -.5) {
		flex_frame(VERTEX, NORMAL);
	}
	if (strike.w > 0.) {
		crushed = crumple(VERTEX, NORMAL);
	}
	// Let only the side rails, glare shield and outlying seat cushions
	// follow the distorted cabin. Centre dials and controls stay aligned.
	if (lining.x > .0 && (strike.w > .0 || mount.w < -.5)) {
		vec2 w = smoothstep(lining, lining + vec2(.023,.182), abs(rest.xz));
		float edge = max(w.x, w.y);
		VERTEX = mix(rest, VERTEX, edge);
		NORMAL = normalize(mix(normal_rest, NORMAL, edge));
		crushed = 0.;
	}
	vec3 up = abs(NORMAL.y) > .97 ? vec3(1.,0.,0.) : vec3(0.,1.,0.);
	axis = MODELVIEW_NORMAL_MATRIX * normalize(cross(NORMAL, up));
}

void fragment() {
	vec2 atlas = (mount.w > .5 && finish == 0) ? wing_markings(UV) : UV;
	vec3 dye = tone.rgb * texture(paint, atlas).rgb;
	if (vertex_tint) {
		dye *= COLOR.rgb;
	}
	float tile = finish == 0 ? 1.18 : 2.83;
	vec3 field = texture(detail_map, uv_detail * tile).rgb - 0.5;
	float detail = field.r * 1.32 + field.g * .42 + field.b * .19;
	float relief = 0.0;
	float contrast = 0.0;
	float sheen = 0.0;
	vec3 tint = vec3(1.0);
	if (finish == 0) {
		// Pearl enamel over metal with a thin, smooth clear topcoat.
		relief = .013;
		contrast = .049;
		sheen = .38;
		tint = vec3(1.01, 1.016, 1.012);
	} else if (finish == 1) {
		// Moulded instrument housings.
		relief = .085;
		contrast = .21;
		sheen = .085;
		tint = vec3(1.16, 1.028, .92);
	} else if (finish == 2) {
		// Upholstery and the glare shield have a coarser, matte pebbled finish.
		relief = .148;
		contrast = .39;
		tint = vec3(1.12, 1.0, .91);
	} else {
		relief = .024;
		contrast = .062;
		sheen = .2;
	}
	vec3 tx = normalize(axis);
	vec3 ty = cross(NORMAL,tx);
	NORMAL = normalize(NORMAL + (tx * field.r + ty * field.g) * relief);
	ALBEDO = max(vec3(.0), dye * tint * (1. + detail * contrast));
	METALLIC = metal;
	ROUGHNESS = clamp(roughness + detail * (0.032 + relief), .12, 1.);
	CLEARCOAT = sheen;
	CLEARCOAT_ROUGHNESS = .205;
	if (crushed > .02) {
		scuff(ALBEDO, ROUGHNESS, METALLIC, NORMAL, CLEARCOAT, VERTEX, field);
	}
	if (soil.w != .0 && lining.x == .0) {
		contamination(ALBEDO, ROUGHNESS, METALLIC, NORMAL, CLEARCOAT, field, tx, ty);
	}
	EMISSION = dye * glow * (1. - crushed);
}
