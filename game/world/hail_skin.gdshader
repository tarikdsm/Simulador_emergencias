// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// Mantenha os slots de instância de coating.gdshader na mesma ordem.
#include "res://aircraft/structure.gdshaderinc"
#include "res://aircraft/frame.gdshaderinc"
#include "res://aircraft/impact.gdshaderinc"

uniform bool preparing = false;
uniform vec4 marks[14];
uniform int count = 0;
uniform sampler2D paint : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 tone : source_color;
varying vec3 rest;

void vertex() {
	rest = VERTEX + mount.xyz;
	local = VERTEX - strike.xyz;
	flex_wing(VERTEX, NORMAL);
	if (strike.w > 0.) { crumple(VERTEX, NORMAL); }
	// A tinta está na pele original. Só um viés de profundidade de 0,2 mm.
	vec4 pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	pos.z += .0002;
	POSITION = preparing ? vec4(3.,3.,1.,1.) : PROJECTION_MATRIX * pos;
}

void fragment() {
	if (rest.z > -.31) { discard; }
	float closest = 1.;
	float strength = 0.;
	vec3 offset = vec3(0.);
	for (int i = 0; i < count; i++) {
		vec3 p = rest - marks[i].xyz;
		float size = .036 + .058 * marks[i].w;
		vec3 q = p * vec3(.89,1.08,.82) / size;
		float r2 = dot(q,q);
		if (r2 < closest) {
			closest = r2;
			offset = q;
			strength = marks[i].w;
		}
	}
	if (closest >= 1.) { discard; }
	float grain = noise3(offset*6.1);
	float radius = sqrt(closest) * (.93+.14*grain);
	// A normal se inclina para o fundo da depressão e muda de sinal
	// no pequeno ressalto onde a tinta se solta da chapa.
	vec3 lateral = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * offset;
	lateral -= NORMAL * dot(lateral,NORMAL);
	float groove = exp(-68.*(radius-.65)*(radius-.65));
	float slope = 3.2 * exp(-5.9*closest) - groove*.58;
	NORMAL = normalize(NORMAL - lateral * slope * (.57+.84*strength));
	float chips = smoothstep(.39,.78,grain+.45*groove) * (1.-smoothstep(.23,.79,radius));
	vec3 enamel = texture(paint, UV).rgb * tone.rgb;
	float wear = clamp(.13+strength*chips,0.,1.);
	vec3 metal = vec3(.21,.243,.254) + .16*grain;
	ALBEDO = mix(enamel, metal, wear) * (1.-.49*exp(-5.*closest));
	ROUGHNESS = mix(.27,.55,wear);
	METALLIC = .07 + .67*wear;
	CLEARCOAT = (1.-wear)*.44;
	CLEARCOAT_ROUGHNESS = .19;
	ALPHA = 1. - smoothstep(.69,.99,radius);
}
