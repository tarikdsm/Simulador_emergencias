// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;

// Light scatter close to the lens only. Keep depth testing so the wing,
// fuselage and cockpit frame all mask the far-side light.
uniform vec3 intensity;
uniform float diameter;
uniform float directionality;
varying float attenuation;

void vertex() {
	vec3 eye = MODELVIEW_MATRIX[3].xyz;
	float d = length(eye);
	vec3 target = normalize(MODELVIEW_MATRIX[2].xyz);
	float alignment = dot(-normalize(eye), target);
	attenuation = mix(1., smoothstep(.03, .97, alignment), directionality);
	attenuation *= 1. - smoothstep(65., 135., d);
	float spot = diameter * min(2.15, 1. + .011 * d);
	// Only advance by the lamp's own radius. A blocked lens stays hidden.
	eye -= normalize(eye) * .034;
	POSITION = PROJECTION_MATRIX * vec4(eye + vec3(VERTEX.xy * spot, 0.), 1.);
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float r2 = dot(p,p);
	float soft = max(0., 1. - r2);
	float glow = .49 / (1. + 39. * r2) + 1.22 * exp(-124. * r2);
	ALBEDO = intensity * (glow * soft * soft * attenuation);
	ALPHA = 1.;
}
