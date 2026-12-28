shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://world/airfield.gdshaderinc"
#include "res://world/crops.gdshaderinc"

uniform sampler2D elevation : filter_nearest, repeat_disable;
uniform sampler2D countryside : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D biomes : filter_linear_mipmap, repeat_disable;
uniform sampler2D grass : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pasture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crags : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D undergrowth : filter_linear_mipmap, repeat_enable;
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
	vec3 patchwork = texture(grass,world.xz/336.).rgb-vec3(.446,.381,.143);
	vec2 breakup = vec2(patchwork.r + .066,patchwork.g);
	uv += breakup*27./32784.;
	vec3 c = texture(countryside, uv).rgb;
	vec3 biome = texture(biomes, uv).rgb;
	vec3 surface = normalize(n);
	vec2 p = world.xz;
	vec2 rotated = mat2(vec2(.912, .41), vec2(-.41, .912)) * p;
	float macro = texture(pasture, rotated / 464.0).g;
	float mid = texture(grass, p / 72.0).g;
	float fine = texture(pasture, rotated / 5.5).g;
	float detail = clamp(.56 * mid/.38 + .61 * fine/.505 - .17, .29, 1.75);
	vec3 brush = texture(undergrowth, p / 246. + rotated * .00033 + breakup * .023, .23).rgb - .5;
	float hedge;
	c = cultivate(c, biome, world, rotated, patchwork, surface.y, mid-.381, macro-.505, brush.b, hedge);
	c *= detail * (.42 + 1.16 * macro) * (.94 + .66 * breakup.y);
	// Low scrub fills the gaps below the 3D foliage. Its normal and
	// occlusion remain readable beyond the last geometry on the hillside.
	float thicket = max(biome.g, hedge) * (1. - smoothstep(.26, .77, biome.r));
	float shade = clamp(1. + 2.08 * brush.b + .83 * patchwork.z + 1.07 * (mid - .38), .36, 1.79);
	c *= mix(vec3(1.), vec3(1.27, .91, .87) * shade, thicket);
	c = mix(c, vec3(dot(c,vec3(.30, .61, .09))), .105 + .055 * thicket);
	float relief = .91 * thicket;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(brush.x, .0, brush.y) * relief);
	// Triplanar cliffs remove the stretch of overhead imagery near escarpments.
	// Skip the six rock lookups in low-gradient meadows and on the runway.
	float stone = max(biome.r, .95 - surface.y);
	if (stone > .0) {
		vec3 k = pow(abs(surface), vec3(5.0));
		k /= max(0.0001, k.x + k.y + k.z);
		float rock = texture(crags, world.zy/42.).g * k.x + texture(crags, p/52.).g * k.y + texture(crags, world.xy/45.).g * k.z;
		vec3 strata = world + vec3(0.,world.x*.14 + 7.*sin(world.z*.026),0.);
		float ravine = texture(crags, strata.zy/vec2(374.,225.)).r*k.x +
				texture(crags, p/267.).g * k.y + texture(crags,strata.xy/vec2(529.,207.)).r*k.z;
		float patch = smoothstep(.05,.93,biome.r + (ravine-.332)*.84 + .37*breakup.r);
		float cliff = pow(max(rock * 3.17, .17),1.54) * pow(max(ravine*3.01,.12),1.84);
		c = mix(c, c * vec3(.94,.965,1.08) * clamp(cliff,.2,2.3) * (mid+.55), patch * smoothstep(.0,.07,stone));
	}
	float bank = 1.0 - smoothstep(-17.8,-16.7,world.y + mid * .42);
	c = mix(c, vec3(.25,.17,.082) * detail, bank);
	// Large soft moving cloud shadows, anchored in the world.
	vec2 sky_uv = p/11200.0 + vec2(TIME*.00048, .0);
	float cloud = textureLod(pasture, sky_uv, 5.35).g;
	cloud += .25 * (textureLod(grass, sky_uv*2.46, 4.2).g-.38);
	c *= mix(vec3(.54,.60,.72), vec3(1.08,1.06,1.),smoothstep(.435,.531,cloud));
	float aa = clamp(length(fwidth(p)) * .35,.016,2.3);
	c = lanes(p, c*.58, aa, detail, smoothstep(.915,.985,surface.y));
	if (abs(p.y) < 2360. && p.x > -3810. && p.x < 2280.) {
		c = airfield(p,c,aa,detail);
	}
	ALBEDO = c * (1. - wet * .17);
	float tarmac = max(box2(p,vec2(15.,600.),aa),box2(p-vec2(57.,0.),vec2(6.,509.),aa));
	float sheen = tarmac * (.52 + .48*smoothstep(.38,.62,fine));
	ROUGHNESS = .95 - wet * (.26 + .43*sheen);
	SPECULAR = .14 + .28*sheen*wet;
}
