shader_type canvas_item;
// Animates every spectator in one MultiMesh. Per instance:
//   COLOR            shirt colour
//   INSTANCE_CUSTOM  x = atlas row, y = random 0..1, z = side (0 home, 1 away, 2 neutral), w = 1 out in the open

uniform sampler2D kit : filter_linear;
uniform vec2 cells = vec2(5.0, 12.0);   // poses across, looks down
uniform vec2 cheering = vec2(0.0);      // how excited the home and away support are, 0..1
uniform float umbrellas = 0.0;          // share of those in the open under an umbrella
uniform float flashes = 0.0;            // how often cameras go off
uniform float dim = 1.0;                // darkens the stands so the play stands out

varying vec4 shirt;
varying float flash;

void vertex() {
	float person = INSTANCE_CUSTOM.y;
	int side = int(INSTANCE_CUSTOM.z + 0.5);
	float excitement = side == 0 ? cheering.x : (side == 1 ? cheering.y : max(cheering.x, cheering.y) * 0.4);

	float pose = 0.0;
	float hop = 0.0;
	if (excitement > person * 0.9 + 0.05) {
		// Up and jumping, each to their own beat; some keep clapping, a few wave a flag.
		float beat = fract(TIME * (2.2 + person) + person * 7.0);
		pose = person > 0.75 ? 1.0 : (fract(person * 13.0) < 0.2 ? 3.0 : 2.0);
		hop = beat < 0.5 ? 2.0 : 0.0;
	} else if (fract(TIME * 0.05 + person * 31.0) < 0.04) {
		hop = 1.0;   // someone shifts in their seat now and then
	}
	if (pose == 0.0 && INSTANCE_CUSTOM.w > 0.5 && fract(person * 17.0) < umbrellas) {
		pose = 4.0;
	}
	VERTEX.y -= hop;
	float moment = floor(TIME * 12.0);
	flash = fract(sin(person * 913.7 + moment * 0.731 + VERTEX.x * 0.0) * 4371.3) < flashes ? 1.0 : 0.0;
	UV = (vec2(pose, INSTANCE_CUSTOM.x) + UV) / cells;
	shirt = pose == 4.0 && fract(person * 29.0) < 0.5 ? mix(COLOR, vec4(1.0), 0.55) : COLOR;
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 seam = floor(p + 0.5);
	vec2 at = (seam + clamp((p - seam) / max(fwidth(p), vec2(1e-5)), -0.5, 0.5)) * TEXTURE_PIXEL_SIZE;
	vec4 body = texture(TEXTURE, at);
	vec4 cloth = texture(kit, at) * shirt;
	float a = body.a + cloth.a;
	COLOR = vec4((body.rgb * body.a + cloth.rgb * cloth.a) / max(a, 0.001) * dim, min(a, 1.0));
	// A camera going off: a white square at the face.
	vec2 cell = fract(at * cells) * vec2(13.0, 18.0);
	if (flash > 0.5 && abs(cell.x - 6.5) < 2.0 && abs(cell.y - 9.0) < 2.0) {
		COLOR = vec4(2.2, 2.2, 2.4, 1.0);
	}
}
