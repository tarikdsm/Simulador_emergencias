// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;

// The trouser UVs contain signed knee (x) and pedal (y) blend weights.
// Zero UV on the upper body leaves its pose entirely to the articulation.
uniform vec3 controls;
uniform sampler2D weave : filter_linear_mipmap, repeat_enable;
varying vec3 grain;
varying vec3 weight;

void vertex() {
	grain = VERTEX * 4.82;
	weight = NORMAL * NORMAL;
	VERTEX.y -= max(0.,-UV.x) * controls.x + max(0.,UV.x) * controls.y;
	VERTEX.z += UV.y * controls.z;
}

void fragment() {
	vec3 texture_detail = texture(weave, grain.yz).rgb * weight.x
			+ texture(weave, grain.xz).rgb * weight.y
			+ texture(weave, grain.xy).rgb * weight.z - .5;
	float detail = dot(texture_detail, vec3(.18,.08,.04));
	ALBEDO = COLOR.rgb * (1. + detail);
	ROUGHNESS = .75 + detail * .42;
	SPECULAR = .27;
}
