// SPDX-License-Identifier: GPL-3.0-or-later
// A background shader the player brought in (GlslCanvas's picture), laid over the theme's wall so that the text stays
// readable (Cyclorama, OwnShader). The web's shaders glow over black: over a dark theme their light is added; over a
// light one it becomes ink, as deep as it was bright, in the same hue.
shader_type canvas_item;
render_mode unshaded;

#include "res://studio/canvas_dither.gdshaderinc"

uniform sampler2D picture : filter_linear, repeat_disable;
// The rect's width over its height, and the picture's.
uniform float aspect = 1.3333;
uniform float picture_aspect = 1.3333;
uniform vec4 ground;
uniform bool light = false;
uniform float strength = 0.7;
uniform float exposure = 1.0;
uniform float contrast = 1.0;
uniform float saturation = 1.0;
// The shader's own time: changed, the wall is drawn again.
uniform float seconds = 0.0;

// How deep the brightest ink goes over a light wall, in OKLab lightness.
const float DEEPEST = 0.34;
// The brightest a dark wall gets, so that white text still stands out.
const float BRIGHTEST = 0.8;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 to_srgb(vec3 c) {
	c = clamp(c, 0.0, 1.0);
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

vec3 oklab(vec3 c) {
	c = to_linear(c);
	vec3 lms = pow(vec3(dot(c, vec3(0.4122214708, 0.5363325363, 0.0514459929)),
		dot(c, vec3(0.2119034982, 0.6806995451, 0.1073969566)), dot(c, vec3(0.0883024619, 0.2817188376, 0.6299787005))),
		vec3(1.0 / 3.0));
	return vec3(dot(lms, vec3(0.2104542553, 0.7936177850, -0.0040720468)),
		dot(lms, vec3(1.9779984951, -2.4285922050, 0.4505937099)), dot(lms, vec3(0.0259040371, 0.7827717662, -0.8086757660)));
}

vec3 from_oklab(vec3 lab) {
	vec3 lms = vec3(lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z,
		lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z, lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z);
	lms *= lms * lms;
	return to_srgb(vec3(dot(lms, vec3(4.0767416621, -3.3077115913, 0.2309699292)),
		dot(lms, vec3(-1.2684380046, 2.6097574011, -0.3413193965)), dot(lms, vec3(-0.0041960863, -0.7034186147, 1.7076147010))));
}

void fragment() {
	// The picture covers the rect, cut on the side that overflows.
	vec2 cut = vec2(min(aspect / picture_aspect, 1.0), min(picture_aspect / aspect, 1.0));
	vec3 col = texture(picture, (UV - 0.5) * cut + 0.5).rgb * exposure;
	col = (col - 0.5) * contrast + 0.5;
	col = clamp(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, saturation), 0.0, 1.0);
	vec3 lab = oklab(col);
	vec3 base = oklab(ground.rgb);
	if (light) {
		float ink = strength * smoothstep(0.08, 1.0, lab.x);
		lab = vec3(base.x - DEEPEST * ink, base.yz * (1.0 - ink) + lab.yz * ink);
	} else {
		float glow = strength * lab.x;
		lab = vec3(min(base.x + (BRIGHTEST - base.x) * glow, BRIGHTEST), base.yz * (1.0 - glow) + lab.yz * strength);
	}
	COLOR = vec4(dithered(from_oklab(lab), FRAGCOORD.xy), 1.0);
}
