shader_type canvas_item;
// Paints the grass for PixelLayer, one fragment per art pixel. Each fragment is mapped
// back from the broadcast view to the flat pitch (the inverse of PitchProjection.ground),
// so the mowing stripes and wear follow the pitch whatever its size.

uniform vec2 half_size;      // pitch half-length and half-width, world px
uniform float near_scale;
uniform float far_scale;
uniform float vspan;
uniform float pixel;         // canvas px per art pixel
uniform float stripe;        // mowing stripe width, world px
uniform float goal_wear;     // reach of the worn patch in front of goal, world px

uniform vec3 light_a : source_color;
uniform vec3 light_b : source_color;
uniform vec3 dark_a : source_color;
uniform vec3 dark_b : source_color;
uniform vec3 outside_a : source_color;
uniform vec3 outside_b : source_color;
uniform vec3 worn : source_color;
uniform vec3 bare : source_color;

uniform sampler2D wear_map : filter_linear, repeat_disable, hint_default_black;   // see PitchWear
uniform vec2 wear_area = vec2(1.0);    // half the size of what the map covers, world px

varying vec2 canvas;

void vertex() {
	canvas = VERTEX;
}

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

void fragment() {
	float s = far_scale + (canvas.y / vspan + 0.5) * (near_scale - far_scale);
	float t = (near_scale / s - 1.0) / (near_scale / far_scale - 1.0);
	vec2 world = vec2(canvas.x / s, half_size.y * (1.0 - 2.0 * t));

	vec2 cell = floor(canvas / pixel);
	float grain = hash(cell + 500.0);
	bool lit = mod(floor((world.x + half_size.x) / stripe), 2.0) < 0.5;
	bool inside = abs(world.x) <= half_size.x && abs(world.y) <= half_size.y;
	vec3 base = inside ? (lit ? light_a : dark_a) : outside_a;
	vec3 tuft = inside ? (lit ? light_b : dark_b) : outside_b;

	// Tufts: short upright flecks, gathered in loose clumps.
	float clump = noise(world / 46.0);
	float fleck = hash(floor(cell / vec2(1.0, 2.0)) + 900.0);
	COLOR = vec4(fleck < 0.03 + 0.16 * smoothstep(0.45, 0.8, clump) ? tuft : base, 1.0);

	// Wear in each goalmouth, breaking up towards its edge.
	vec2 from_goal = vec2(half_size.x - abs(world.x), world.y * 0.8);
	float wear = 1.0 - length(from_goal) / goal_wear;
	if (inside && wear * 0.75 + noise(world / 14.0) * 0.35 - 0.38 > grain * 0.55) {
		COLOR.rgb = worn;
	}

	// Wear from this match: scuffed grass, then thin grass, then bare ground, always with some grass left.
	float used = texture(wear_map, world / wear_area * 0.5 + 0.5).r;
	if (used > 0.0) {
		float patchy = used * (0.55 + 0.9 * noise(world / 9.0)) - grain * 0.5;
		if (patchy > 0.42) {
			COLOR.rgb = bare;
		} else if (patchy > 0.2) {
			COLOR.rgb = worn;
		} else if (patchy > 0.05) {
			COLOR.rgb = mix(COLOR.rgb, worn, 0.45);
		}
	}
}
