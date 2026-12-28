// SPDX-License-Identifier: GPL-3.0-only
// Survey displacements in metres. At a 64 m step the field boundaries stay
// aligned to the original grass, forest belts and tree positions.
uniform sampler2D parcels : filter_linear, repeat_disable;

vec3 field_seed(vec2 plot) {
	vec3 v = fract((plot.xyx + 413.8) * vec3(.1031, .1737, .1235));
	v += dot(v, v.yzx + 27.1);
	return fract((v.xxy + v.yxx) * v.zyx);
}

// Keep ribbons of freshly turned earth distinct at low altitude. Narrow
// drill lines die out before the broader harvesting passes or the headland.
vec3 cultivate(vec3 soil, vec3 biome, vec3 world, vec2 rotated, vec3 patch,
		float slope, float grain, float broad, float cover, out float hedge) {
	vec2 p = world.xz;
	float lowland = smoothstep(-16., -8., world.y) * (1. - smoothstep(42., 146., world.y));
	float strip = max(abs(p.x - 60.) - 184., abs(p.y) - 705.);
	strip = min(strip, max(abs(p.x + 3650.) - 42., abs(p.y - 1570.) - 477.));
	strip = min(strip, max(abs(p.x - 2120.) - 53., abs(p.y + 260.) - 430.));
	float field = lowland * smoothstep(.885, .984, slope) * smoothstep(3., 42., strip);
	if (field <= .0) {
		hedge = .0;
		return soil;
	}
	vec2 bend = texture(parcels, (p / 64. + 256.5) / 513.).rg;
	const vec2 span = vec2(411., 281.);
	vec2 plot = (rotated + bend) / span;
	vec2 local = (fract(plot) - .5) * span;
	vec3 seed = field_seed(floor(plot));
	vec2 sides = .5 * span - abs(local);
	float border = min(sides.x, sides.y);
	float footprint = length(fwidth(p));
	float aa = max(.1, .45 * footprint);
	float boundary = border + 4. * patch.x + 2. * cover;
	float inside = smoothstep(1., 8. + aa, boundary);
	float edge = 1. - smoothstep(.56, 3.67 + aa, boundary);
	float open = field * (1. - smoothstep(.015, .64, biome.g));
	float tilled = open * inside;
	float weeds = smoothstep(-.16, .14, broad + patch.y + .46 * cover);
	hedge = field * edge * (.18 + .78 * weeds);

	// Some growers follow the contour, others run along the longer side.
	// Compute the width in metres before taking fract() or applying stripes.
	vec2 axis = mix(vec2(1., 0.), vec2(0., 1.), step(.36, seed.x));
	vec2 rows = local - (.66 - seed.z * .52) * bend;
	float cross_row = dot(rows, axis) + (.42 * seed.y - .21) * dot(rows, axis.yx);
	cross_row += (seed.x - .48) * (world.y * 1.8 + 5.6 * sin(dot(rows, axis.yx) * .029));
	float spacing = 1.84 + seed.z * 2.32;
	float pitch = cross_row / spacing;
	float width = fwidth(pitch);
	float fine = (1. - smoothstep(.13, .58, width)) * sin(TAU * pitch);
	float pack = 4. + floor(5. * seed.y);
	float pass_width = width / pack;
	float wheel = abs(fract(pitch / pack) - .5);
	float track = 1. - smoothstep(.004, .018 + pass_width * .55, abs(wheel - .84 / (spacing * pack)));
	track *= 1. - smoothstep(.026, .14, pass_width);
	float cut = (smoothstep(.17, .34, wheel) - .50) * (1. - smoothstep(.18, .55, pass_width));
	float band = (smoothstep(.07, .20, abs(fract(pitch / (pack * 3.)) - .5)) - .74)
			* (1. - smoothstep(.46, 1.25, pass_width));
	float plough = smoothstep(.01, .10, soil.r - soil.g);
	float pasture = (1. - plough) * (1. - smoothstep(.14, .32, seed.y));
	float leafy = (1. - pasture) * smoothstep(.01, .093, soil.g - soil.r);
	float dry = smoothstep(-.12, .23, .53 * patch.z + .78 * broad + .38 * grain);
	float head = smoothstep(5., 14. + aa, boundary - seed.y * 3.);
	float track_edge = 1. - smoothstep(.3, 1.7 + aa, abs(border - (4. + seed.y * 5.)));
	float vis = 1. - smoothstep(4., 11., footprint);
	float brush = 1. - smoothstep(.08, .28, biome.g);
	float fresh = smoothstep(-.20, .23, .4 * patch.z + broad + .41 * cover);
	float work = fine * (.095 + .16 * leafy + .09 * plough) + cut * (.055 + .16 * seed.x)
			+ band * (.10 + .14 * seed.z) - track * (.165 + .17 * leafy);
	vec3 tone = mix(vec3(.90, 1., .94), vec3(1.15, .998, .91), dry);
	tone *= mix(vec3(1.), vec3(.84, .82, .88), leafy);
	tone *= mix(vec3(1.), vec3(.78, .82, .90), plough);
	tone *= 1. + .17 * (fresh - .5) + .25 * (seed.x - .5);
	tone *= 1. + max(-.52, work) * (1. - .95 * pasture) * head * brush;
	tone *= 1. - (1. - head) * (.05 + .08 * plough) - track_edge * vis * .24 * (1. - pasture);
	vec3 crop = mix(soil, soil * tone, tilled);
	// A narrow verge of grass, weeds and exposed soil between parcels.
	vec3 verge = mix(vec3(.237, .163, .073), vec3(.07, .118, .046), weeds);
	return mix(crop, verge, open * edge * .57);
}
