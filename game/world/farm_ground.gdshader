// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;

uniform sampler2D gravel : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 p;
varying float fade;

void vertex() {
	p = VERTEX.xz;
	float d = length(VERTEX - CAMERA_POSITION_WORLD);
	fade = 1. - smoothstep(1170., 1350., d);
	VERTEX.y += .022 + min(.046, d*.000038);
}

void fragment() {
	vec2 q = UV*2.-1.;
	int kind = int(round(COLOR.a*255.));
	float pebble = texture(gravel,p*.19).g;
	float macro = texture(gravel,p*.047).r;
	float mottle = texture(gravel,p*.0123).g;
	float noise = (pebble-.50)*.67+(macro-.45)*.69+(mottle-.51)*.52;
	float shade = clamp(1.+noise,.47,1.58);
	float opacity = 1.;
	vec3 dye = COLOR.rgb;
	if (kind == 0 || kind == 5) {
		float edge = length(pow(abs(q),vec2(1.44)));
		opacity = 1. - smoothstep(.63,.99,edge+noise*.48);
		shade *= .92 + .11 * edge;
	} else if (kind == 1 || kind == 4) {
		float across = abs(q.x);
		float wheel = 1. - smoothstep(.034,.33,abs(across-.46));
		float ridge = 1.-smoothstep(.0,.41,across);
		float worn = 1.-smoothstep(.60,.97,across + noise*.31);
		dye = mix(dye,vec3(.079,.084,.023),ridge*(.12+macro*.37));
		opacity = worn * (1.-ridge*.23)*smoothstep(.0,.112,UV.y)*(1.-smoothstep(.936,1.,UV.y));
		shade *= .91 + .23*wheel;
	} else if (kind == 2) {
		vec2 cell = UV*vec2(18.,7.);
		float leaf = smoothstep(.13,.49,abs(fract(cell.x+noise*.08)-.5));
		float coverage = 1.-smoothstep(.22,1.,fwidth(cell.x));
		dye = mix(dye,vec3(.064,.092,.015),mix(.38,leaf,coverage));
		opacity = 1.-smoothstep(.84,1.,max(abs(q.x),abs(q.y))+noise*.16);
	} else {
		vec2 stripe = abs(fract(UV*vec2(4.,3.))-.5);
		shade *= .99 - .28*smoothstep(.482,.5,max(stripe.x,stripe.y));
	}
	ALBEDO = dye*shade;
	ALPHA = opacity*fade;
	ROUGHNESS = .97;
}
