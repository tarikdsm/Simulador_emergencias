// SPDX-License-Identifier: GPL-3.0-only
// The wings and the longitudinal frame are disjoint instances. Reuse
// flex0..4 on these meshes and keep the total under the 16-instance limit.
instance uniform vec4 flex5;
instance uniform vec4 flex6;
instance uniform vec4 flex7;
instance uniform vec4 flex8;

// One cross-section, with body-space displacements on its two sides.
// Derivatives give the deformed normal without sampling neighbouring points.
vec3 frame_section(vec3 p, float width, vec4 left, vec4 right, out vec3 dx, out float dy) {
	float u = .5 + (.5 / width) * p.x;
	vec4 v = mix(left, right, clamp(u, .0, 1.));
	vec4 slope = (right - left) * (.5 / width);
	dx = abs(p.x) < width ? slope.xyz + vec3(0., slope.w * (p.y - .10), .0) : vec3(.0);
	dy = v.w;
	return v.xyz + vec3(.0, v.w * (p.y - .10), .0);
}

// hinge stores the vector part of the control surface quaternion. All
// hinges turn by <90 degrees so the real component remains positive.
vec3 pivot_rotate(vec3 p, vec3 q, float w) {
	return p + 2. * cross(q, cross(q, p) + w * p);
}

void flex_frame(inout vec3 vertex_position, inout vec3 normal) {
	float qw = sqrt(max(.0, 1. - dot(hinge, hinge)));
	vec3 p = pivot_rotate(vertex_position, hinge, qw) + mount.xyz;
	vec3 da_dx, db_dx;
	float da_dy, db_dy;
	vec3 a, b;
	vec2 z;
	if (mount.w > -1.5) {
		z = vec2(-2.228, -1.112);
		a = frame_section(p,.40,flex0,flex1,da_dx,da_dy);
		b = frame_section(p,.52,flex2,flex3,db_dx,db_dy);
	} else if (mount.w > -2.5) {
		if (p.z <= -.10) {
			z = vec2(-1.112,-.10);
			a = frame_section(p,.52,flex0,flex1,da_dx,da_dy);
			b = frame_section(p,.57,flex2,flex3,db_dx,db_dy);
		} else if (p.z <= 1.35) {
			z = vec2(-.10,1.35);
			a = frame_section(p,.57,flex2,flex3,da_dx,da_dy);
			b = frame_section(p,.50,flex4,flex5,db_dx,db_dy);
		} else {
			z = vec2(1.35,2.94);
			a = frame_section(p,.50,flex4,flex5,da_dx,da_dy);
			b = frame_section(p,.295,flex6,flex7,db_dx,db_dy);
		}
	} else {
		if (p.z <= 4.45) {
			z = vec2(2.94,4.45);
			a = frame_section(p,.295,flex0,flex1,da_dx,da_dy);
			b = frame_section(p,.18,flex2,flex3,db_dx,db_dy);
		} else {
			z = vec2(4.45,5.98);
			a = frame_section(p,.18,flex2,flex3,da_dx,da_dy);
			b = frame_section(p,.13,flex4,flex5,db_dx,db_dy);
		}
	}
	float span = z.y-z.x;
	float t = clamp((p.z-z.x)/span, .0, 1.);
	vec3 delta = mix(a,b,t);
	vec3 dx = vec3(1.,.0,.0) + mix(da_dx,db_dx,t);
	vec3 dy = vec3(.0,1. + mix(da_dy,db_dy,t),.0);
	vec3 dz = vec3(.0,.0,1.);
	if (p.z >= z.x && p.z <= z.y) {
		dz += (b-a) / span;
	}
	if (mount.w < -2.5) {
		// Ramp the empennage response up behind the tail cone. Its
		// 0.295 m half-width at the joint exceeds the stabilizer root.
		float x = clamp((abs(p.x)-.18)/1.54, .0, 1.);
		float y = clamp((p.y-.34)/1.10, .0, 1.);
		float w = clamp((p.z-2.94)/1.51, .0, 1.);
		vec3 tip = p.x < .0 ? flex6.xyz : flex7.xyz;
		vec3 extra = tip * x + flex8.xyz * y;
		delta += extra * w;
		if (x > .0 && x < 1.) {
			dx += tip * (sign(p.x) * w / 1.54);
		}
		if (y > .0 && y < 1.) {
			dy += flex8.xyz * (w / 1.10);
		}
		if (w > .0 && w < 1.) {
			dz += extra / 1.51;
		}
	}
	vertex_position += pivot_rotate(delta, -hinge, qw);
	// Inverse transpose up to a scalar. This stays finite near a fold.
	vec3 n = pivot_rotate(normal, hinge, qw);
	vec3 bent = n.x*cross(dy,dz) + n.y*cross(dz,dx) + n.z*cross(dx,dy);
	if (dot(bent,bent) > .000001) {
		normal = normalize(pivot_rotate(bent, -hinge, qw));
	}
}
