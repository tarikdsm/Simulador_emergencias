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
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz;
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
	vec3 c = texture(countryside, uv).rgb;
	vec3 biome = texture(biomes, uv).rgb;
	float distance_m = length(VERTEX);
	vec2 p = world.xz;
	vec2 rotated = mat2(vec2(.912, .41), vec2(-.41, .912)) * p;
	float macro = texture(pasture, rotated / 464.0).g;
	float mid = texture(grass, p / 72.0).g;
	float fine = texture(pasture, rotated / 5.5).g;
	float detail = clamp(0.49 * (mid / .38) + .43 * (fine / .505) + .08, .34, 1.72);
	float rows = mix(rotated.x, rotated.y, step(0.53,biome.b)) + 2.5 * sin(p.y * 0.023);
	float crops = smoothstep(0.0, .38, biome.b) * (1. - biome.g) * (1. - biome.r);
	float furrows = sin(rows * 2.04) * (1.0 - smoothstep(.3, 2.85, fwidth(rows)));
	detail *= 1.0 + .14 * crops * furrows;
	c *= detail * (.70 + .60 * macro);
	// Triplanar cliffs remove the stretch of overhead imagery near escarpments.
	vec3 k = pow(abs(normalize(n)), vec3(5.0));
	k /= max(0.0001, k.x + k.y + k.z);
	float rock = texture(crags, world.zy/42.).g * k.x + texture(crags, p/52.).g * k.y + texture(crags, world.xy/45.).g * k.z;
	vec3 cliff = vec3(.096,.085,.073) * pow(max(rock * 3.22, .1), 1.44) * (mid + .62);
	c = mix(c, cliff, smoothstep(.14, .98, biome.r));
	float bank = 1.0 - smoothstep(-17.8,-16.7,world.y + mid * .42);
	c = mix(c, vec3(.25,.17,.082) * detail, bank);
	// Large soft moving cloud shadows, anchored in the world.
	float cloud = textureLod(pasture, p / 11500.0 + vec2(TIME*.00065, .0), 5.0).g;
	c *= 0.78 + 0.28 * smoothstep(.425, .55, cloud);
	float aa = clamp(length(fwidth(p)) * .35,.016,2.3);
	c = lanes(p, c*.63, aa, detail);
	if (abs(p.y) < 2360. && p.x > -3810. && p.x < 2280.) {
		c = airfield(p,c,aa,detail);
	}
	ALBEDO = c * (1. - wet * .17);
	ROUGHNESS = .95 - wet * .26;
	SPECULAR = .20;
}
