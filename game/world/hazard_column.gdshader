// SPDX-License-Identifier: GPL-3.0-only
// Uma única célula convectiva no mundo. Integra o ar até a primeira
// superfície opaca, mesmo que o observador atravesse o núcleo.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

uniform bool preparing = false;
uniform bool night;
uniform bool hail;
uniform bool inside;
uniform vec3 center;
uniform vec3 forward;
uniform vec3 light_dir;
uniform float clock;
uniform float strength;
uniform int quality;
uniform sampler2D depth_buffer : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform sampler3D field : repeat_enable, filter_linear;

void vertex() {
	POSITION = vec4(preparing ? vec2(3.) : VERTEX.xy, 1., 1.);
}

float mist(vec3 location) {
	return textureLod(field, location, 0.).r;
}

float ground(vec2 xz) {
	vec2 pos = mod(xz + vec2(16384.), 32768.);
	return max(-18., textureLod(terrain,(pos/16.+.5)/2049.,0.).r);
}

// Limita a integração à elipsoide envolvente, inclusive acima das nuvens.
vec2 limits(vec3 eye, vec3 ray, float stop) {
	vec3 radii = hail ? vec3(1410.,1360.,1410.) : vec3(2220.,1570.,2220.);
	vec3 at = (eye-vec3(0.,790.,0.)) / radii;
	vec3 v = ray / radii;
	float a = dot(v,v);
	float b = dot(v,at);
	float d = b*b - a*(dot(at,at)-1.);
	if (d <= 0.) { return vec2(0.); }
	return vec2(max(inside ? 1.15 : .1,(-b-sqrt(d))/a),min(stop,(-b+sqrt(d))/a));
}

