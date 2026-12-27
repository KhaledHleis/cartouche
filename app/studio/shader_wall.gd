# SPDX-License-Identifier: GPL-3.0-or-later
class_name ShaderWall
extends RefCounted
## The wall behind every screen as the settings chose it: the theme's own, or a moving gradient drawn by a shader
## (`shader_wall.gdshader`), with a pattern over it, in the selected console's gel or colours of its own. It says what
## to draw; [Cyclorama] draws it. Its colours keep their hues and take their lightness from the theme
## ([method paint]), so what stands on the wall reads as on the theme's own.

## Each choice of each setting, by the name the plugin stores it under, and its name on screen. The core's enums of
## `Settings.kt` list the same, in this order (`shader_wall_test.gd`); the shader takes a gradient or a pattern by its
## place here.
const GRADIENTS: Dictionary[StringName, String] = {&"theme": "The theme's", &"pools": "Light pools", &"marble": "Marble",
	&"sweep": "Sweep", &"aurora": "Aurora", &"waves": "Waves", &"halo": "Halo", &"blend": "Soft blend", &"corners": "Corners"}
const PATTERNS: Dictionary[StringName, String] = {&"none": "No pattern", &"dots": "Dots", &"mesh": "Grid", &"triangles": "Triangles",
	&"chladni": "Chladni figures", &"bubbles": "Bubbles", &"ribbons": "Ribbons", &"sparkles": "Sparkles",
	&"hexagons": "Hexagons", &"ripples": "Ripples"}
const COLOURS: Dictionary[StringName, String] = {&"console": "The console's", &"ember": "Ember", &"deep_sea": "Deep sea",
	&"forest": "Forest", &"violet": "Violet", &"rose": "Rose", &"mono": "Grey"}
const SPEEDS: Dictionary[StringName, String] = {&"slow": "Slow", &"normal": "Normal", &"fast": "Fast"}
const STRENGTHS: Dictionary[StringName, String] = {&"faint": "Faint", &"medium": "Medium", &"strong": "Strong"}
## The settings, by their key.
const SETTINGS: Dictionary[StringName, Dictionary] = {&"wall_gradient": GRADIENTS, &"wall_pattern": PATTERNS,
	&"wall_colour": COLOURS, &"wall_speed": SPEEDS, &"wall_strength": STRENGTHS}

## The hues of each colour of its own: the gradient's lit one, then its deep one.
const _HUES: Dictionary[StringName, Array] = {&"ember": [Color("#f2662b"), Color("#a3263f")],
	&"deep_sea": [Color("#2fa8e0"), Color("#2b3fa8")], &"forest": [Color("#45bf72"), Color("#1b6f6a")],
	&"violet": [Color("#a35cf0"), Color("#3c3ab8")], &"rose": [Color("#f0609a"), Color("#8a3cb0")],
	&"mono": [Color("#8c8f96"), Color("#7c7f86")]}
## How far the deep hue of the console's gel turns from it, in radians.
const _GEL_TURN := 0.45
const _PACE: Dictionary[StringName, float] = {&"slow": 0.45, &"normal": 1.0, &"fast": 2.4}
const _WEIGHT: Dictionary[StringName, float] = {&"faint": 0.16, &"medium": 0.34, &"strong": 0.6}
## How fast the gradient and the pattern go at the normal pace, over the app's clock.
const _DRIFT := 0.16
const _MARCH := 0.4

## Each setting's value, a key of its dictionary.
var wall_gradient := &"theme"
var wall_pattern := &"none"
var wall_colour := &"console"
var wall_speed := &"normal"
var wall_strength := &"medium"


## The wall [param stored] (an [AndroidWire] answer) holds.
static func of(stored: RefCounted) -> ShaderWall:
	var wall := ShaderWall.new()
	for key in SETTINGS:
		wall.set(key, stored.get(key))
	return wall


## This wall with its setting [param key] at [param value].
func with(key: StringName, value: StringName) -> ShaderWall:
	var wall := ShaderWall.of(self)
	wall.set(key, value)
	return wall


func same_as(other: ShaderWall) -> bool:
	return SETTINGS.keys().all(func(key: StringName) -> bool: return get(key) == other.get(key))


## Whether a shader draws it, rather than the theme.
func is_drawn() -> bool:
	return wall_gradient != &"theme"


## The settings that change something now, [param moving] or still: the others wait for a gradient, a pattern or motion.
func settings(moving: bool) -> Array[StringName]:
	var keys: Array[StringName] = [&"wall_gradient"]
	if is_drawn():
		keys.append_array([&"wall_pattern", &"wall_colour"])
		if moving:
			keys.append(&"wall_speed")
		if wall_pattern != &"none":
			keys.append(&"wall_strength")
	return keys


## How far its gradient (x) and its pattern (y) go in [param delta] seconds.
func advance(delta: float) -> Vector2:
	return Vector2(_DRIFT, _MARCH) * delta * _PACE[wall_speed]


## Sets what [param material], of the wall's shader, draws, apart from its colours.
func shape(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"gradient", GRADIENTS.keys().find(wall_gradient))
	material.set_shader_parameter(&"pattern", PATTERNS.keys().find(wall_pattern))
	material.set_shader_parameter(&"strength", _WEIGHT[wall_strength])


## The two hues of [param colour], a key of [constant COLOURS]: the lit one, then the deep one; the selected console's
## gel is [param gel].
static func hues(colour: StringName, gel: Color) -> Array[Color]:
	if _HUES.has(colour):
		var own: Array[Color] = []
		own.assign(_HUES[colour])
		return own
	var lab := StudioMaterial.oklab(gel)
	var turned := Vector2(lab.y, lab.z).rotated(_GEL_TURN)
	return [gel, StudioMaterial.srgb(Vector3(lab.x, turned.x, turned.y))]


## The colours to draw it with in [param palette], the selected console's gel being [param gel]: the deep one, the lit
## one, the pattern's. Over a dark theme the lit one glows; over a light one it is a tint, under a white pattern.
func paint(palette: Palette, gel: Color) -> Array[Color]:
	var pair := hues(wall_colour, gel)
	var lit := StudioMaterial.oklab(pair[0])
	var deep := StudioMaterial.oklab(pair[1])
	var ground := StudioMaterial.oklab(palette.veil_base).x
	if ground < 0.5:
		var floor_l := clampf(ground * 0.72, 0.13, 0.22)
		return [_toned(deep, floor_l, 0.055), _toned(lit, floor_l + 0.26, 0.135), _toned(lit, 0.80, 0.09)]
	var paper := minf(ground, 0.93)
	return [_toned(deep, paper, 0.03), _toned(lit, paper - 0.10, 0.085), Color.WHITE]


## [param lab] at the lightness [param lightness], its hue kept, no stronger than [param chroma], and weaker where the
## screen has no such colour.
static func _toned(lab: Vector3, lightness: float, chroma: float) -> Color:
	var tint := Vector2(lab.y, lab.z).limit_length(chroma)
	while true:
		var colour := StudioMaterial.srgb(Vector3(lightness, tint.x, tint.y))
		if minf(colour.r, minf(colour.g, colour.b)) >= 0.0 and maxf(colour.r, maxf(colour.g, colour.b)) <= 1.0:
			return colour
		tint *= 0.94
	return Color.BLACK
