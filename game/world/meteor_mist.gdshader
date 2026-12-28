// SPDX-License-Identifier: GPL-3.0-only
// Backscatter from paint, dust and rock fines. The puffs are blown clear
// of the torn skins by the slipstream rather than attached to the wing.
shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://world/meteor_flight.gdshaderinc"
varying vec4 grain;
varying float glint;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float side = seed.x>.41 ? -1. : 1.;
	float t = max(.0, age-seed.w*.004);
	float theta = seed.z*6.283185;
	vec3 radial = vec3(cos(theta),.0,sin(theta));
	vec3 jet = radial*mix(1.,8.,seed.y);
	jet.y = side*mix(1.8,7.7,seed.w);
	if (side*relative.y>.0) jet += relative*(.07+seed.z*.18);
	vec3 origin = radial*bore*.45 + vec3(.0,.082*side,.0);
	vec3 pos = trajectory(origin,jet*power,1.15+1.8*seed.w,t);
	float life = t/(.14+.21*seed.y);
	float width = (.09+.077*seed.x+t*(1.72+4.8*seed.z))*power;
	grain = vec4(seed.xy,seed.w+t,1.-smoothstep(.03,.97,life));
	glint = .0;
	if (INSTANCE_ID < 5) {
		width = (.28+seed.x*.57)*power;
		grain.w = 1.-smoothstep(.0,.037+seed.x*.024,t);
		pos = trajectory(origin, jet*power,.07,t);
		glint = 1.;
	}
	vec3 right = (INV_VIEW_MATRIX[0].xyz * mat3(MODEL_MATRIX));
	vec3 up = (INV_VIEW_MATRIX[1].xyz * mat3(MODEL_MATRIX));
	VERTEX = pos + (right*VERTEX.x + up*VERTEX.y)*width;
	if (preparing) VERTEX = vec3(0.);
}

float hash(vec2 p) {
	vec3 p3 = fract(p.xyx * .1031);
	p3 += dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}

float cloud(vec2 p) {
	vec2 a = floor(p);
	vec2 t = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(a),hash(a+vec2(1.,0.)),t.x),
			mix(hash(a+vec2(.0,1.)),hash(a+vec2(1.)),t.x),t.y);
}

void fragment() {
	vec2 delta = UV*2.-1.;
	float radius = dot(delta,delta);
	if (glint>.5) {
		float beam = exp(-abs(delta.y+delta.x*(grain.x-.5)) * 86.)*.54;
		float pin = exp(-radius*49.)+beam;
		ALBEDO = vec3(1.);
		EMISSION = vec3(2.9,2.82,2.56);
		ALPHA = min(1.,pin)*(1.-smoothstep(.0,.87,radius))*grain.w;
	} else {
		vec2 p = UV*4. + grain.xy*33. + grain.z;
		float mist = cloud(p)*.6+cloud(p*2.79)*.28+cloud(p*6.13)*.12;
		ALBEDO = mix(vec3(.17,.16,.145),vec3(.66,.625,.58),grain.y);
		ROUGHNESS = .97;
		ALPHA = (1.-smoothstep(.0,.96,radius)) * smoothstep(.19,.74,mist)*grain.w*.56;
	}
}
