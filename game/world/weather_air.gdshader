// SPDX-License-Identifier: GPL-3.0-only
// Integra o ar só entre a câmera e a primeira superfície opaca, em metros.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D density_field : repeat_enable, filter_linear;
uniform bool storm;
uniform bool moonlit;
uniform int quality;
uniform vec3 to_sun;
uniform float clock;
uniform float flash;
uniform bool preparing = false;

void vertex() {
	POSITION = vec4(preparing ? vec2(3.) : VERTEX.xy, 1., 1.);
}

float sample_air(vec3 p) {
	return textureLod(density_field, p, 0.).r;
}

vec4 air_column(vec3 eye, vec3 ray, float distance_m, float sample_offset) {
	float slope = abs(ray.y) < .0001 ? .0001 : ray.y;
	vec2 span = (vec2(-38., storm ? 1520. : 288.) - eye.y) / slope;
	float start = max(min(span.x, span.y), 12.);
	float end = min(max(span.x, span.y), min(distance_m, storm ? 9400. : 7400.));
	if (end <= start) {
		return vec4(0.);
	}
	int samples = quality == 0 ? 9 : (quality == 1 ? 16 : 24);
	if (!storm) { samples *= 2; }
	// Na névoa, ancore os intervalos à câmera, não à superfície da montanha.
	// Truncar o último trecho preserva o perfil do vale e evita bandas no céu.
	float range_m = storm ? end - start : min(7400., abs(span.y - span.x) * 1.35);
	float ds = range_m / float(samples);
	float bias = 1. / float(samples);
	vec3 total = vec3(0.);
	float clear = 1.;
	float sunlight = max(dot(ray, to_sun), 0.);
	float glow = pow(sunlight, 9.);
	vec3 drift = (storm ? vec3(6.1, 0., 2.4) : vec3(1.12, 0., -.43)) * clock;
	vec3 illumination = mix(vec3(.415, .525, .649), vec3(.94, .72, .53), glow);
	vec3 scatter = vec3(.167, .208, .263);
	vec3 flash_ray = normalize(vec3(-.55 + .42 * sin(clock * .097), .18, -1.));
	float discharge = pow(max(0., dot(ray, flash_ray)), 26.);
	for (int i = 0; i < samples; i++) {
		// Mais amostras na camada baixa, onde a primeira centena de metros
		// influencia mais a silhueta das árvores que o fundo do vale.
		float step_id = float(i);
		float weight = storm ? 0. : .55;
		float edge = start + step_id * ds * mix(1., step_id * bias, weight);
		if (edge >= end) { break; }
		float segment = min(end - edge, ds * mix(1., (2. * step_id + 1.) * bias, weight));
		float depth = edge + segment * sample_offset;
		vec3 p = eye + ray * depth - drift;
		vec3 q = p / (storm ? vec3(6800., 2850., 5300.) : vec3(4400., 1400., 3250.));
		float field = sample_air(q);
		float base = field;
		float density;
		vec3 color;
		if (storm) {
			float detail = sample_air(q.zxy * 3.35 + vec3(0., .21, .00082 * clock));
			base += (detail - .5) * .32;
			float erosion = sample_air(q.yzx * 8.86 + vec3(.18, -.11, .0005 * clock));
			base += (erosion - .5) * .115;
			float height = smoothstep(235., 710., p.y + 235. * (base - .5));
			height *= 1. - smoothstep(1210., 1520., p.y);
			float cloud = smoothstep(.42, .77, base + .37 * (height - .64)) * height;
			float curtain = smoothstep(.48, .76, base) * (1. - smoothstep(340., 840., p.y));
			density = cloud * .00375 + curtain * .00036;
			float upper = smoothstep(740., 1480., p.y);
			float cover = smoothstep(.31, .79, field + .18 * cloud);
			vec3 base_color = mix(vec3(.168, .213, .267), vec3(.033, .047, .069), cover);
			color = mix(scatter, base_color + vec3(.29) * upper + .058 * glow, height);
			if (moonlit) {
				color *= vec3(.105, .146, .201);
				color += flash * (.018 + .108 * discharge) * vec3(.63, .77, 1.);
			} else {
				color += flash * (.073 + .58 * discharge) * vec3(.76, .84, 1.);
			}
		} else {
			float height = 115. + (base - .5) * 325.;
			float pool = 1. - smoothstep(height - 73., height + 59., p.y);
			density = pool * mix(.00049, .00132, base);
			color = illumination * (.92 + .18 * base) + vec3(.23, .13, .07) * glow;
		}
		float opacity = 1. - exp(-segment * density);
		total += color * (opacity * clear);
		clear *= 1. - opacity;
		if (clear < .016) { break; }
	}
	return vec4(total / max(.0001, 1. - clear), 1. - clear);
}

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, 0.).r;
	vec4 pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., depth, 1.);
	vec3 p = pos.xyz / max(.0000001, pos.w);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * p);
	// Dithering estável na tela para evitar faixas entre amostras distantes.
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584))));
	float offset = .5 + (jitter - .5) * (storm ? .045 : .11);
	vec4 air = air_column(CAMERA_POSITION_WORLD, ray, length(p), offset);
	ALBEDO = air.rgb;
	ALPHA = air.a;
}
