// SPDX-License-Identifier: GPL-3.0-or-later
// The dither of a wall drawn on the canvas behind the 3D, so its gradients do not band.

// The 3D colour buffer the backdrop is copied into (the mobile renderer's RGB10_A2, holding linear light
// halved): one step of it, in linear light.
const float BUFFER_STEP = 2.0 / 1023.0;

// `color` (sRGB) at the pixel `at`, dithered. The canvas is copied into a linear buffer whose steps near black are 6
// to 13 sRGB levels apart: the dither is one of those steps, in linear light, the same on the three channels, so the
// gradient survives the copy as a fine grain instead of rings.
vec3 dithered(vec3 color, vec2 at) {
	vec3 lin = mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)), step(0.04045, color));
	float noise = fract(52.9829189 * fract(dot(at, vec2(0.06711056, 0.00583715)))) - 0.5;
	lin = max(lin + noise * BUFFER_STEP, 0.0);
	return mix(lin * 12.92, 1.055 * pow(lin, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, lin));
}
