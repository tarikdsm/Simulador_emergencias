// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode blend_add,unshaded,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled;

uniform bool preparing = false;
uniform float flash = 0.;
uniform float rain = 0.;
varying flat vec3 tint;

void vertex() {
	vec3 loc = MODEL_MATRIX[3].xyz;
	vec3 offset = CAMERA_POSITION_WORLD - loc;
	float d = length(offset);
	vec3 p = (VIEW_MATRIX*vec4(loc,1.)).xyz;
	float pixel = 2.*abs(p.z/PROJECTION_MATRIX[1][1])/VIEWPORT_SIZE.y;
	float kind = INSTANCE_CUSTOM.x;
	float lens = .083;
	float apparent = .8;
	vec3 colour = vec3(1.,.93,.72);
	float falloff = 1.-smoothstep(2050.,6400.,d);
	if (kind == 0.) {
		falloff *= 1.-.54*smoothstep(700.,4000.,d);
	} else if (kind == 1.) {
		// Uma mesma luminária mostra o início da pista de fora e o fim de dentro.
		colour = offset.z * sign(loc.z) > 0. ? vec3(.01,1.15,.19) : vec3(1.,.012,.002);
	} else if (kind == 2.) {
		colour = vec3(.025,.18,1.15);
		lens = .058;
		apparent = .64;
		falloff *= 1.-smoothstep(920.,3500.,d);
	} else if (kind == 3.) {
		falloff *= smoothstep(.0,.66,offset.z*sign(loc.z)/max(.1,d));
		colour = vec3(.77,.75,.68)*(1.-.72*smoothstep(480.,2000.,d));
		apparent = .76;
	} else if (kind == 4.) {
		colour = vec3(1.0,.74,.39);
		lens = .18;
		apparent = 1.19;
	} else if (kind == 5.) {
		colour = vec3(1.68,.013,.001)*flash;
		lens = .19;
		apparent = 1.03;
	} else if (kind == 6.) {
		colour = vec3(.83,.37,.081);
		lens = .19;
		apparent = .72;
		falloff *= smoothstep(40.,310.,d)*(1.-smoothstep(1600.,3950.,d));
	}
	tint = colour * falloff * exp(-d*(.000092+rain*.00062));
	float diameter = 11.*max(apparent*pixel,lens);
	// O relevo e a cabine ocluem a luz. Deslocamos ligeiramente a lente
	// para que o próprio poste não bloqueie o centro do foco.
	p *= 1.-min(.021,2.2*lens/max(d,.1));
	p.xy += (UV-.5)*diameter;
	if (preparing || dot(tint,tint)<.00001) p = vec3(0.,0.,-1.);
	POSITION = PROJECTION_MATRIX*vec4(p,1.);
}

void fragment() {
	vec2 v = (UV-.5)*11.;
	float r = dot(v,v);
	ALBEDO = tint;
	ALPHA = 1.33*exp(-r*1.05) + .16*exp(-r*.37) + .035*exp(-r*.102);
}
