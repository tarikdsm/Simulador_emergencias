// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 center;
uniform float unit = 1.0;
varying vec2 grid;

void vertex() {
	grid = ((MODEL_MATRIX*vec4(VERTEX,1.0)).xz - center.xz) / unit;
}
void fragment() {
	vec2 g = abs(fract(grid-.5)-.5)/max(fwidth(grid),vec2(.001));
	float line = 1.-min(min(g.x,g.y),1.);
	float r = abs(length(grid)-6.5);
	float ring = 1. - smoothstep(.0,max(fwidth(r),.01)*1.65,r);
	float axis = 1.-smoothstep(.0,1.,min(abs(grid.x)/max(.001,fwidth(grid.x)),abs(grid.y)/max(.001,fwidth(grid.y))));
	float radial = 1.-smoothstep(4.,11.,length(grid));
	ALBEDO = vec3(.21,.52,.59);
	ALPHA = clamp((line*.21 + axis*.23 + ring*.35)*radial,0.,.6);
}
