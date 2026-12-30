// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform float elapsed_s;
uniform float width_m = 0.025;
uniform float phase_speed = 1.0;
uniform float brightness = 1.0;
uniform int layer = 0;
varying float fade;
varying float velocity_ratio;

void vertex() {
	// NORMAL guarda a tangente da trajetória. Fita perpendicular à câmera.
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 across = cross(eye - VERTEX, NORMAL);
	VERTEX += across / max(length(across), .00001) * (UV.y * width_m);
	fade = COLOR.a;
	velocity_ratio = COLOR.r * 2.0;
}

void fragment() {
	float d = fract(UV.x - elapsed_s * phase_speed);
	float pulse = smoothstep(.52, .94, d) * (1. - smoothstep(.96, 1., d));
	float center = 1.0-smoothstep(.16,1.0,abs(UV.y));
	vec3 cold = vec3(.020, .24, .65);
	vec3 cyan = vec3(.085, .72, 1.);
	vec3 bright = vec3(.30, 1., .80);
	vec3 base = mix(cold,cyan,smoothstep(.42,1.,velocity_ratio));
	base = mix(base, bright, smoothstep(1.05,1.48,velocity_ratio));
	if(layer == 1) { base = vec3(1.,.43,.055); }
	if(layer == 2) { base = vec3(1.,.095,.54); }
	ALBEDO = base * (1. + .32*pulse);
	ALPHA = fade * center * brightness * ((layer==0?.30:.50) + pulse*.69);
}
