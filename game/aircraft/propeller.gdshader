// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float opacity;
uniform float speed;
uniform float ambient = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float mask = smoothstep(0.12, 0.18, r) * (1.0 - smoothstep(0.982, 1.0, r));
	float angle = atan(p.x, p.y) - 0.11 * (r - 0.65);
	// Broaden the two streaks as exposure encompasses more of a revolution.
	float lobe = pow(abs(cos(angle)), mix(5.0, 1.8, speed));
	float white = smoothstep(0.847, 0.862, r) - smoothstep(0.895, 0.902, r);
	float orange = smoothstep(0.911, 0.920, r);
	ALBEDO = mix(mix(vec3(0.008, 0.013, 0.018), vec3(0.83), white),
		vec3(0.63, 0.19, 0.035), orange) * ambient;
	float coverage = 0.049 / max(0.18, r) + white * 0.034 + orange * 0.041;
	ALPHA = opacity * mask * (coverage + lobe * mix(0.32, 0.038, speed));
}
