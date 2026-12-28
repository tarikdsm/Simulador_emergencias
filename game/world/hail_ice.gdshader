// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled;

// O gelo e sua cauda são uma única malha. Os seis locais de ricochete vêm
// do registro da física e não do último quadro que a GPU chegou a desenhar.
uniform bool preparing = false;
uniform bool shatter = false;
uniform bool night;
uniform float age;
uniform float rate;
uniform vec3 ice;
uniform vec3 flow;
uniform vec3 center;
uniform vec3 forward;
uniform vec2 extents;
uniform vec3 light_dir;
uniform float strength;
uniform vec4 recent[6];
uniform int count;
uniform mat3 body;
uniform vec3 origin;
uniform vec3 angular;
uniform vec3 wind;
varying flat vec3 colour;
varying flat float opacity;

vec3 turn(vec3 p, vec3 axis, float c, float s) {
	return p*c + cross(axis,p)*s + axis*dot(axis,p)*(1.-c);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float scar = seed.w*seed.w;
	float radius = .010 + .011*scar;
	vec3 v = flow;
	vec3 relative;
	float fade = 1.;
	float dust = 0.;
	if (shatter) {
		int hit = INSTANCE_ID / 23;
		vec3 p = recent[hit].xyz;
		// Um contato muda de índice na fila de seis, mas conserva o mesmo leque.
		float key = float(INSTANCE_ID % 23) + dot(p,vec3(7.23,1.86,4.78));
		seed = fract(sin(vec4(.87,7.27,9.32,1.18)*key)*413.41);
		scar = seed.w*seed.w;
		float t = recent[hit].w;
		float life = .092 + seed.y*.145;
		fade = hit < count ? 1.-smoothstep(life*.4,life,t) : 0.;
		float lead = -.633 + .158*clamp((abs(p.x)-2.37)/2.94,0.,1.);
		vec3 n = abs(p.x)<.73 ? normalize(vec3(p.x,.76,-.65)) :
			(p.z>lead+.047 ? vec3(0.,1.,0.) : vec3(0.,.08,-.997));
		vec3 incoming = transpose(body)*flow - cross(angular,p);
		vec3 outflow = incoming - 1.38*dot(incoming,n)*n;
		vec3 scatter = normalize(seed.xyz - vec3(.501));
		vec3 spray = scatter*(2.+9.*scar) + n*max(1.,4.-dot(scatter,n)*8.);
		vec3 start = body * (outflow*(.05 + .42*seed.x) + spray);
		vec3 air = start - wind;
		float drag = 1. + (2.2 + 7.*seed.z)*t;
		vec3 travel = (wind + air/drag)*t;
		travel.y -= 4.903*t*t;
		v = wind + air/(drag*drag);
		relative = (origin - CAMERA_POSITION_WORLD) + body*p + travel;
		radius = .002 + .009*seed.z;
		if (INSTANCE_ID % 23 < 3) {
			dust = 1.;
			radius = (.034 + t*.47) * (.65+.52*seed.z);
			fade *= .33 * (1.-smoothstep(.009,.082,t));
		}
	} else {
		// Célula periódica ancorada no mundo. A variação de velocidade cria
		// profundidade. A deriva horizontal já está incluída no centro.
		vec3 shift = vec3(center.x,0.,center.z);
		float varying_speed = 3.26 - 7.5*scar;
		shift.y += age*(-14.26+varying_speed) + .75*(ice.y+14.26);
		shift.xz += vec2(sin(1.2*age+seed.x*21.),cos(1.4*age+seed.z*12.))*.57;
		relative = mod(seed.xyz*36. + shift - CAMERA_POSITION_WORLD,36.)-18.;
		v.y += varying_speed;
		vec3 at = (CAMERA_POSITION_WORLD-center)+relative;
		float x = dot(at,cross(forward,vec3(0.,1.,0.)));
		float u = dot(at,forward)/extents.y;
		float profile = max(0.,1.-x*x/(extents.x*extents.x))*max(0.,1.-u*u);
		profile *= profile * (1.-.84*smoothstep(1.,14.,abs(x)));
		float family = fract(seed.x*33.8 + seed.z*11.2);
		fade = strength * smoothstep(family-.11,family+.11,profile) * smoothstep(0.,.074,profile);
		float d = length(relative);
		radius = max(radius, .00172*d);
		fade *= smoothstep(1.1,1.8,d) * (1.-smoothstep(13.2,17.8,d));
	}
	vec3 eye = -relative / max(.001,length(relative));
	vec3 axis = normalize(seed.xyz-vec3(.497));
	float angle = seed.y*27. + age*(1.+5.*seed.z);
	float c = cos(angle);
	float s = sin(angle);
	float tone = night ? .22 : 1.;
	opacity = fade;
	if (UV.y < -.5) {
		// Cabeça facetada da pedra. Cada face reflete um ponto distinto.
		vec3 n = turn(NORMAL,axis,c,s);
		float sun = max(.0,dot(n,light_dir));
		float rim = pow(1.-abs(dot(n,eye)),2.);
		float glint = pow(max(.0,dot(n,normalize(light_dir+eye))),27.);
		colour = mix(vec3(.31,.48,.57),vec3(.94,1.02,1.07),.34+.55*sun);
		colour += vec3(.54,.64,.81)*rim + vec3(1.85)*glint;
		colour *= tone;
		relative += turn(VERTEX,axis,c,s)*radius;
		opacity *= dust > .5 || dot(n,eye) < 0. ? 0. : .91;
	} else {
		vec3 side = cross(v,eye);
		side /= max(length(side),.001);
		float shutter = (.003 + .0045*seed.y)*rate;
		if (dust > .5) {
			relative += (INV_VIEW_MATRIX[0].xyz*(UV.x-.5)+INV_VIEW_MATRIX[1].xyz*(UV.y-.5))*radius*2.;
		} else {
			relative += 2.*(UV.x-.5)*side*radius*(1.-.74*UV.y) - UV.y*v*shutter;
			opacity *= .46;
		}
		colour = vec3(.72,.86,1.)*tone;
	}
	if (dust > .5) { UV.y += 2.; }
	vec4 pos = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX)*relative,1.);
	POSITION = (preparing || opacity < .003) ? vec4(3.,3.,1.,1.) : pos;
}

void fragment() {
	float alpha = opacity;
	if (UV.y > 1.5) {
		vec2 p = vec2(UV.x-.5,UV.y-2.5);
		alpha *= exp(-14.*dot(p,p));
	} else if (UV.y >= 0.) {
		alpha *= (1.-smoothstep(.11,.5,abs(UV.x-.5))) * (1.-UV.y);
	}
	ALBEDO = colour;
	ALPHA = alpha;
}
