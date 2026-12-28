shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://world/airfield.gdshaderinc"

uniform sampler2D elevation : filter_nearest, repeat_disable;
uniform sampler2D countryside : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D biomes : filter_linear_mipmap, repeat_disable;
uniform sampler2D grass : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pasture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crags : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet = 0.0;
varying vec3 world;
varying vec3 n;

void vertex() {
	vec2 p = mod(round(MODEL_MATRIX[3].xz)+16384.,32768.)-16384.+VERTEX.xz;
	ivec2 c = ivec2(round(p / 16.0)) + ivec2(1024);
	float h = texelFetch(elevation, c, 0).r;
	ivec2 dx = ivec2(1, 0);
	float x = texture(elevation,(vec2(c-dx)+0.5)/2049.0).r - texture(elevation,(vec2(c+dx)+0.5)/2049.0).r;
	float z = texture(elevation,(vec2(c-dx.yx)+0.5)/2049.0).r - texture(elevation,(vec2(c+dx.yx)+0.5)/2049.0).r;
	VERTEX.y += h;
	world = vec3(p.x, VERTEX.y, p.y);
	n = normalize(vec3(x, 32., z));
	NORMAL = n;
}

void fragment() {
	vec2 uv = (world.xz / 16.0 + 1024.5) / 2049.0;
	// Small scale domain warp breaks up the straight image-grid boundaries.
	vec2 breakup = texture(grass,world.xz/336.).rg-vec2(.38);
	uv += breakup*27./32784.;
	vec3 c = texture(countryside, uv).rgb;
	vec3 biome = texture(biomes, uv).rgb;
	float distance_m = length(VERTEX);
	vec2 p = world.xz;
	vec2 rotated = mat2(vec2(.912, .41), vec2(-.41, .912)) * p;
	float macro = texture(pasture, rotated / 464.0).g;
	float mid = texture(grass, p / 72.0).g;
	float fine = texture(pasture, rotated / 5.5).g;
	float detail = clamp(.56 * mid/.38 + .61 * fine/.505 - .17, .29, 1.75);
	float rows = mix(rotated.x, rotated.y, step(0.53,biome.b)) + 2.5 * sin(p.y * 0.023);
	float crops = smoothstep(0.0, .38, biome.b) * (1. - biome.g) * (1. - biome.r);
	crops *= smoothstep(.0,54., max(abs(p.x-60.)-184.,abs(p.y)-705.));
	float furrows = sin(rows * 2.04) * (1.0 - smoothstep(.3, 2.85, fwidth(rows)));
	float cut = smoothstep(.21,.29,abs(fract(rows*.041)-.5))-.5;
	float tyre = 1.-smoothstep(.009,.033+fwidth(rows)*.03,
			abs(abs(fract(rows*.041)-.5)-.052));
	float swath = (.086*cut - .134*tyre) * (1.-smoothstep(2.5,10.,fwidth(rows)));
	detail *= 1.0 + crops * (swath + .132 * furrows);
	c *= detail * (.5 + macro) * (.93 + .42*breakup.y);
	// High-frequency canopy detail extends the instanced forests into the distance.
	float tuft = texture(grass,rotated/151. + breakup*.04).r;
	c *= 1. + biome.g * clamp((tuft-.365)*2.17 + (mid-.39)*.59,-.46,.54);
	// Triplanar cliffs remove the stretch of overhead imagery near escarpments.
	vec3 k = pow(abs(normalize(n)), vec3(5.0));
	k /= max(0.0001, k.x + k.y + k.z);
	float rock = texture(crags, world.zy/42.).g * k.x + texture(crags, p/52.).g * k.y + texture(crags, world.xy/45.).g * k.z;
	vec3 strata = world + vec3(0.,world.x*.14 + 7.*sin(world.z*.026),0.);
	float ravine = texture(crags, strata.zy/vec2(374.,225.)).r*k.x +
			texture(crags, p/267.).g * k.y + texture(crags,strata.xy/vec2(529.,207.)).r*k.z;
	float patch = smoothstep(.05,.93,biome.r + (ravine-.332)*.84 + .37*breakup.r);
	float cliff = pow(max(rock * 3.17, .17),1.54) * pow(max(ravine*3.01,.12),1.84);
	c = mix(c, c * vec3(.94,.965,1.08) * clamp(cliff,.2,2.3) * (mid+.55), patch);
	float bank = 1.0 - smoothstep(-17.8,-16.7,world.y + mid * .42);
	c = mix(c, vec3(.25,.17,.082) * detail, bank);
	// Large soft moving cloud shadows, anchored in the world.
	vec2 sky_uv = p/11200.0 + vec2(TIME*.00048, .0);
	float cloud = textureLod(pasture, sky_uv, 5.35).g;
	cloud += .25 * (textureLod(grass, sky_uv*2.46, 4.2).g-.38);
	c *= mix(vec3(.54,.60,.72), vec3(1.08,1.06,1.),smoothstep(.435,.531,cloud));
	float aa = clamp(length(fwidth(p)) * .35,.016,2.3);
	c = lanes(p, c*.58, aa, detail, smoothstep(.915,.985,normalize(n).y));
	if (abs(p.y) < 2360. && p.x > -3810. && p.x < 2280.) {
		c = airfield(p,c,aa,detail);
	}
	ALBEDO = c * (1. - wet * .17);
	float tarmac = max(box2(p,vec2(15.,600.),aa),box2(p-vec2(57.,0.),vec2(6.,509.),aa));
	float sheen = tarmac * (.52 + .48*smoothstep(.38,.62,fine));
	ROUGHNESS = .95 - wet * (.26 + .43*sheen);
	SPECULAR = .14 + .28*sheen*wet;
}
