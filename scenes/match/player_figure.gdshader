shader_type canvas_item;
// Draws one player in their own colours and kit, with the crisp pixels of pixel_art.gdshader.
// PlayerFigure sets the uniforms, and says what is being drawn with the vertex colour's red:
//   0    body or hair sheet: each pixel's red value picks its column of `palette`
//   0.5  kit sheet: where on the garment the pixel is (see tools/sprites/render_player.py)
//   1    an ordinary texture, such as the ball in their hands

const int FRAME = 48;

// Columns of `palette`, each the first of a shadow, middle and highlight colour.
const int PRIMARY = 0;
const int SECONDARY = 3;
const int SOCKS = 6;
const int NUMBER = 9;

// Garments in the kit sheet.
const int TORSO = 0;
const int SLEEVE = 1;

uniform sampler2D palette : filter_nearest;
uniform int pattern = 0;               // KitData.Pattern
uniform int number_rows[5];            // the shirt number, one bit a pixel, left column lowest
uniform ivec2 number_size = ivec2(0);
uniform ivec2 number_at = ivec2(0);    // its top left pixel in the frame
uniform bool number_shown = false;

varying float sheet;

void vertex() {
	sheet = COLOR.r;
}

// Is this spot in the second colour? `across` runs from the player's right to their left,
// `up` from the hem of a jersey, or the cuff of a sleeve, to the shoulder.
bool is_second_colour(int garment, float across, float up) {
	bool torso = garment == TORSO;
	if (garment > SLEEVE) {
		return up > 0.72;                                       // sock tops
	}
	float side = abs(across - 0.5);
	bool cuff = !torso && up < 0.25;
	switch (pattern) {
		case 1: return int(up * (torso ? 6.0 : 3.0)) % 2 == 1;     // hoops
		case 2: return torso ? int(side * 9.0 + 0.5) % 2 == 1 : cuff; // stripes
		case 3: return torso ? abs(across - 0.5 - (up - 0.55) * 0.85) < 0.12 : cuff; // sash
		case 4: return torso ? abs(up - 0.5 - side * 1.1) < 0.1 : cuff; // chevron
		case 5: return across < 0.5;                            // halves
		case 6: return torso ? abs(up - 0.56) < 0.13 : cuff;    // band
		case 7: return !torso || up > 0.74;                     // yoke
		case 8: return !torso;                                  // sleeves
		case 9: return torso ? (across < 0.5) != (up < 0.5) : across < 0.5; // quarters
	}
	return cuff;                                                // plain
}

int kit_column(vec4 data, ivec2 at) {
	int code = int(data.r * 255.0 + 0.5);
	int garment = code / 80;
	int tone = (code % 80) / 20;
	if (garment == TORSO && number_shown) {
		ivec2 cell = at % FRAME - number_at;
		if (all(greaterThanEqual(cell, ivec2(-1))) && all(lessThanEqual(cell, number_size))) {
			bool inside = all(greaterThanEqual(cell, ivec2(0))) && all(lessThan(cell, number_size));
			// The number sits on a plain panel, so that it reads on any pattern.
			return inside && ((number_rows[cell.y] >> cell.x) & 1) == 1 ? NUMBER : PRIMARY + tone;
		}
	}
	bool second = is_second_colour(garment, data.b * 255.0 / 248.0, data.g * 255.0 / 248.0);
	if (garment > SLEEVE) {
		return (second ? SECONDARY : SOCKS) + tone;
	}
	return (second ? SECONDARY : PRIMARY) + tone;
}

// The finished colour of one art pixel, multiplied by its alpha.
vec4 painted(vec4 pixel, ivec2 at) {
	if (sheet < 0.75 && pixel.a > 0.5) {
		int column = sheet < 0.25 ? int(pixel.r * 255.0 + 0.5) : kit_column(pixel, at);
		pixel = texelFetch(palette, ivec2(column, 0), 0);
	}
	return vec4(pixel.rgb * pixel.a, pixel.a);
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 seam = floor(p + 0.5);
	vec2 blend = clamp((p - seam) / max(fwidth(p), vec2(1e-5)), -0.5, 0.5) + 0.5;
	ivec2 b = min(ivec2(seam), textureSize(TEXTURE, 0) - 1);
	ivec2 a = max(ivec2(seam) - 1, ivec2(0));   // the last pixel itself, at the far edges
	vec4 top = mix(painted(texelFetch(TEXTURE, a, 0), a),
			painted(texelFetch(TEXTURE, ivec2(b.x, a.y), 0), ivec2(b.x, a.y)), blend.x);
	vec4 bottom = mix(painted(texelFetch(TEXTURE, ivec2(a.x, b.y), 0), ivec2(a.x, b.y)),
			painted(texelFetch(TEXTURE, b, 0), b), blend.x);
	vec4 mixed = mix(top, bottom, blend.y);
	COLOR = vec4(mixed.rgb / max(mixed.a, 0.001), mixed.a);
}
