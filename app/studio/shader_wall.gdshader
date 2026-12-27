// SPDX-License-Identifier: GPL-3.0-or-later
// A wall drawn by a moving gradient and a pattern over it (Cyclorama, ShaderWall). The gradient says how much of `lit`
// lies over `deep` at each point, the pattern how much of `mark` lies over both; the three are picked for the theme
// shown (ShaderWall.paint), so the text over the wall stays readable whatever moves. `drift` and `march` are the
// gradient's and the pattern's own times, held while the wall is still.
shader_type canvas_item;
render_mode unshaded;

#include "res://studio/canvas_dither.gdshaderinc"

// The rect's width over its height.
uniform float aspect = 1.3333;
uniform float drift = 0.0;
uniform float march = 0.0;
// Their place in ShaderWall.GRADIENTS and ShaderWall.PATTERNS; the first of each draws nothing.
uniform int gradient = 1;
uniform int pattern = 0;
uniform float strength = 0.5;
uniform vec4 deep;
uniform vec4 lit;
uniform vec4 mark;

// Without a sine: those of some mobile chips are too coarse to make noise of.
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Three octaves of noise, 0 to 1.
float clouds(vec2 p) {
	float sum = 0.57 * noise(p);
	p = p * 2.03 + 11.3;
	sum += 0.29 * noise(p);
	return sum + 0.14 * noise(p * 2.01 + 5.7);
}

float glow(vec2 p, vec2 centre, float radius) {
	return smoothstep(radius, 0.0, distance(p, centre));
}

// How much a line `width` wide covers a pixel `d` away from its middle, both in units `fine` of which make a pixel.
float stroke(float d, float width, float fine) {
	return 1.0 - smoothstep(width - fine, width + fine, d);
}

// The gradients. `p` runs from 0 to 1 down the wall, and as much wider across; `t` is `drift`.

// Two pools of light wandering round each other.
float pools(vec2 p, float t) {
	vec2 way = vec2(aspect, 1.0);
	vec2 first = vec2(0.30 + 0.13 * sin(t * 1.3), 0.34 + 0.12 * cos(t * 0.9)) * way;
	vec2 second = vec2(0.73 + 0.11 * cos(t * 1.1), 0.70 + 0.13 * sin(t * 0.7)) * way;
	return 0.95 * glow(p, first, 0.85) + 0.75 * glow(p, second, 0.75);
}

// Noise bent by noise: the two colours fold into each other in veins.
float marble(vec2 p, float t) {
	p *= 1.7;
	vec2 bend = vec2(clouds(p + vec2(0.0, t)), clouds(p + vec2(5.2, 1.3 - t * 0.7)));
	return smoothstep(0.2, 0.8, clouds(p + 2.4 * bend + vec2(t * 0.25, 9.2)));
}

// A beam turning slowly round the middle. Only whole turns of the angle, or a seam would show where it wraps.
float sweep(vec2 p, float t) {
	vec2 from = p - vec2(0.5 * aspect, 0.5);
	float angle = atan(from.y, from.x) + t * 0.6;
	float beam = 0.5 + 0.36 * sin(angle) + 0.14 * sin(2.0 * angle - t * 0.9);
	return mix(0.5, beam, smoothstep(0.0, 0.35, length(from))) + 0.3 * (clouds(p * 2.4 + t * 0.2) - 0.5);
}

// Curtains of light hanging from the top.
float aurora(vec2 p, float t) {
	float sway = p.x * 2.1 + 1.7 * noise(vec2(p.x * 1.6, t * 0.7));
	float folds = 0.5 + 0.5 * sin(sway * 2.6 + t * 1.2);
	folds *= 0.55 + 0.45 * noise(vec2(p.x * 9.0 + t, p.y * 0.9 - t * 0.6));
	float hem = 0.72 + 0.22 * sin(sway * 1.3 - t * 0.8);
	return 1.35 * folds * smoothstep(-0.15, 0.2, p.y) * smoothstep(hem + 0.25, hem - 0.45, p.y);
}

