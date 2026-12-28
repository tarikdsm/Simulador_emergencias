// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded;

uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float pitch;
uniform float bank;
uniform vec3 illumination = vec3(.72);

void fragment() {
	vec2 q = (UV - vec2(0.5)) * vec2(1.0, 2.0);
	float c = cos(bank);
	float s = sin(bank);
	vec2 sheet = mat2(vec2(c, s), vec2(-s, c)) * q;
	sheet.y = 0.5 * sheet.y - pitch * (6.5 / 1024.0);
	ALBEDO = texture(card, sheet + vec2(0.5)).rgb * illumination;
}
