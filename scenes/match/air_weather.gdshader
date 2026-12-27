shader_type canvas_item;
// Rain and fog between the camera and the pitch, over the whole screen. Thin and pale on
// purpose: the players and the ball have to stay easy to follow. PRESENTATION ONLY.

uniform float pixel = 2.4;       // screen px per art pixel
uniform float rain = 0.0;        // how strong the streaks are
uniform float slant = 0.18;      // sideways px for each px a drop falls
uniform float fog = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.31);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
			mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float streaks(vec2 p, vec2 size, float speed, float thickness, float amount) {
	p.x = floor(p.x + p.y * slant);
	float column = floor(p.x / size.x);
	float y = p.y - floor(TIME * speed * (0.85 + 0.3 * hash(vec2(column, 3.0)))) + hash(vec2(column, 9.0)) * 300.0;
	vec2 id = vec2(column, floor(y / size.y));
	float x = p.x - column * size.x - floor(hash(id + 4.0) * (size.x - 1.0));
	float along = y - id.y * size.y;
	return (hash(id) < amount && abs(x) < 0.5 && along < thickness) ? 1.0 : 0.0;
}

void fragment() {
	vec2 p = floor(FRAGCOORD.xy / pixel);
	vec4 c = vec4(0.0);
	if (fog > 0.0) {
		vec2 q = p / 130.0;
		float bank = noise(q * vec2(0.6, 1.2) + vec2(TIME * 0.05, 0.0)) * 0.6
				+ noise(q * vec2(1.6, 3.0) - vec2(TIME * 0.08, 0.0)) * 0.4;
		// Thicker further away, which is up the screen.
		float thick = mix(0.35, 1.15, 1.0 - SCREEN_UV.y) * mix(0.55, 1.1, bank);
		c = vec4(0.80, 0.84, 0.87, fog * floor(thick * 12.0 + hash(p) * 0.8) / 12.0);
	}
	if (rain > 0.0) {
		float near = streaks(p, vec2(17.0, 58.0), 620.0, 15.0, 0.42);
		float far = streaks(p + 71.0, vec2(9.0, 34.0), 380.0, 7.0, 0.38);
		float a = rain * max(near * 0.55, far * 0.30);
		c = vec4(0.80, 0.88, 0.96, a);
	}
	COLOR = c;
}