// Broad swells rolling up the wall.
float waves(vec2 p, float t) {
	float y = p.y + 0.07 * sin(p.x * 3.1 + t * 1.7) + 0.035 * sin(p.x * 7.3 - t * 1.2);
	return 0.5 + 0.42 * sin(y * 8.0 + t * 2.0) * (0.7 + 0.3 * sin(p.x * 1.9 - t));
}

// A glow breathing in the middle.
float halo(vec2 p, float t) {
	float reach = distance(p, vec2(0.5 * aspect, 0.45)) / (0.80 + 0.10 * sin(t * 2.0));
	return 1.05 - reach + 0.2 * (noise(p * 2.5 + t * 0.3) - 0.5);
}

// A straight blend whose direction turns slowly.
float blend(vec2 p, float t) {
	vec2 way = vec2(cos(t * 0.5 + 0.9), sin(t * 0.5 + 0.9));
	return 0.5 + 0.8 * dot(p - vec2(0.5 * aspect, 0.5), way);
}

// Each corner brightening and dimming in its own time.
float corners(vec2 p, float t) {
	vec4 light = 0.5 + 0.5 * sin(t * vec4(1.1, 0.8, 1.3, 0.9) + vec4(1.4, 4.6, 5.4, 0.6));
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), p / vec2(aspect, 1.0));
	return mix(mix(light.x, light.y, f.x), mix(light.z, light.w, f.x), f.y);
}

// The patterns, 0 to 1; `t` is `march`, `px` a pixel of the wall in the units of `p`.

float dots(vec2 p, float t, float px) {
	const float COUNT = 34.0;
	vec2 cell = fract((p + vec2(t * 0.02, t * 0.012)) * COUNT) - 0.5;
	return stroke(length(cell), 0.16, px * COUNT);
}

float mesh(vec2 p, float t, float px) {
	const float COUNT = 16.0;
	vec2 cell = 0.5 - abs(fract((p + vec2(t * 0.02, t * 0.014)) * COUNT) - 0.5);
	return stroke(min(cell.x, cell.y), 0.02, px * COUNT);
}

// Three families of lines 60 degrees apart.
float triangles(vec2 p, float t, float px) {
	const float COUNT = 13.0;
	p = (p + vec2(t * 0.016, t * 0.01)) * COUNT;
	vec3 along = vec3(p.y, dot(p, vec2(0.8660254, 0.5)), dot(p, vec2(0.8660254, -0.5)));
	vec3 near = 0.5 - abs(fract(along) - 0.5);
	return stroke(min(near.x, min(near.y, near.z)), 0.02, px * COUNT);
}

// Where sand settles on a square plate that rings: its still lines, as the two notes it rings with drift.
float chladni(vec2 p, float t, float px) {
	vec2 q = (p - vec2(0.5 * aspect, 0.5)) * PI;
	float n = 3.0 + 1.6 * sin(t * 0.21);
	float m = 5.5 + 2.4 * cos(t * 0.17);
	float still = cos(n * q.x) * cos(m * q.y) - cos(m * q.x) * cos(n * q.y);
	// Over its slope, its distance to the line: every line keeps one width.
	vec2 slope = vec2(-n * sin(n * q.x) * cos(m * q.y) + m * sin(m * q.x) * cos(n * q.y),
		-m * cos(n * q.x) * sin(m * q.y) + n * cos(m * q.x) * sin(n * q.y)) * PI;
	return stroke(abs(still) / max(length(slope), 1.0), 0.0035, px);
}

// Bubbles rising at their own pace, brighter at the rim.
float bubbles(vec2 p, float t, float px) {
	float sum = 0.0;
	for (int layer = 0; layer < 3; layer++) {
		float depth = float(layer);
		float count = 2.6 + depth * 1.9;
		vec2 q = p * count + vec2(depth * 7.7, t * (0.30 + depth * 0.16));
		vec2 cell = floor(q);
		float own = hash(cell + depth * 19.0);
		if (own < 0.6) {
			continue;
		}
		float radius = 0.13 + 0.20 * hash(cell + 41.0 + depth);
		vec2 sway = vec2(sin(t * 0.9 + own * 40.0), cos(t * 0.7 + own * 23.0)) * 0.13;
		float away = length(q - cell - 0.5 - sway);
		float inside = stroke(away, radius, px * count);
		sum += inside * mix(0.30, 1.0, smoothstep(radius * 0.65, radius, away)) * (1.0 - depth * 0.22);
	}
	return min(sum, 1.0);
}

