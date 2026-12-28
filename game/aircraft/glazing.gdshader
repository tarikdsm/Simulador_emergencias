// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

#include "res://aircraft/structure.gdshaderinc"
#include "res://aircraft/frame.gdshaderinc"
#include "res://aircraft/impact.gdshaderinc"

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform bool inside;
varying vec2 pane;

void vertex() {
	pane = vec2(VERTEX.x + VERTEX.z * .46, VERTEX.y - VERTEX.z * .25);
	local = VERTEX - strike.xyz;
	if (mount.w < -.5) {
		flex_frame(VERTEX, NORMAL);
	}
	if (strike.w > 0.) {
		crumple(VERTEX, NORMAL);
	}
}

void fragment() {
	float angle = 1. - clamp(abs(dot(NORMAL, VIEW)), .0, 1.);
	float fresnel = pow(angle, 3.);
	vec3 stain = texture(grain, pane * 1.75).rgb;
	float dust = smoothstep(.53,.83, stain.r * .71 + stain.g * .29);
	ROUGHNESS = .078 + stain.b * .084;
	ALBEDO = vec3(.052, .17, .203) + dust * (inside ? .094 : .045);
	METALLIC = .26;
	SPECULAR = .67;
	ALPHA = inside ? .011 + fresnel*.052 + dust*.018 : .265 + fresnel*.445 + dust*.028;
}
