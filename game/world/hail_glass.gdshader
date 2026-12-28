// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://aircraft/structure.gdshaderinc"
#include "res://aircraft/frame.gdshaderinc"
#include "res://aircraft/impact.gdshaderinc"

uniform bool preparing = false;
uniform bool night = false;
uniform vec4 marks[5];
uniform int count = 0;
uniform bool inside;
varying vec3 rest;

void vertex() {
	rest = VERTEX;
	local = rest - strike.xyz;
	if (mount.w < -.5) { flex_frame(VERTEX, NORMAL); }
	if (strike.w > 0.) { crumple(VERTEX, NORMAL); }
	if (preparing) { VERTEX = vec3(0.); }
}

// Destaque e sombra seguem a superfície curva, inclusive após uma colisão.
// O eixo vertical acompanha a inclinação do para-brisa, em metros.
vec2 fracture(vec2 p, float strength, float key, float pixel) {
	float r = length(p);
	float radius = .031 + .056*strength;
	float core = .0026 + .0034*strength;
	float width = max(.00036, pixel*.58);
	float t = r / radius;
	float angle = atan(p.y,p.x) + key;
	float rays = 5. + floor(3.9*strength);
	float u = angle * rays / TAU;
	float sector = floor(u+.5);
	float seed = fract(sin(sector*71.2+key)*2721.1);
	float d = (u-sector)*TAU/rays;
	float offset = sin(18.*t + seed*11.) + .48*sin(42.*t + key);
	float fracture_y = r*d + .00067*offset + r*(.18*seed-.08);
	float end = .44+.56*seed;
	float gate = 1.-smoothstep(end-.19,end,t);
	float branch = fracture_y + .36*max(.0,t-.22-seed*.16)*radius;
	float split = smoothstep(.26,.4,t) * (1.-smoothstep(.48,.74,t));
	float stem = 1.-smoothstep(.04*width,1.38*width,abs(fracture_y));
	float fork = 1.-smoothstep(.0,width,abs(branch));
	float shadow = 1.-smoothstep(.0,1.42*width,abs(fracture_y-width*1.45));
	float ring = abs(r/core-(1.92+.16*offset+.17*sin(angle*7.)));
	float arc = (1.-smoothstep(.04,.21,ring)) * smoothstep(.0,.65,sin(angle*2.+key));
	float pit = 1.-smoothstep(.51,1.18,r/core+.16*offset);
	float rim = exp(-21.*pow(abs(r/core-1.1+.14*offset),2.));
	float edge = max(gate*stem, fork*split*.56);
	float frost = .68*rim + .35*pit + .71*edge + .36*arc;
	float shade = .44*shadow*gate + .32*pit;
	return vec2(frost,shade);
}

void fragment() {
	vec2 shade = vec2(0.);
	float pixel = max(length(dFdx(rest)),length(dFdy(rest)));
	if (rest.z < -.45) {
		for (int i=0; i<count; i++) {
			vec3 q = rest - marks[i].xyz;
			if (dot(q,q) < .009) {
				vec2 plane = vec2(q.x, dot(q.yz,vec2(.65,.76)));
				shade += fracture(plane, marks[i].w, float(i)*1.47+.19, pixel);
			}
		}
	}
	float alpha = shade.x + shade.y;
	ALBEDO = (night ? vec3(.31,.43,.59) : vec3(.89,.957,1.)) * shade.x / max(.001,alpha);
	ALPHA = min(alpha,.96)*(inside ? .83 : 1.);
}
