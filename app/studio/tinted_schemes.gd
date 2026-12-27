# SPDX-License-Identifier: GPL-3.0-or-later
class_name TintedSchemes
extends RefCounted
## The themes made from a scheme of the design by tinting it: every colour keeps its lightness, so whatever reads on
## the scheme reads on the theme, and takes the theme's hue. The wall and the veil's colours are the theme's own.

## Each theme by its key: the scheme it starts from; its hue, in degrees round OKLab, and how strong it is at most; its
## wall, mapped from low to high; and its veil's colours.
const _THEMES: Dictionary[StringName, Dictionary] = {
	&"midnight": {&"from": StudioTokens.Scheme.ANTHRACITE, &"hue": 268.0, &"chroma": 0.055,
		&"low": Color("#10162e"), &"high": Color("#1f2a52"), &"veil": [Color("#6f8cff"), Color("#58c4f0")]},
	&"pine": {&"from": StudioTokens.Scheme.ANTHRACITE, &"hue": 160.0, &"chroma": 0.045,
		&"low": Color("#0d2019"), &"high": Color("#17372b"), &"veil": [Color("#54c98c"), Color("#c2cf5a")]},
	&"plum": {&"from": StudioTokens.Scheme.ANTHRACITE, &"hue": 330.0, &"chroma": 0.055,
		&"low": Color("#24122b"), &"high": Color("#3d2047"), &"veil": [Color("#e06fc0"), Color("#f0925c")]},
	&"blossom": {&"from": StudioTokens.Scheme.LIGHT_GREY, &"hue": 5.0, &"chroma": 0.06,
		&"low": Color("#e2bcc5"), &"high": Color("#f5dbe0"), &"veil": [Color("#d6447a"), Color("#e88a4a")]},
	&"mint": {&"from": StudioTokens.Scheme.LIGHT_GREY, &"hue": 175.0, &"chroma": 0.05,
		&"low": Color("#aed3c8"), &"high": Color("#d3ebe3"), &"veil": [Color("#14907c"), Color("#3a7bd0")]},
}


static func keys() -> Array[StringName]:
	return _THEMES.keys()


## The scheme the theme [param key] is made from.
static func base(key: StringName) -> StudioTokens.Scheme:
	return _THEMES[key][&"from"]


## Every value of the theme [param key], as [constant StudioTokens.SCHEMES] has a scheme's.
static func values(key: StringName) -> Dictionary:
	var theme := _THEMES[key]
	var degrees: float = theme[&"hue"]
	var chroma: float = theme[&"chroma"]
	var hue := Vector2.from_angle(deg_to_rad(degrees)) * chroma
	var made: Dictionary = _tinted(StudioTokens.SCHEMES[base(key)], hue)
	var low: Color = theme[&"low"]
	var high: Color = theme[&"high"]
	made.merge({&"wall": &"mapped", &"wall_low": low, &"wall_high": high, &"veil_base": low.lerp(high, 0.5),
		&"veil_colours": theme[&"veil"], &"veil_spread": &"waves"}, true)
	return made


## [param value] with every colour in it tinted by [param hue] (OKLab's a and b).
static func _tinted(value: Variant, hue: Vector2) -> Variant:
	if value is Color:
		var colour: Color = value
		var lightness := StudioMaterial.oklab(colour).x
		# Strongest half-way, nothing at black and white, where the screen has no such colour.
		var tint := hue * 4.0 * lightness * (1.0 - lightness)
		return Color(StudioMaterial.srgb(Vector3(lightness, tint.x, tint.y)).clamp(), colour.a)
	if value is Array:
		var items: Array = value
		return items.map(func(each: Variant) -> Variant: return _tinted(each, hue))
	if value is Dictionary:
		var made := {}
		for key: Variant in value:
			made[key] = _tinted(value[key], hue)
		return made
	return value
