shader_type canvas_item;
// Fills a sprite's shape with the draw colour, for outlines and glows.

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	COLOR = vec4(tint.rgb, tint.a * step(0.5, texture(TEXTURE, UV).a));
}
