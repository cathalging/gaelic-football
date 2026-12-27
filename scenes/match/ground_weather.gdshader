shader_type canvas_item;
// The weather lying on the grass: cloud shadows, frost, puddles and the splashes of rain, and
// the pools of floodlight. Drawn over the pitch and under the players, in the players' pixels.
// Each part is off at 0. PRESENTATION ONLY.

uniform float pixel = 1.16;            // canvas px per art pixel
uniform vec2 half_size;                // pitch half-length and half-width, world px
uniform float near_scale;
uniform float far_scale;
uniform float vspan;

uniform float clouds = 0.0;            // darkness of passing cloud shadows
uniform float frost = 0.0;
uniform float wet = 0.0;
uniform float night = 0.0;             // darkness between the pools of light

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

void over(inout vec4 under, vec3 colour, float a) {
	under = vec4(mix(under.rgb * under.a, colour, a) / max(under.a + a - under.a * a, 1e-4),
			under.a + a - under.a * a);
}

void fragment() {
	vec2 cell = floor(canvas / pixel);
	vec2 at = (cell + 0.5) * pixel;
	float s = far_scale + (at.y / vspan + 0.5) * (near_scale - far_scale);
	float t = (near_scale / s - 1.0) / (near_scale / far_scale - 1.0);
	vec2 world = vec2(at.x / s, half_size.y * (1.0 - 2.0 * t));
	float grain = hash(cell + 137.0);
	vec4 c = vec4(0.0);

	if (frost > 0.0) {
		float patches = noise(world / 95.0 + 7.0) * 0.65 + noise(world / 23.0) * 0.35;
		if (patches * 0.9 + grain * 0.5 > 0.92) {
			over(c, vec3(0.88, 0.95, 1.0), frost * (0.5 + 0.5 * smoothstep(0.4, 0.8, patches)));
		}
	}
	if (wet > 0.0) {
		float pool = noise(world * vec2(1.0, 1.6) / 60.0 + 31.0) * 0.7 + noise(world / 17.0 + 5.0) * 0.3;
		float worn = 1.0 - length(vec2(half_size.x - abs(world.x), world.y * 0.8)) / 190.0;
		pool += max(worn, 0.0) * 0.18;
		if (pool > 0.80) {
			// Puddles, with a glint along the upper edge.
			over(c, vec3(0.42, 0.52, 0.60), wet * (pool > 0.82 ? 0.30 : 0.18));
		}
		// A drop lands in each cell now and then: a ring for a moment.
		vec2 plot = floor(cell / vec2(11.0, 8.0));
		float when = TIME * 2.4 + hash(plot) * 40.0;
		vec2 drop = plot * vec2(11.0, 8.0) + 2.0 + floor(vec2(hash(plot + floor(when)), hash(plot + floor(when) + 60.0)) * vec2(7.0, 4.0));
		vec2 off = abs(cell - drop);
		float age = fract(when);
		if (hash(plot + floor(when) + 200.0) < 0.35 && age < 0.26) {
			bool hit = age < 0.1 ? (off.x + off.y < 0.5) : (off.x > 0.5 && off.x < 2.5 && off.y < 0.5);
			if (hit) {
				over(c, vec3(0.82, 0.92, 0.96), wet * 0.6);
			}
		}
	}
	if (clouds > 0.0) {
		vec2 drift = world / 520.0 - vec2(TIME * 0.035, TIME * 0.008);
		float cover = noise(drift) * 0.7 + noise(drift * 2.7 + 9.0) * 0.3;
		float shade = smoothstep(0.50, 0.60, cover + (grain - 0.5) * 0.05);
		over(c, vec3(0.02, 0.06, 0.14), clouds * floor(shade * 3.0 + 0.5) / 3.0);
	}
	if (night > 0.0) {
		// One broad pool from each corner pylon; they meet in the middle.
		float lit = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 pool = vec2(i < 2 ? -0.55 : 0.55, i % 2 == 0 ? -0.4 : 0.4) * half_size;
			lit += exp(-dot(world - pool, world - pool) / 260000.0);
		}
		float dark = 1.0 - clamp(lit, 0.0, 1.0);
		over(c, vec3(0.01, 0.03, 0.12), night * floor(dark * 8.0 + grain) / 8.0);
	}
	COLOR = c;
}
