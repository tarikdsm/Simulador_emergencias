// SPDX-License-Identifier: GPL-3.0-only
// Carta em metros. O primeiro e o último vértice da malha ficam no centro dos texels.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D elevation : repeat_disable, filter_linear;
uniform vec2 origin;
uniform vec2 extent;
uniform float half_width;
uniform float water;

float height_at(vec2 uv) {
	return texture(elevation, uv).r;
}

void fragment() {
	vec2 world = origin + UV * extent;
	vec2 texels = vec2(textureSize(elevation, 0));
	vec2 uv = (world / (2.0 * half_width)) * (1.0 - 1.0 / texels) + .5;
	vec2 dx = vec2(2.0 / texels.x, 0.);
	vec2 dy = dx.yx;
	float h = height_at(uv);
	float relief = clamp((height_at(uv+dx) - height_at(uv-dx)
		+ height_at(uv+dy) - height_at(uv-dy)) * .018, -1., 1.);
	vec3 low = vec3(.156, .294, .286);
	vec3 high = vec3(.49, .47, .353);
	vec3 col = mix(low, high, smoothstep(-80., 1150., h));
	col += relief * .091;
	// Curvas de 100 m. Usar a derivada mantém a linha fina nas encostas.
	float contour = abs(fract(h * .01 + .5) - .5);
	float aa = clamp(fwidth(h) * .006, .003, .2);
	col += (1. - smoothstep(0., aa, contour)) * smoothstep(1., 14., h) * .085;
	float coast = 1. - smoothstep(.0, .95, abs(h - water));
	col = mix(vec3(.232, .652, .78), col, smoothstep(water-.33, water+.33, h));
	col += coast * vec3(.16, .21, .21);
	vec2 grid = abs(fract(world / 1852. + .5) - .5);
	vec2 lines = smoothstep(vec2(0.), fwidth(world / 1852.) * .95, grid);
	col += (1. - min(lines.x, lines.y)) * .054;
	if (max(abs(world.x), abs(world.y)) > half_width) {
		col = vec3(.066, .14, .168);
	}
	COLOR = vec4(col, 1.);
}
