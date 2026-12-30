// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D field : source_color, repeat_disable, filter_linear;
uniform vec2 probe;
uniform float opacity = .68;
void fragment() {
	vec4 texel = texture(field,UV);
	vec2 px = max(fwidth(UV),vec2(.00001));
	vec2 border = min(UV,vec2(1.)-UV)/px;
	float edge = 1.-smoothstep(.55,1.8,min(border.x,border.y));
	vec2 lens = (UV-probe)*vec2(97.,49.);
	float distance_to_probe = length(lens);
	float circle = 1.-smoothstep(.09,.32,abs(distance_to_probe-1.45));
	vec3 ink = mix(texel.rgb,vec3(.77,1.,.98),edge);
	ALBEDO = mix(ink,vec3(1.,.77,.14),circle);
	ALPHA = max(circle,max(edge,opacity*smoothstep(.36,.85,texel.a)));
}
