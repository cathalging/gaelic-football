shader_type canvas_item;
// What lies outside the ground, in the light of the hour. Lit windows keep their own brightness,
// so they stand out in the dark. Otherwise as pixel_art.gdshader.

uniform vec3 light = vec3(1.0);
uniform vec3 window : source_color;
uniform vec3 window_light = vec3(1.0);

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 seam = floor(p + 0.5);
	vec2 blend = clamp((p - seam) / max(fwidth(p), vec2(1e-5)), -0.5, 0.5);
	COLOR = texture(TEXTURE, (seam + blend) * TEXTURE_PIXEL_SIZE);
	COLOR.rgb *= distance(COLOR.rgb, window) < 0.12 ? window_light : light;
}
