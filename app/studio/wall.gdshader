// SPDX-License-Identifier: GPL-3.0-or-later
// A backdrop's wall drawn from the baked studio (Cyclorama): its lightness mapped from `low` to `high`, so the wall
// keeps the studio's shape in other colours.
shader_type canvas_item;
render_mode unshaded;

#include "res://studio/canvas_dither.gdshaderinc"

uniform vec4 low;
uniform vec4 high;

void fragment() {
	float lightness = dot(texture(TEXTURE, UV).rgb, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(dithered(mix(low.rgb, high.rgb, clamp((lightness - 0.79) / 0.17, 0.0, 1.0)), FRAGCOORD.xy), 1.0);
}
