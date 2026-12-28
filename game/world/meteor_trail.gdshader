// SPDX-License-Identifier: GPL-3.0-only
// Shutter streak, following the relative velocity. No flame at terminal speed.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
uniform bool preparing = false;

void vertex() {
	if (preparing) VERTEX = vec3(0.);
}

void fragment() {
	float along = UV.y;
	float radius = abs(UV.x*2.-1.);
	ALBEDO = vec3(.038,.032,.028);
	ALPHA = .46*smoothstep(.0,.94,along)*(1.-smoothstep(.05,.61+.38*along,radius));
}
