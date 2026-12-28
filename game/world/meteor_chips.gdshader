// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode cull_disabled;
#include "res://world/meteor_flight.gdshaderinc"

varying vec3 finish;
varying vec2 coating;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	bool peel = INSTANCE_ID < 18;
	bool stone = INSTANCE_ID >= 95;
	float side = (seed.z>.54 ? 1. : -1.) * (relative.y<.0 ? 1. : -1.);
	float t = max(.0, age-seed.w*.005);
	float theta = seed.x*6.283185;
	vec3 radial = vec3(cos(theta),.0,sin(theta));
	vec3 axis = normalize(vec3(seed.y-.5,seed.w-.5,seed.x-.5));
	vec3 jet = radial*mix(1.4,peel ? 7.3 : 16.,seed.y);
	jet.y = side * mix(1.8,peel ? 9. : 13.,seed.w);
	if (side*relative.y>.0) jet += relative * (.06+.27*seed.z);
	vec3 ejection = radial*bore*(.16+seed.z*.73) + vec3(.0,side*.072,.0);
	float k = (stone ? .044 : (peel ? .096 : .33))*(.50+seed.w);
	vec3 position = trajectory(ejection, jet*power,k,t);
	float w = (peel ? .087 : .019) * (.39+seed.y*1.15)*power;
	w *= 1.-smoothstep(.46+seed.y*.19,.96+seed.y*.34,t);
	mat3 rot = spin(axis, seed.z*6.283185+t*(peel ? 39. : 87.)*(.4+seed.x));
	vec3 scale = w * vec3(1.,.43+seed.z,stone ? 1.7 : .72);
	VERTEX = position + rot*(VERTEX*scale);
	NORMAL = rot*normalize(NORMAL/max(scale,vec3(.0001)));
	if (preparing) VERTEX = vec3(0.);
	vec3 alloy = vec3(.54,.59,.65);
	vec3 paint = seed.x>.18 ? vec3(.79,.76,.70) : vec3(.026,.076,.136);
	finish = stone ? vec3(.044,.032,.029) : (seed.y<.53 ? paint : alloy);
	coating = stone ? vec2(.64,.16) : (seed.y<.53 ? vec2(.32,.13) : vec2(.27,.78));
}

void fragment() {
	ALBEDO = finish;
	ROUGHNESS = coating.x;
	METALLIC = coating.y;
	// The edge of bare metal catches a short, bright reflection while tumbling.
	float grazing = 1.-abs(dot(normalize(NORMAL),VIEW));
	EMISSION = finish*pow(clamp(grazing,.0,1.),5.)*coating.y*1.2;
}
