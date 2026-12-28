// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform bool preparing = false;
uniform bool night;
uniform float clock;
uniform float intensity;
uniform float rate;
uniform vec3 wind;
uniform vec3 direction;
varying float opacity;

void vertex() {
	// A parcela de vento atua sobre o trecho recente de cada gota.
	// Multiplicar a rajada por toda a duração da missão daria saltos.
	float id = float(INSTANCE_ID);
	vec3 q = fract((id+.083)*vec3(.67341,.4772,.30533));
	q += dot(q,q.yzx + vec3(17.,29.,31.));
	vec3 seed = fract(q*(q.zxy+q.yzx));
	float salt = fract(501.*seed.y+seed.x);
	float age = fract(clock*.691 + salt);
	float fall = 6.9+5.4*seed.z;
	vec3 shift = wind * ((age-.5)*1.447) + vec3(0.,-clock*fall,0.);
	vec3 p = mod(seed*26. + shift - CAMERA_POSITION_WORLD,26.) - 13.;
	float d = length(p);
	vec3 flow = direction - vec3(0.,fall,0.);
	vec3 side = cross(p,flow);
	side /= max(.001,length(side));
	p += side*VERTEX.x*(.0021+.0016*salt)*d;
	p += VERTEX.y * flow * (.004+.006*seed.x)*max(.18,rate);
	float fade = smoothstep(1.4,2.6,d)*(1.-smoothstep(8.,12.9,d));
	float life = smoothstep(.0,.17,age)*(1.-smoothstep(.83,1.,age));
	opacity = intensity*fade*life*(.055+.122*seed.z);
	POSITION = preparing ? vec4(3.,3.,1.,1.) : PROJECTION_MATRIX*vec4(mat3(VIEW_MATRIX)*p,1.);
}

void fragment() {
	vec2 p = UV*2.-1.;
	ALBEDO = night ? vec3(.24,.31,.38) : vec3(.58,.69,.75);
	ALPHA = opacity * (1.-smoothstep(.04,1.,abs(p.x))) * (1.-p.y*p.y);
}
