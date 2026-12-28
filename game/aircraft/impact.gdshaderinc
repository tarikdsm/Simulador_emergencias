// SPDX-License-Identifier: GPL-3.0-only
// A small local fold is superimposed on the displacement of the spar.
// Values are local to the part and stay fixed after detachment.
instance uniform vec4 strike;
instance uniform vec4 dent;
instance uniform vec2 seams;
varying vec3 local;
varying float crushed;

float impact_grain(vec3 p) {
	p = fract(p * vec3(.103, .107, .113));
	p += dot(p, p.zyx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	float a = mix(impact_grain(i), impact_grain(i + vec3(1,0,0)), t.x);
	float b = mix(impact_grain(i + vec3(0,1,0)), impact_grain(i + vec3(1,1,0)), t.x);
	float c = mix(impact_grain(i + vec3(0,0,1)), impact_grain(i + vec3(1,0,1)), t.x);
	float d = mix(impact_grain(i + vec3(0,1,1)), impact_grain(i + vec3(1)), t.x);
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
	// Adjacent assemblies share the same deformed bulkhead, even when
	// only one skin is dented. Let scuffing reach beyond the local fold.
	float depth = gain;
	if (seams.y > seams.x) {
		float z = local.z + strike.z;
		depth *= smoothstep(.024, .253, min(z - seams.x, seams.y - z));
	}
	p += dent.xyz * depth * (1.0 + ripples);
	n = normalize(n + gain * (0.48 * local / reach + folds * vec3(.16, .32, .24)));
	return gain;
}

void scuff(inout vec3 pigment, inout float rough, inout float metallic, inout vec3 normal,
		vec3 tx, vec3 ty) {
	float chip = 0.0;
	float bare = 0.0;
	if (crushed > .02) {
		vec3 q = local * 15.0;
		float wrinkling = noise3(q) + .51 * noise3(q * 2.66);
		float scratches = noise3((q + wrinkling * .14) * vec3(12.0, 10.0, .83));
		float burr = .78 * (wrinkling - .7) + .63 * (scratches - .50);
		if (seams.y > seams.x) {
			// Irregular buckling of the skin between frames. Keep distinct
			// dull primer, bright folded edges and narrow exposed-metal scores.
			float crease = q.x * .86 + q.y * 1.34 + q.z * .67 + 2.7 * wrinkling;
			float ridge = sin(crease * 2.21) * cos(q.z * 1.12 + q.y);
			float depth = smoothstep(.05, .57, crushed);
			normal = normalize(normal + depth * (tx * (.49 * ridge + .22 * burr)
					+ ty * (.43 * cos(crease) - .27 * ridge)));
			float worn = crushed + min(1., 3. * crushed) * (.55 * burr + .051 * ridge);
			chip = smoothstep(.34, .64, worn);
			bare = chip * smoothstep(.44,.69,scratches + .19 * ridge);
			pigment = mix(pigment, vec3(.096,.081,.053) + .08 * burr, chip);
			pigment = mix(pigment, vec3(.43,.42,.40) + .085 * ridge, bare);
		} else {
			chip = smoothstep(.18, .6, crushed + burr * min(1.0, 3.0 * crushed));
			bare = chip * smoothstep(.41, .69, scratches);
			pigment = mix(pigment, vec3(.052, .051, .048) + .106 * burr, chip);
			pigment = mix(pigment, vec3(.38, .36, .33), bare);
		}
	}
	rough = mix(rough, .77 - .27 * bare, chip);
	metallic = mix(metallic, .47, chip);
}
