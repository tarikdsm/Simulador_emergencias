// SPDX-License-Identifier: GPL-3.0-only
// A small local fold is superimposed on the displacement of the spar.
// Values are local to the part and stay fixed after detachment.
instance uniform vec4 strike;
instance uniform vec4 dent;
varying vec3 local;
varying float crushed;

float grain(vec3 p) {
	p = fract(p * vec3(.103, .107, .113));
	p += dot(p, p.zyx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	float a = mix(grain(i), grain(i + vec3(1,0,0)), t.x);
	float b = mix(grain(i + vec3(0,1,0)), grain(i + vec3(1,1,0)), t.x);
	float c = mix(grain(i + vec3(0,0,1)), grain(i + vec3(1,0,1)), t.x);
	float d = mix(grain(i + vec3(0,1,1)), grain(i + vec3(1)), t.x);
	return mix(mix(a, b, t.y), mix(c, d, t.y), t.z);
}

float crumple(inout vec3 p, inout vec3 n) {
	float d = length(local);
	float reach = max(dent.w, 0.001);
	float falloff = 1.0 - smoothstep(0.0, reach, d);
	vec3 q = local * 32.0;
	// Crumple folds break up the smooth indentation of the metal skin.
	float folds = sin(q.x + q.y * 0.5 + q.z * 1.2) * cos(q.y * 0.7 - q.x * 0.35);
	float ripples = 0.103 * folds + 0.055 * sin(q.z * 2.5 - q.y);
	float gain = falloff * strike.w;
	p += dent.xyz * gain * (1.0 + ripples);
	n = normalize(n + gain * (0.48 * local / reach + folds * vec3(.16, .32, .24)));
	return gain;
}

void scuff(inout vec3 pigment, inout float rough, inout float metallic) {
	float chip = 0.0;
	float bare = 0.0;
	if (crushed > .02) {
		vec3 q = local * 15.0;
		float wrinkling = noise3(q) + .51 * noise3(q * 2.66);
		float scratches = noise3((q + wrinkling * .14) * vec3(12.0, 10.0, .83));
		float burr = .78 * (wrinkling - .7) + .63 * (scratches - .50);
		chip = smoothstep(.18, .6, crushed + burr * min(1.0, 3.0 * crushed));
		bare = chip * smoothstep(.41, .69, scratches);
		pigment = mix(pigment, vec3(.052, .051, .048) + .106 * burr, chip);
		pigment = mix(pigment, vec3(.38, .36, .33), bare);
	}
	rough = mix(rough, .77 - .27 * bare, chip);
	metallic = mix(metallic, .47, chip);
}
