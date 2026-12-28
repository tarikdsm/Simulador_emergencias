// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

uniform float clock;
uniform float speed;
uniform float intensity = 1.;
uniform bool preparing = false;
varying vec2 pane;
varying float seal_distance;

void vertex() {
	if (preparing) { VERTEX = vec3(0.); }
	// Para-brisa curvo e portas desenrolados em metros no espaço da cabine.
	float side = clamp(2.35 * VERTEX.x, -1., 1.);
	pane = vec2(VERTEX.x + side * max(VERTEX.z + .55, 0.), VERTEX.y);
	// As janelas se encontram dentro da borracha das colunas dianteiras.
	// Extremos da coluna do PT-SDV em tools/aircraft/fuselage.py, canopy().
	float h = clamp((VERTEX.y - .113) / .544, 0., 1.);
	vec2 trim = mix(vec2(.541, -.9), vec2(.48, -.446), h);
	seal_distance = distance(vec2(abs(VERTEX.x), VERTEX.z), trim);
}

vec3 random3(vec2 cell) {
	vec3 s = fract(cell.xyx * vec3(.1031, .103, .0973));
	s += dot(s, s.yzx + 33.33);
	return fract((s.xxy + s.yzz) * s.zyx);
}

// A água adere por instantes e corre sob gravidade e vento relativo.
// O baixo contraste no centro mantém visíveis a pista e as luzes de rampa.
vec2 bead(vec2 st, float density, float sliding) {
	vec3 seed = random3(floor(st));
	float age = fract(seed.x + clock * (.34 + seed.z * .37));
	float life = smoothstep(0., .1, age) * (1. - smoothstep(.66, 1., age));
	float radius = mix(.038, .105, seed.y);
	vec2 path = vec2(clamp(pane.x * speed * 1.6, -.85, .85), speed * 1.75 - 1.);
	vec2 p = fract(st) - .5 - (seed.yz - .5) * (.68 - sliding * .19);
	p -= (age * age - .35) * path * sliding * .39;
	p /= radius;
	p.y *= .93 - sliding * .21;
	float d = length(p);
	float visible = life * smoothstep(1. - density, 1.09 - density, seed.x);
	float body = 1. - smoothstep(.72, 1.04, d);
	float rim = smoothstep(.46, .92, d) * (1. - smoothstep(.93, 1.15, d));
	float glint = 1. - smoothstep(.08, .46, length(p - vec2(.17, -.49)));
	float shade = body * .14 + rim * .28;
	float light = glint * .48 + rim * max(.0, p.y) * .23;
	return vec2(shade, light) * visible;
}

void fragment() {
	vec2 wet = bead(pane * 23., .31, 1.);
	wet += bead(pane * 42. + 13., .30, .28) * .82;
	wet += bead(pane * 89. - 17., .24, .04) * .51;
	float coverage = min(.78, wet.x + wet.y);
	ALPHA = coverage * smoothstep(.067, .108, seal_distance) * sqrt(intensity);
	ALBEDO = vec3(.68, .81, .94) * wet.y / max(coverage, .001);
}
