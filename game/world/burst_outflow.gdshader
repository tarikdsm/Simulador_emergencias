// SPDX-License-Identifier: GPL-3.0-only
// Rajadas, névoa e poeira em faixas que seguem o terreno no sentido
// radial do vento. As partículas têm nascimento e dissipação analíticos.
shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;

uniform bool preparing = false;
uniform bool night;
uniform vec3 center;
uniform float clock;
uniform float strength;
uniform float radius;
uniform float speed;
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform sampler3D field : repeat_enable, filter_linear;
uniform sampler2D screen_depth : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 seed;
varying vec3 pigment;
varying float opacity;
varying float depth_view;
varying float age;

void vertex() {
	vec4 key = INSTANCE_CUSTOM;
	seed = key.xyz;
	float theta = TAU * key.x + .138*sin(21.*key.x);
	vec2 outward = vec2(cos(theta),sin(theta));
	float life = 3.4+4.*key.z;
	float phase = fract(key.w + clock/life);
	age = phase*life;
	float distance_m = 152.+788.*key.y;
	float height = 5. + (13.+9.*key.z)*sin(phase*PI);
	// Mesmo perfil de velocidade radial da simulação, avaliado no
	// ponto de origem. O arrasto reduz a marcha da fração de poeira.
	float t = height/62.;
	float gradient = (.18+.82*t)*exp(-t)/62.;
	float gale = .5*speed*distance_m*gradient*exp(-.5*distance_m*distance_m/(radius*radius));
	float swept = distance_m + gale*age*(.74+.53*key.x);
	vec2 xz = center.xz + outward*swept;
	vec2 uv = (mod(xz+vec2(16384.),32768.)/16.+.5)/2049.;
	float y = textureLod(terrain,uv,0.).r;
	float dust = smoothstep(289.,553.,distance_m) * smoothstep(-17.,-13.,y);
	vec3 pos = vec3(xz.x,max(-18.,y)+height,xz.y);
	float scale = .66+.63*key.w+.68*phase;
	vec3 side = INV_VIEW_MATRIX[0].xyz;
	float slant = dot(outward,side.xz);
	pos += side*VERTEX.x*scale*(63.+abs(slant)*61.);
	pos.y += (VERTEX.y*40. + VERTEX.x*slant*12.)*scale;
	vec4 view = VIEW_MATRIX*vec4(pos,1.);
	depth_view = -view.z;
	POSITION = preparing ? vec4(3.,3.,1.,1.) : PROJECTION_MATRIX*view;
	opacity = smoothstep(.0,.23,phase)*(1.-smoothstep(.58,1.,phase));
	opacity *= smoothstep(7.,52.,depth_view)*strength*(.159+.138*key.z);
	opacity *= .68+.32*sin(9.*theta+distance_m*.008+clock*.12);
	pigment = mix(vec3(.225,.296,.357),vec3(.24,.168,.104),dust);
	if (night) { pigment *= vec3(.084,.12,.175); }
}

void fragment() {
	vec2 p = 2.*UV-1.;
	float edge = 1.-smoothstep(.14,1.,dot(p,p));
	vec3 coord = vec3(p*vec2(.55,.34)+seed.xz,seed.y+.044*age);
	float turbulence = textureLod(field,coord,0.).r;
	turbulence += .28*(textureLod(field,coord.zxy*3.73,0.).r-.5);
	float cloud = smoothstep(.29,.71,turbulence);
	float depth = textureLod(screen_depth,SCREEN_UV,0.).r;
	vec4 end = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1.,depth,1.);
	float soft = smoothstep(0.,12.,-end.z/max(1e-7,end.w)-depth_view);
	ALBEDO = pigment*(.8+.36*turbulence);
	ALPHA = edge*cloud*opacity*soft;
}