vec4 cell(vec3 eye, vec3 ray, float stop, float jitter) {
	vec2 span = limits(eye,ray,stop);
	if (span.y <= span.x) { return vec4(0.); }
	int samples = quality == 0 ? 14 : (quality == 1 ? 23 : 32);
	float step_size = (span.y-span.x)/float(samples);
	float optical = 1.;
	vec3 light = vec3(0.);
	vec2 right = vec2(-forward.z,forward.x);
	float sun = pow(max(.0,dot(light_dir,ray)),6.);
	vec3 tint = night ? vec3(.078,.13,.212) : vec3(1.);
	vec3 horizon = night ? vec3(.026,.048,.094) : vec3(.36,.48,.62);
	float top = hail ? 1650. : 2090.;
	float width = hail ? 1225. : 1830.;
	for (int i=0; i<samples; i++) {
		float along = span.x + (float(i)+.5+jitter)*step_size;
		vec3 p = eye + ray*along;
		float r = length(p.xz);
		if (r > width || p.y > top) { continue; }
		float edge = 1.-smoothstep(width*.63,width,r);
		vec3 glow = vec3(0.);
		float density = 0.;
		// Base côncava, com massa superior em expansão e luz na borda.
		if (p.y > 218.) {
			vec3 q = p / vec3(2270.,1900.,2270.);
			q.y += clock*.0029;
			float bowl = mist(q + vec3(.17,.31,.15));
			float detail = mist(q.yxz*3.66+vec3(.17,-.0027*clock,.51));
			float rough = bowl + .31*(detail-.5);
			float bottom = (hail ? 431. : 427.) + .00008*r*r - 473.*(rough-.49);
			float cloud = smoothstep(bottom-52.,bottom+98.,p.y);
			cloud *= 1.-smoothstep(top-534.,top,p.y+345.*(.5-rough));
			cloud *= smoothstep(.28,.64,rough+.13)*edge;
			float high = smoothstep(620.,top-150.,p.y);
			float back = dot(light_dir.xz,p.xz) / width;
			float shade = clamp(.83*high+.24*back+.53*(1.-edge)+.48*(.63-detail),.0,1.);
			vec3 base = mix(vec3(.044,.061,.085),vec3(.49,.546,.62),shade);
			base += vec3(.13,.117,.096)*sun*(1.-cloud);
			density = .012*cloud;
			glow = base * density;
		}
		// Cortinas com duas escalas de estrias. No granizo, a seção estreita
		// acompanha a orientação no disparo, mesmo se o avião fizer uma curva.
		if (p.y < 1070. && r < (hail ? 655. : 1080.)) {
			vec3 shaft = p;
			shaft.y += clock*(hail ? 15. : 18.);
			vec2 cross_section = hail ? vec2(dot(p.xz,right),dot(p.xz,forward.xz))/vec2(104.,485.) : p.xz/479.;
			float flare = 1.+smoothstep(290.,966.,p.y)*.46;
			float u = length(cross_section)/flare;
			vec3 stripes = shaft/vec3(687.,3740.,550.);
			float breaks = mist(stripes);
			float band = mist(stripes.zxy*vec3(5.9,5.9,2.28));
			float veil = 1.-smoothstep(.24,1.39,u+.72*(.48-breaks));
			float ribbons = smoothstep(.38,.63,breaks+.48*(band-.52));
			// Listras largas o suficiente para evitar anéis vistos de fora.
			float strands = mist(shaft/vec3(318.,3590.,1970.) + vec3(.05,.04,.17));
			float streaks = smoothstep(.34,.71,strands);
			float water = veil * (.17 + .33*ribbons + .57*streaks + .22*band);
			water *= (1.-smoothstep(562.,1070.,p.y))*(hail ? .00263 : .00259);
			water *= 1.+.75*smoothstep(121.,356.,p.y);
			vec3 grey = mix(vec3(.047,.073,.102), vec3(.19,.24,.284), .09+.45*streaks+band*.35+.13*sun);
			glow += grey*water;
			density += water;
			// A lâmina de spray segue o relevo. O escoamento se abre no
			// solo e levanta poeira na borda mais seca do núcleo.
			if (!hail && p.y < 248.) {
				float h = center.y + p.y-ground(center.xz+p.xz);
				vec2 radial = p.xz/max(1.,r);
				vec2 blown = p.xz-radial*clock*11.4;
				float gust = mist(vec3(blown.x*.00186,h*.004,blown.y*.00186));
				float lift = 14.+gust*65.;
				float pool = 1.-smoothstep(.0,lift,h);
				pool *= 1.-smoothstep(557.,1065.,r);
				float outflow = (gust*.0017 + .00026) * pool;
				vec3 dust = mix(vec3(.203,.281,.35),vec3(.248,.181,.093),smoothstep(285.,586.,r));
				glow += dust*outflow;
				density += outflow;
			}
		}
		if (density > .0) {
			float opacity = 1.-exp(-density*step_size*strength);
			vec3 source = glow/max(1e-7,density);
			source = mix(source*tint,horizon,1.-exp(-along*.000092));
			light += source*optical*opacity;
			optical *= 1.-opacity;
			if (optical < .017) { break; }
		}
	}
	// Sombra difusa na superfície alcançada pelo raio. As clareiras no
	// limite do vale continuam ensolaradas. O painel fica fora dessa faixa.
	if (!night && stop < 6500.) {
		vec3 end = eye + ray*stop;
		float cover = (1.-smoothstep(.39,1.,length(end.xz)/width)) * (1.-smoothstep(370.,650.,end.y));
		float shadow = cover*strength*(inside ? smoothstep(1.25,1.86,stop) : 1.)*.71;
		light += vec3(.012,.024,.039)*shadow*optical;
		optical *= 1.-shadow;
	}
	return vec4(light / max(.0001,1.-optical),1.-optical);
}

void fragment() {
	float depth = textureLod(depth_buffer,SCREEN_UV,.0).r;
	vec4 point = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
	vec3 p = point.xyz/max(1e-7,point.w);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX)*p);
	float seed = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711,.00584))));
	vec4 layer = cell(CAMERA_POSITION_WORLD-center,ray,length(p),.067*(seed-.5));
	ALBEDO = layer.rgb;
	ALPHA = layer.a;
}
