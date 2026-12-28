shader_type sky;

uniform sampler2D panorama : filter_linear, repeat_enable, source_color;

void sky() {
	vec3 radiance = texture(panorama, SKY_COORDS).rgb;
	// Keep the photographic sun out of diffuse lighting. DirectionalLight3D
	// supplies the single solar source and casts shadows in the same direction.
	if (AT_CUBEMAP_PASS) {
		radiance = min(radiance, vec3(1.85));
	}
	COLOR = radiance;
}
