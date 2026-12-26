shader_type canvas_item;
// Draws pixel art at any scale or angle with crisp pixels: each art pixel stays a flat
// block, and only the one screen pixel where two blocks meet is blended. Plain nearest
// filtering would make the pixels uneven and shimmer as the camera moves.
// Untextured drawing (circles, arcs, lines) passes through unchanged.

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 seam = floor(p + 0.5);
	vec2 blend = clamp((p - seam) / max(fwidth(p), vec2(1e-5)), -0.5, 0.5);
	COLOR = tint * texture(TEXTURE, (seam + blend) * TEXTURE_PIXEL_SIZE);
}