// A bundle of thin ribbons of light flowing across.
float ribbons(vec2 p, float t, float px) {
	float sum = 0.0;
	float middle = 0.52 + 0.11 * sin(p.x * 1.5 + t * 0.8) + 0.05 * sin(p.x * 3.3 - t * 0.5);
	for (int i = 0; i < 7; i++) {
		float own = float(i);
		float y = middle + (own - 3.0) * (0.016 + 0.022 * sin(p.x * 1.1 - t * 0.4)) + 0.02 * sin(p.x * 2.4 + t * 0.7 + own);
		sum += stroke(abs(p.y - y), 0.0012, px) * (0.5 + 0.5 * sin(p.x * 2.0 + t * 1.4 + own * 0.9));
	}
	return min(sum + 0.22 * smoothstep(0.17, 0.0, abs(p.y - middle)), 1.0);
}

// Pinpoints fading in and out.
float sparkles(vec2 p, float t, float px) {
	const float COUNT = 19.0;
	vec2 q = p * COUNT;
	vec2 cell = floor(q);
	float own = hash(cell);
	if (own < 0.45) {
		return 0.0;
	}
	vec2 at = 0.5 + 0.6 * (vec2(hash(cell + 13.0), hash(cell + 71.0)) - 0.5);
	float shine = pow(0.5 + 0.5 * sin(t * (1.2 + own * 2.4) + own * 60.0), 4.0);
	return smoothstep(0.08 + 0.11 * own + px * COUNT, 0.0, length(q - cell - at)) * (0.15 + 0.85 * shine);
}

float hexagons(vec2 p, float t, float px) {
	const float COUNT = 9.0;
	const vec2 STEP = vec2(1.0, 1.7320508);
	p = (p + vec2(t * 0.016, t * 0.01)) * COUNT;
	vec2 a = mod(p, STEP) - STEP * 0.5;
	vec2 b = mod(p - STEP * 0.5, STEP) - STEP * 0.5;
	vec2 near = abs(dot(a, a) < dot(b, b) ? a : b);
	return stroke(0.5 - max(dot(near, vec2(0.5, 0.8660254)), near.x), 0.018, px * COUNT);
}

// Rings spreading from a point that wanders.
float ripples(vec2 p, float t, float px) {
	const float COUNT = 8.0;
	float away = distance(p, vec2((0.5 + 0.22 * sin(t * 0.21)) * aspect, 0.5 + 0.16 * cos(t * 0.17)));
	float near = 0.5 - abs(fract(away * COUNT - t * 0.35) - 0.5);
	return stroke(near, 0.03, px * COUNT) * smoothstep(1.15, 0.1, away);
}

void fragment() {
	vec2 p = UV * vec2(aspect, 1.0);
	float amount;
	switch (gradient) {
		case 1: amount = pools(p, drift); break;
		case 2: amount = marble(p, drift); break;
		case 3: amount = sweep(p, drift); break;
		case 4: amount = aurora(p, drift); break;
		case 5: amount = waves(p, drift); break;
		case 6: amount = halo(p, drift); break;
		case 7: amount = blend(p, drift); break;
		default: amount = corners(p, drift); break;
	}
	float px = fwidth(UV.y) * 0.75;
	float over = 0.0;
	switch (pattern) {
		case 1: over = dots(p, march, px); break;
		case 2: over = mesh(p, march, px); break;
		case 3: over = triangles(p, march, px); break;
		case 4: over = chladni(p, march, px); break;
		case 5: over = bubbles(p, march, px); break;
		case 6: over = ribbons(p, march, px); break;
		case 7: over = sparkles(p, march, px); break;
		case 8: over = hexagons(p, march, px); break;
		case 9: over = ripples(p, march, px); break;
	}
	vec3 color = mix(deep.rgb, lit.rgb, clamp(amount, 0.0, 1.0));
	color = mix(color, mark.rgb, clamp(over, 0.0, 1.0) * strength);
	COLOR = vec4(dithered(color, FRAGCOORD.xy), 1.0);
}
