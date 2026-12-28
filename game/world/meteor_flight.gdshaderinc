// SPDX-License-Identifier: GPL-3.0-only
// Local frame at impact. All movements are functions of recorded time.
// ds/dt = v/(1+k |v|t) for a piece with fixed area normal to the flow.
uniform float age;
uniform bool preparing = false;
uniform float power;
uniform float bore;
uniform vec3 wind;
uniform vec3 wing;
uniform vec3 relative;
uniform vec3 down;

vec3 trajectory(vec3 start, vec3 impulse, float k, float t) {
	vec3 air = wing + impulse - wind;
	float drag = max(k*length(air),.00001);
	return start + wind*t + air*(log(1.+drag*t)/drag) + down*(4.903*t*t);
}

mat3 spin(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	float oc = 1.-c;
	return mat3(
		vec3(oc*v.x*v.x+c,oc*v.x*v.y+s*v.z,oc*v.x*v.z-s*v.y),
		vec3(oc*v.x*v.y-s*v.z,oc*v.y*v.y+c,oc*v.y*v.z+s*v.x),
		vec3(oc*v.x*v.z+s*v.y,oc*v.y*v.z-s*v.x,oc*v.z*v.z+c)
	);
}
