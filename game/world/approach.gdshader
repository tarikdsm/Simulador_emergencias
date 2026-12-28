shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never, shadows_disabled;

uniform vec2 signal_level;
varying vec3 tint;
varying float near_blend;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float d = distance(CAMERA_POSITION_WORLD, center);
	float radius = clamp(d * .00345, .61, 8.2);
	near_blend = 1. - smoothstep(90., 310., d);
	float lit = step(.9, signal_level.y * INSTANCE_CUSTOM.y);
	tint = mix(vec3(3.8,.002,.0005),vec3(3.8,3.16,2.5),
			step(INSTANCE_CUSTOM.x,signal_level.x)) * lit;
	VERTEX.xy *= mix(vec2(radius * 2.), vec2(1.85, .49), near_blend)*lit;
}

void fragment() {
	vec2 p = (UV - .5) * 2.;
	vec2 tri = vec2((mod(p.x * 1.5 + .5,1.)-.5)*2.5,p.y*1.3);
	float radius = mix(dot(p,p),dot(tri,tri),near_blend);
	ALBEDO = tint;
	ALPHA = .84 * (1.-smoothstep(.015,.23,radius)) + .15 * (1.-smoothstep(.0,.98,radius));
}
