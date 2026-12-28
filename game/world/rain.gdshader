// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

// Uma célula periódica em coordenadas do mundo. O corte esférico oculta as
// reposições de gotas nas faces do cubo e a profundidade protege a cabine.
uniform float clock;
uniform vec3 airflow;
uniform vec3 drift;
uniform bool cockpit;
uniform bool preparing = false;
varying float opacity;

vec3 random3(float id) {
	vec3 q = fract((id + .53) * vec3(.1031, .11369, .13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.xxy + q.yxx) * q.zyx);
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seed = random3(id);
	vec3 shape = random3(id + 32817.);
	vec3 fall = vec3(0., -7.2 - 4.1 * shape.x, 0.);
	vec3 shift = (drift + fall) * clock;
	shift.x += 1.8 * sin(clock * .62 + seed.y * .86);
	shift.z += 1.25 * sin(clock * .78 + seed.x * .48);
	vec3 relative = mod(seed * 32. + shift - CAMERA_POSITION_WORLD, 32.) - 16.;
	float distance_m = length(relative);
	vec3 velocity = airflow + fall;
	vec3 tangent = cross(velocity, relative);
	tangent /= max(length(tangent), .001);
	float width = (.0023 + shape.z * .0017) * distance_m;
	// O rastro tem a direção do vento aparente e exposição curta em segundos.
	relative += VERTEX.x * tangent * width;
	relative += VERTEX.y * velocity * (.005 + .0065 * shape.y);
	vec3 position = mat3(VIEW_MATRIX) * relative;
	POSITION = preparing ? vec4(3., 3., 1., 1.) : PROJECTION_MATRIX * vec4(position, 1.);
	float near_m = cockpit ? 1.85 : 1.15;
	float fade = smoothstep(near_m, near_m + 1.2, distance_m);
	opacity = fade * (1. - smoothstep(9.5, 15.8, distance_m)) * (.031 + shape.z * .096);
}

void fragment() {
	vec2 uv = UV * 2. - 1.;
	float profile = (1. - smoothstep(.05, 1., abs(uv.x))) * (1. - uv.y * uv.y);
	ALBEDO = vec3(.53, .65, .76);
	ALPHA = opacity * profile;
}
