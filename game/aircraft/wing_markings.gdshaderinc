// SPDX-License-Identifier: GPL-3.0-only
// The atlas maps |X| on both wings. Only the lettering is asymmetric.
// Sample the mirrored label windows at the original texel-centre axes.
vec2 wing_markings(vec2 uv) {
	bool under = uv.y > .5;
	if ((mount.x < .0) == under) {
		return uv;
	}
	vec2 pixel = uv * vec2(2048.,1024.);
	float y = pixel.y - (under ? 512. : .0);
	float middle = pixel.x < 1150. ? 891.5 : 1403.5;
	if (abs(y-320.5) < 7. && abs(pixel.x-middle) < 22.) {
		pixel.x = 2.*middle-pixel.x;
	} else if (!under && abs(pixel.x-591.5) < 30. && abs(y-152.5) < 13.) {
		pixel.x = 1183.-pixel.x;
	}
	return pixel / vec2(2048.,1024.);
}
