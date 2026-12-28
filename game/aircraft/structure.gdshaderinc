// SPDX-License-Identifier: GPL-3.0-only
// All five stations are in the aircraft frame. Both wings twist about +X.
// The flap and aileron first rotate about their own hinges, then follow
// the spar. Return that displacement in the moving surface's local basis.
instance uniform vec4 mount;
instance uniform vec3 hinge;
instance uniform vec4 flex0;
instance uniform vec4 flex1;
instance uniform vec4 flex2;
instance uniform vec4 flex3;
instance uniform vec4 flex4;

mat2 turn(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c,s), vec2(-s,c));
}

void flex_wing(inout vec3 p, inout vec3 n) {
	float x = p.x + mount.x;
	float section = clamp((abs(x) - .5) * .8, .0, 4.);
	vec4 a = flex0;
	vec4 b = flex1;
	if (section >= 3.) {
		a = flex3;
		b = flex4;
	} else if (section >= 2.) {
		a = flex2;
		b = flex3;
	} else if (section >= 1.) {
		a = flex1;
		b = flex2;
	}
	vec4 bend = mix(a, b, section - min(3., floor(section)));
	mat2 r = turn(hinge.z);
	mat2 twist = turn(bend.w);
	vec2 spar = vec2(.778 + .029 * (abs(x) - .46), .08);
	vec2 offset = r * p.yz + mount.yz + hinge.xy - spar;
	p.x += bend.x;
	p.yz += transpose(r) * (bend.yz + twist * offset - offset);
	n.yz = twist * n.yz;
	vec2 slope = .8 * sign(x) * ((b.yz - a.yz) + (b.w - a.w) * vec2(-offset.y, offset.x));
	n.x -= dot(slope, r * n.yz);
	n = normalize(n);
}
