// SPDX-License-Identifier: GPL-3.0-only
// A small local fold is superimposed on the displacement of the spar.
// Values are local to the part and stay fixed after detachment.
instance uniform vec4 strike;
instance uniform vec4 dent;
instance uniform vec2 seams;
instance uniform vec4 soil;
varying vec3 local;
varying float crushed;

float impact_grain(vec3 p) {
	p = fract(p * vec3(.103, .107, .113));
	p += dot(p, p.zyx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	float a = mix(impact_grain(i), impact_grain(i + vec3(1,0,0)), t.x);
	float b = mix(impact_grain(i + vec3(0,1,0)), impact_grain(i + vec3(1,1,0)), t.x);
	float c = mix(impact_grain(i + vec3(0,0,1)), impact_grain(i + vec3(1,0,1)), t.x);
	float d = mix(impact_grain(i + vec3(0,1,1)), impact_grain(i + vec3(1)), t.x);
	return mix(mix(a, b, t.y), mix(c, d, t.y), t.z);
}

float crumple(inout vec3 p, inout vec3 n) {
	float d = length(local);
	float reach = max(dent.w, 0.001);
	float falloff = 1.0 - smoothstep(0.0, reach, d);
	vec3 q = local * (21. / reach) + dent.xyz * 26.;
	// Off-axis compression folds. The tapered, irregular ridges are fixed
	// in part space even when the fragment starts tumbling.
	float wave = dot(q,vec3(.72,.81,.48)) + .69 * sin(q.z-q.y*.54);
	float folds = 1. - 2. * abs(sin(wave + .73*cos(q.x*.5 + q.y*.76)));
	float ripples = .089 * folds - .041 * cos(q.z*1.37 - q.x + q.y*.4);
	float gain = falloff * strike.w;
	// Adjacent assemblies share the same deformed bulkhead, even when
	// only one skin is dented. Let scuffing reach beyond the local fold.
	float depth = gain;
	if (seams.y > seams.x) {
		float z = local.z + strike.z;
		depth *= smoothstep(.024, .253, min(z - seams.x, seams.y - z));
	}
	p += dent.xyz * depth * (1.0 + ripples);
	n = normalize(n + depth * (.46 * local / reach + folds * vec3(.18, .23, .19)));
	return gain;
}

void scuff(inout vec3 pigment, inout float rough, inout float metallic, inout vec3 normal,
		inout float coat, vec3 vertex, vec3 field) {
	// A sharp crease has a bright, stripped crown and a darker compressed
	// side. Two oblique families of folds buckle about the point of impact.
	vec3 p = local / max(.33,dent.w) + dent.xyz * 2.3;
	float crimp = noise3(p * 6.8) - .5;
	float grain = noise3(p * 27.1) - .5;
	float a = dot(p,vec3(3.31,4.75,1.16)) + crimp*.72 + grain*.086;
	float b = dot(p,vec3(1.74,-2.26,3.98)) - crimp*.63 + grain*.12;
	vec2 fold = abs(fract(vec2(a,b)) - .5);
	float edge = min(fold.x,fold.y + .043*crimp);
	float apex = 1. - smoothstep(.0,.057,edge);
	float side = 1. - smoothstep(.015,.335,edge);
	float pressure = smoothstep(.024,.69,crushed);
	float height = (apex*.0037 + side*.007 + crimp*.014 + grain*.0041) * pressure;
	// Surface gradient in view space. Derivatives keep the shading on the
	// underlying curved part without storing a tangent map for every UV seam.
	vec3 dx = dFdx(vertex);
	vec3 dy = dFdy(vertex);
	vec3 u = cross(dy,normal);
	vec3 v = cross(normal,dx);
	float det = dot(dx,u);
	vec3 slope = (dFdx(height)*u + dFdy(height)*v) * sign(det) / max(1.e-11,abs(det));
	normal = normalize(normal - slope / max(1.,.64*length(slope)));
	float grain_line = noise3(p*vec3(172.,114.,12.) + crimp*.47);
	float cut = smoothstep(.61,.84,grain_line + field.g*.18);
	float scar = crushed + pressure * (.39*crimp + .32*grain + .12*side + .16*cut);
	float chipped = smoothstep(.37,.56,scar + .064*field.r);
	float bare = smoothstep(.52,.78,scar + .15*apex + .27*cut + .29*grain) *
			smoothstep(.15,.52,crushed);
	vec3 primer = vec3(.112,.108,.064)*(.86 + grain + field.b*.18);
	vec3 alloy = vec3(.32,.341,.348)*(.75 + .31*cut + grain*.64 + .42*apex);
	pigment = mix(pigment,primer,chipped);
	pigment = mix(pigment,alloy,bare);
	pigment *= 1. - pressure * (.13*side + .27*max(.0,1.-apex)*side);
	rough = mix(mix(rough,.78,chipped),.49-.18*apex+.12*grain,bare);
	metallic = mix(mix(metallic,.19,chipped),.74,bare);
	coat *= 1. - max(chipped,bare);
}

void contamination(inout vec3 pigment, inout float rough, inout float metallic,
		inout vec3 normal, inout float coat, vec3 field, vec3 tx, vec3 ty) {
	vec3 q = local + strike.xyz - soil.xyz;
	float mass = abs(soil.w);
	// Debris fans out aft. Across a wheel pant or a wing tip the deposit
	// is much narrower than the swipe in the direction of travel.
	float along = q.z > .0 ? .91 : 1.69;
	float d = length(q * vec3(1.67,2.63,along)) / (.69 + .43*mass);
	if (d < 1.34) {
		float lump = noise3(q*8.64 + soil.w*1.79) - .5;
		float chip = noise3(q*vec3(45.,69.,26.) + lump) - .5;
		float straw = noise3(vec3(q.x+.094*q.z,q.y-.071*q.z,q.z) * vec3(129.,163.,10.)) - .5;
		float grit = field.g*.34 + field.r*.41 + chip;
		float falloff = 1. - smoothstep(.0,1.29,d);
		float smear = mass * falloff;
		float cover = smoothstep(.21,.74,smear + falloff*(lump*.79 + straw*.57 + grit*.61));
		float damp = smoothstep(.43,.87,smear + .31*lump+.32*chip);
		vec3 earth = mix(vec3(.137,.069,.033),vec3(.043,.019,.009),damp);
		if (soil.w < .0) {
			earth = mix(vec3(.105,.086,.035),vec3(.033,.038,.012),damp);
			float blades = smoothstep(.22,.39,straw+.09*grit);
			earth = mix(earth,vec3(.119,.133,.034),blades);
		}
		earth *= .92 + grit*.51 + lump*.53;
		float amount = clamp(smear*.36 + cover*min(.87,mass*1.48),.0,1.);
		pigment = mix(pigment,earth,amount);
		normal = normalize(normal + amount*(tx*(field.r*.48+chip*.29)+ty*(field.g*.49+straw*.38)));
		rough = mix(rough,.885-damp*.27+grit*.109,amount);
		metallic *= 1. - amount;
		coat *= 1. - amount;
	}
}
